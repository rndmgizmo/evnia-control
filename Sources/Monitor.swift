import Foundation
import IOKit

enum EvniaError: Error, CustomStringConvertible {
    case deviceOpenFailed(vendorID: UInt16, productID: UInt16, code: IOReturn)
    case requestFailed(address: UInt16, code: IOReturn)
    case shortTransfer(address: UInt16, expected: Int, actual: Int)
    case invalid(String)
    var description: String {
        switch self {
        case let .deviceOpenFailed(v, p, c): return String(format: "USB %04X:%04X nicht verfügbar (0x%08X). USB-Verbindung prüfen und erneut verbinden.", v, p, UInt32(bitPattern: c))
        case let .requestFailed(a, c): return String(format: "USB-Anfrage %04X fehlgeschlagen (0x%08X).", a, UInt32(bitPattern: c))
        case let .shortTransfer(a, e, n): return String(format: "USB %04X: nur %d von %d Bytes übertragen.", a, n, e)
        case let .invalid(s): return s
        }
    }
}

struct Brightness: Codable {
    let current: Int
    let maximum: Int
    var percent: Int { Int((Double(current) / Double(maximum) * 100).rounded()) }
}

struct LightingSnapshot {
    let control: [UInt8]
    // Device bytes, not logical RGB: restore the exact original payload without conversion.
    let frame: [UInt8]
    let wasCaptured: Bool
}

// All methods run on one serial queue. No concurrent request/reply pairs.
final class Monitor {
    private var ddc: USBDeviceInterface?
    private var leds: USBDeviceInterface?
    private var lastDDC = Date.distantPast
    private var captured = false
    private var originalControl: [UInt8]?
    private var originalFrame: [UInt8]?
    // Protocol baseline from tomasf/evnia (MIT; license included).
    private let baseline: [UInt8] = [
        0,1,2,0,0,5,0,0,0,2,255,0,0,0,0,0,
        0,0,2,0,0,5,0,0,0,2,255,0,0,0,0,0,
        0,0,0,0,0,0,0,0,0,0,255,0,0,0,0,0,
        0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]

    static let ddcDevice = USBDeviceID(vendorID: 0x2109, productID: 0x8884)
    static let lightingDevice = USBDeviceID(vendorID: 0x0CF2, productID: 0xB201)

