import Foundation

struct VCPValue: Codable { let current: Int; let maximum: Int }

extension Monitor {
    static func parseVCP(_ data: [UInt8], expected: UInt8) throws -> VCPValue {
        guard data.count >= 3, data[0] == 0x6e else { throw EvniaError.invalid("Keine gültige Monitorantwort.") }
        let length = Int(data[1] & 0x7f)
        guard length == 8, data.count >= length + 3,
              data[0..<(length + 3)].reduce(UInt8(0x50), ^) == 0,
              data[2] == 2, data[3] == 0, data[4] == expected else {
            throw EvniaError.invalid("Einstellung nicht verfügbar oder Antwort ungültig.")
        }
        return VCPValue(current: Int(data[8]) * 256 + Int(data[9]), maximum: Int(data[6]) * 256 + Int(data[7]))
    }
    func readControl(_ code: Int) throws -> VCPValue {
        var lastError: Error = EvniaError.invalid("Monitor antwortet derzeit nicht.")
        for attempt in 0..<3 {
            do { return try readControlOnce(code) }
            catch {
                lastError = error
                if attempt < 2 { Thread.sleep(forTimeInterval: 0.4) }
            }
        }
        throw lastError
    }
    private func readControlOnce(_ code: Int) throws -> VCPValue {
        if code < 256 { return try Self.parseVCP(readStandard(UInt8(code)), expected: UInt8(code)) }
        guard code & 0xffff00 == 0xe2a000 else { throw EvniaError.invalid("Unbekannter Steuerbefehl.") }
        let response = try requestDDC([0x6e,0x51,0x84,1,0xe2,0xa0,UInt8(code & 255)])
        return try Self.parseVCP(response, expected: 0xe2)
    }
    func capabilities(forceRefresh: Bool = true) throws -> String {
        let identity = try capabilityCacheIdentity()
        let cache = CapabilityCache()
        if !forceRefresh, let identity, let cached = cache.load(identity: identity) { return cached }
        let raw = try readCapabilities()
        _ = try CapabilityMap(raw)
        if let identity { cache.save(raw, identity: identity) }
        return raw
    }
    private func readCapabilities() throws -> String {
        var output: [UInt8] = []
        for _ in 0..<180 {
            let offset = output.count
            let reply = try requestDDC([0x6e,0x51,0x83,0xf3,UInt8(offset >> 8),UInt8(offset & 255)])
            guard reply.count >= 6, reply[0] == 0x6e else { throw EvniaError.invalid("Keine Funktionsliste empfangen.") }
            let length = Int(reply[1] & 0x7f)
            guard length >= 3, reply.count >= length + 3, reply[2] == 0xe3,
                  Int(reply[3]) * 256 + Int(reply[4]) == offset,
                  reply.prefix(length + 3).reduce(UInt8(0x50), ^) == 0 else {
                throw EvniaError.invalid("Ungültige Funktionsliste.")
            }
            let chunk = Array(reply[5..<(length + 2)])
            if let end = chunk.firstIndex(of: 0) { output += chunk.prefix(end); return String(decoding: output, as: UTF8.self) }
            if chunk.isEmpty { return String(decoding: output, as: UTF8.self) }
            output += chunk
        }
        throw EvniaError.invalid("Funktionsliste überschreitet das erwartete Format.")
    }
}

struct CapabilityMap {
    let raw: String
    let entries: [Int: [Int]]
    init(_ raw: String) throws {
        self.raw = raw
        guard let start = raw.range(of: "vcp(", options: .caseInsensitive)?.upperBound else { throw EvniaError.invalid("Die Funktionsliste enthält keine Einstellungen.") }
        var depth = 1, end = start
        while end < raw.endIndex {
            let ch = raw[end]
            if ch == "(" { depth += 1 }
            if ch == ")" { depth -= 1; if depth == 0 { break } }
            end = raw.index(after: end)
        }
        guard depth == 0 else { throw EvniaError.invalid("Unvollständige Funktionsliste.") }
        let source = String(raw[start..<end])
        let regex = try NSRegularExpression(pattern: "([0-9A-Fa-f]{2,6})(?:\\s*\\(([^()]*)\\))?")
        var map: [Int: [Int]] = [:]
        for match in regex.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
            guard let keyRange = Range(match.range(at: 1), in: source), let code = Int(source[keyRange], radix: 16) else { continue }
            let values: [Int]
            if let valueRange = Range(match.range(at: 2), in: source) {
                values = source[valueRange].split(whereSeparator: { $0.isWhitespace }).compactMap { Int($0, radix: 16) }
            } else { values = [] }
            map[code] = values
        }
        guard map.count > 5 else { throw EvniaError.invalid("Die Funktionsliste ist leer.") }
        entries = map
    }
    func supports(_ spec: ControlSpec) -> Bool {
        if let band = spec.eqBand { return entries[0xe2a039] != nil && entries[0xe2a001]?.contains(band) == true }
        if spec.code == 0xa5 { return entries[0xa5] != nil && entries[0xf7] != nil }
        return entries[spec.code] != nil
    }
    func allowedChoices(_ spec: ControlSpec) -> [Choice] {
        if spec.code == 0xa5 {
            let type = entries[0xf7] ?? []
            return spec.choices.filter { $0.value == 0 || ($0.value == 256 && type.contains(where: { [0x40,0x42,0x43,0x44].contains($0) })) || ($0.value == 512 && type.contains(where: { [2,3,4,0x42,0x43,0x44].contains($0) })) }
        }
        if spec.code == 0xec && spec.shift == 8 { return spec.choices }
        guard let supported = entries[spec.code], !supported.isEmpty else { return spec.choices }
        return spec.choices.filter { supported.contains($0.value) }
    }
}