    private func bridge() throws -> USBDeviceInterface {
        if let ddc { return ddc }
        let opened = try USBDeviceInterface(vendorID: Self.ddcDevice.vendorID, productID: Self.ddcDevice.productID)
        ddc = opened
        return opened
    }
    private func lighting() throws -> USBDeviceInterface {
        if let leds { return leds }
        let opened = try USBDeviceInterface(vendorID: Self.lightingDevice.vendorID, productID: Self.lightingDevice.productID)
        leds = opened
        return opened
    }
    /// Errors after which a handle can never work again (device removed, re-enumerated after
    /// monitor standby, KVM switch). Such a handle is dropped, so the next request reopens the device.
    static func isDeadHandle(_ error: Error) -> Bool {
        guard case let EvniaError.requestFailed(_, code) = error else { return false }
        return [kIOReturnNoDevice, kIOReturnNotAttached, kIOReturnNotOpen, kIOReturnNotResponding,
                kIOReturnOffline, kIOReturnAborted].contains(code)
    }
    private func ddcTransfer(bmRequestType: UInt8, bRequest: UInt8, wIndex: UInt16, bytes: inout [UInt8]) throws {
        let device = try bridge()
        do {
            try device.controlTransfer(bmRequestType: bmRequestType, bRequest: bRequest, wValue: 0, wIndex: wIndex,
                                       bytes: &bytes, timeoutMilliseconds: 2000, address: 0x10)
        } catch {
            if Self.isDeadHandle(error), ddc === device { ddc = nil }
            throw error
        }
    }
    func capabilityCacheIdentity() throws -> String? { try bridge().sessionIdentity }
    func ddcWrite(_ body: [UInt8]) throws {
        let remaining = 0.06 - Date().timeIntervalSince(lastDDC)
        if remaining > 0 { Thread.sleep(forTimeInterval: remaining) }
        var packet = body + [body.reduce(0, ^)]
        try ddcTransfer(bmRequestType: 0x40, bRequest: 0xB2, wIndex: 0, bytes: &packet)
        lastDDC = Date()
    }
    static func parseBrightness(_ data: [UInt8]) throws -> Brightness {
        guard data.count >= 11, data[0] == 0x6e, data[1] == 0x88,
              data[2] == 2, data[3] == 0, data[4] == 0x10,
              data[0...10].reduce(UInt8(0x50), ^) == 0 else {
            throw EvniaError.invalid("Ungültige Helligkeitsantwort: " + data.map { String(format: "%02X", $0) }.joined(separator: " "))
        }
        let max = Int(data[6]) * 256 + Int(data[7])
        let current = Int(data[8]) * 256 + Int(data[9])
        guard max > 0, current <= max else { throw EvniaError.invalid("Ungültiger Helligkeitsbereich.") }
        return Brightness(current: current, maximum: max)
    }
    func readStandard(_ code: UInt8) throws -> [UInt8] {
        try requestDDC([0x6e, 0x51, 0x82, 1, code])
    }
    func requestDDC(_ body: [UInt8]) throws -> [UInt8] {
        try ddcWrite(body)
        Thread.sleep(forTimeInterval: 0.18)
        var response = [UInt8](repeating: 0, count: 32)
        try ddcTransfer(bmRequestType: 0xC0, bRequest: 0xA3, wIndex: 0x6f, bytes: &response)
        return response
    }
    func brightness() throws -> Brightness {
        return try Self.parseBrightness(readStandard(0x10))
    }
    func smartImage() throws -> Int {
        let response = try readStandard(0xdc)
        guard response.count >= 11, response[0] == 0x6e, response[1] == 0x88,
              response[2] == 2, response[3] == 0, response[4] == 0xdc,
              response[0...10].reduce(UInt8(0x50), ^) == 0 else {
            throw EvniaError.invalid("Bildmodus konnte nicht verlässlich ausgelesen werden.")
        }
        return Int(response[8]) * 256 + Int(response[9])
    }
    func setSmartImageForTest(_ code: Int) throws {
        guard [0x20, 0x30].contains(code) else { throw EvniaError.invalid("Nicht unterstützter Test-Bildmodus.") }
        try ddcWrite([0x6e,0x51,0x84,3,0xdc,0,UInt8(code)])
        Thread.sleep(forTimeInterval: 1)
        guard try smartImage() == code else { throw EvniaError.invalid("Monitor übernimmt den Test-Bildmodus nicht.") }
    }
    func setBrightness(raw: Int, maximum: Int) throws -> Brightness {
        guard maximum > 0, (0...maximum).contains(raw), raw <= 65535 else { throw EvniaError.invalid("Helligkeit außerhalb des gültigen Bereichs.") }
        try ddcWrite([0x6e,0x51,0x84,3,0x10,UInt8(raw >> 8),UInt8(raw & 255)])
        Thread.sleep(forTimeInterval: 0.2)
        let confirmed = try brightness()
        guard confirmed.current == raw else { throw EvniaError.invalid("Monitor meldet \(confirmed.current) statt \(raw). Bei HDR können Bildeinstellungen gesperrt sein.") }
        return confirmed
    }
    private func ledTransfer(_ address: UInt16, _ data: [UInt8], read: Bool = false) throws -> [UInt8] {
        var bytes = data
        let device = try lighting()
        do {
            try device.controlTransfer(bmRequestType: read ? 0xc0 : 0x40, bRequest: read ? 0x81 : 0x80,
                                       wValue: 0, wIndex: address, bytes: &bytes,
                                       timeoutMilliseconds: 2000, address: address)
        } catch {
            // Keep `captured`: after reopening, a release still hands the LEDs back to the monitor.
            if Self.isDeadHandle(error), leds === device { leds = nil }
            throw error
        }
        return bytes
    }
    func prepareLighting() throws -> String {
        _ = try lighting()
        if originalControl == nil {
            let control = try? ledTransfer(0xe020, [UInt8](repeating: 0, count: 64), read: true)
            if control?.count == 64 { originalControl = control }
            let frame = try? ledTransfer(0xe100, [UInt8](repeating: 0, count: 132), read: true)
            if frame?.count == 132 { originalFrame = frame }
        }
        return originalControl == nil ? "USB verbunden; Rückgabe an Monitorsteuerung verfügbar." : "USB verbunden; ursprüngliche LED-Steuerung gesichert."
    }
    func setColor(red: UInt8, green: UInt8, blue: UInt8) throws {
        if !captured {
            _ = try prepareLighting()
            // Mark before the first write, so partial activation is restored on error/quit.
            captured = true
            let block: [UInt8] = [1,0,2,4,0,5,0,0,0,2,255,0,0,0,0,1]
            do {
                _ = try ledTransfer(0xe020, block)
                _ = try ledTransfer(0xe030, block)
                // Let the controller finish activating ownership before writing its frame.
                Thread.sleep(forTimeInterval:0.02)
            } catch {
                try? releaseLighting()
                throw error
            }
        }
        do {
            _ = try ledTransfer(0xe100, Self.ledWireFrame(red:red,green:green,blue:blue))
        } catch {
            try? releaseLighting()
            throw error
        }
    }
    // This connected 49M2C8900 renders R/B/G slots (confirmed visually: old green was blue,
    // old yellow was magenta). All public color APIs use logical R/G/B.
    static func ledWireFrame(red: UInt8, green: UInt8, blue: UInt8) -> [UInt8] {
        Array(repeating:[red,blue,green],count:44).flatMap { $0 }
    }
    static func logicalLEDFrame(_ wire: [UInt8]) -> [UInt8] {
        var rgb = wire
        for offset in stride(from:0,to:wire.count-2,by:3) { rgb.swapAt(offset+1,offset+2) }
        return rgb
    }
    private func readRawLEDFrame() throws -> [UInt8] {
        let frame = try ledTransfer(0xe100, [UInt8](repeating: 0, count: 132), read: true)
        guard frame.count == 132 else { throw EvniaError.invalid("LED-Frame konnte nicht vollständig ausgelesen werden.") }
        return frame
    }
    func readLEDFrame() throws -> [UInt8] { Self.logicalLEDFrame(try readRawLEDFrame()) }
    func snapshotLighting() throws -> LightingSnapshot {
        let control = try ledTransfer(0xe020, [UInt8](repeating:0,count:64), read:true)
        guard control.count == 64 else { throw EvniaError.invalid("Vorherige Lichtsteuerung konnte nicht gesichert werden.") }
        return try LightingSnapshot(control:control, frame:readRawLEDFrame(), wasCaptured:captured)
    }
    func restoreLighting(_ snapshot: LightingSnapshot) throws {
        if snapshot.wasCaptured {
            // Reapplying the control registers can reset a host-controlled frame.
            _ = try ledTransfer(0xe020, snapshot.control)
            Thread.sleep(forTimeInterval:0.02)
            _ = try ledTransfer(0xe100, snapshot.frame)
            Thread.sleep(forTimeInterval:0.01)
            guard try readRawLEDFrame() == snapshot.frame else {
                throw EvniaError.invalid("Vorherige eigene Lichtfarbe konnte nicht durch Rücklesen bestätigt werden.")
            }
        } else {
            _ = try ledTransfer(0xe100, snapshot.frame)
            _ = try ledTransfer(0xe020, snapshot.control)
        }
        captured = snapshot.wasCaptured
    }
    func releaseLighting() throws {
        guard captured else { return }
        Thread.sleep(forTimeInterval: 0.02)
        if let originalFrame { _ = try ledTransfer(0xe100, originalFrame) }
        _ = try ledTransfer(0xe020, originalControl ?? baseline)
        captured = false
    }
    func forgetLightingSnapshot() {
        if !captured { originalControl = nil; originalFrame = nil }
    }
    func disconnect() throws {
        defer {
            ddc = nil; leds = nil; captured = false
            originalControl = nil; originalFrame = nil
        }
        try releaseLighting()
    }
}