extension Monitor {
    func writeRawControl(_ code: Int, value: Int) throws {
        guard (0...65535).contains(value) else { throw EvniaError.invalid("Wert außerhalb des Monitorbereichs.") }
        let payload: [UInt8]
        if code < 256 {
            payload = [0x6e,0x51,0x84,3,UInt8(code),UInt8(value >> 8),UInt8(value & 255)]
        } else if code & 0xffff00 == 0xe2a000 {
            payload = [0x6e,0x51,0x86,3,0xe2,0xa0,UInt8(code & 255),UInt8(value >> 8),UInt8(value & 255)]
        } else { throw EvniaError.invalid("Unbekannter Steuerbefehl.") }
        try ddcWrite(payload)
    }
    func readSetting(_ spec: ControlSpec) throws -> VCPValue {
        if spec.action { return VCPValue(current: 0, maximum: 1) }
        guard let band = spec.eqBand else { return try readControl(spec.code) }
        let before = try readControl(0xe2a001).current
        defer { if before != band { try? writeRawControl(0xe2a001, value: before) } }
        if before != band { try writeRawControl(0xe2a001, value: band); Thread.sleep(forTimeInterval: 0.12) }
        return try readControl(0xe2a039)
    }
    func changeSetting(_ spec: ControlSpec, to value: Int, caps: CapabilityMap) throws -> String {
        guard caps.supports(spec), !spec.readOnly else { throw EvniaError.invalid("Einstellung wird nicht vom Monitor angeboten.") }
        if !spec.choices.isEmpty {
            guard caps.allowedChoices(spec).contains(where: { $0.value == value }) else { throw EvniaError.invalid("Dieser Wert wird vom Monitor nicht angeboten.") }
        }
        if spec.action {
            if spec.id == "swap" {
                guard try readControl(0xa5).current != 0 else { throw EvniaError.invalid("Bildquellen lassen sich nur bei aktivem PIP/PBP tauschen.") }
            }
            try writeRawControl(spec.code, value: 1)
            Thread.sleep(forTimeInterval: spec.id == "swap" ? 5 : 0.2)
            return "\(spec.title): Befehl übertragen. Der Monitor führt den Vorgang aus."
        }
        let original = try readSetting(spec)
        if spec.choices.isEmpty {
            let upper = min(original.maximum, spec.range.upperBound)
            guard (spec.range.lowerBound...max(spec.range.lowerBound, upper)).contains(value) else { throw EvniaError.invalid("Wert außerhalb des gemeldeten Bereichs.") }
        }
        if let band = spec.eqBand {
            let previous = try readControl(0xe2a001).current
            defer { if previous != band { try? writeRawControl(0xe2a001, value: previous) } }
            try writeRawControl(0xe2a001, value: band)
            Thread.sleep(forTimeInterval: 0.12)
            try writeRawControl(0xe2a039, value: value)
        } else if [0xa5, 0x60, 0xec].contains(spec.code) {
            // Commit the complete input configuration; preserve both packed source bytes.
            var mode = try readControl(0xa5).current
            var sizePosition = try readControl(0xec).current
            var input = try readControl(0x60).current
            let merged = spec.merge(value, original: original.current)
            if spec.code == 0xa5 { mode = merged }
            if spec.code == 0xec { sizePosition = merged }
            if spec.code == 0x60 { input = merged }
            for (code, raw) in [(0xa5,mode),(0xec,sizePosition),(0x60,input)] {
                guard caps.entries[code] != nil else { throw EvniaError.invalid("Unvollständige PIP/PBP-Unterstützung.") }
                try writeRawControl(code, value: raw)
                Thread.sleep(forTimeInterval: 0.12)
            }
            guard caps.entries[0xa4] != nil else { throw EvniaError.invalid("Der Monitor unterstützt keine PIP/PBP-Bestätigung.") }
            try writeRawControl(0xa4, value: 0xffff)
        } else {
            if (0xe2a019...0xe2a01e).contains(spec.code) { try releaseLighting() }
            try writeRawControl(spec.code, value: spec.merge(value, original: original.current))
            if (0xe2a019...0xe2a01e).contains(spec.code) { forgetLightingSnapshot() }
        }
        Thread.sleep(forTimeInterval: spec.code == 0xdc ? 2 : (spec.code == 0xe2a009 ? 1 : 0.25))
        let confirmed = try readSetting(spec)
        guard spec.extract(confirmed.current) == value else {
            throw EvniaError.invalid("\(spec.title): Monitor meldet \(spec.extract(confirmed.current)) statt \(value). Der aktuelle Bildmodus kann diese Funktion sperren.")
        }
        return "\(spec.title) vom Monitor bestätigt."
    }
}
