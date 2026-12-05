import Foundation

/// Only the capability description is persisted. Live values never survive an app restart.
struct CapabilityCache {
    private let defaults: UserDefaults
    private let key = "capabilities.connection.v1"
    init(defaults: UserDefaults = UserDefaults(suiteName: "local.evniamac.control") ?? .standard) { self.defaults = defaults }
    func load(identity: String, now: Date = Date()) -> String? {
        guard let record = defaults.dictionary(forKey: key), record["identity"] as? String == identity,
              let date = record["date"] as? Date, (0..<86400).contains(now.timeIntervalSince(date)),
              let raw = record["raw"] as? String, (try? CapabilityMap(raw)) != nil else { return nil }
        return raw
    }
    func save(_ raw: String, identity: String, now: Date = Date()) {
        defaults.set(["identity": identity, "date": now, "raw": raw], forKey: key)
    }
}

let quickControlCodes = [0xdc, 0x10, 0x62, 0x8d, 0xe2a019, 0xa5, 0xec, 0x60]
/// The quick controls this monitor actually advertises; the loader reads only these.
func quickControlSpecs(supportedBy caps: CapabilityMap) -> [ControlSpec] {
    quickControlCodes.compactMap { code in controlPages.flatMap(\.controls).first { $0.code == code } }
        .filter { caps.supports($0) }
}

struct StateSnapshot {
    var state: [Int: VCPValue] = [:]
    var values: [String: VCPValue] = [:]
    var errors: [String: String] = [:]
}

/// All cache access, including invalidation, stays on the serial USB queue.
final class StateLoader {
    private struct Entry { let value: VCPValue; let time: TimeInterval }
    private var raw: [Int: Entry] = [:]
    private var equalizer: [String: Entry] = [:]
    private let read: (Int) throws -> VCPValue
    private let readSetting: (ControlSpec) throws -> VCPValue
    private let clock: () -> TimeInterval
    private let lifetime: TimeInterval = 8

    init(monitor: Monitor) {
        read = monitor.readControl; readSetting = monitor.readSetting
        clock = { ProcessInfo.processInfo.systemUptime }
    }
    init(read: @escaping (Int) throws -> VCPValue, readSetting: @escaping (ControlSpec) throws -> VCPValue,
         clock: @escaping () -> TimeInterval) {
        self.read = read; self.readSetting = readSetting; self.clock = clock
    }
    func invalidate() { raw.removeAll(); equalizer.removeAll() }

    static func dependencies(for page: ControlPage) -> [Int] {
        switch page.title {
        case "Bild": return [0xdc]
        case "Spiel": return [0xdc, 0xa5, 0xe2a008, 0xe2a006]
        case "Ambiglow": return [0xe2a019]
        case "Audio": return [0xa5]
        default: return []
        }
    }
    func load(specs: [ControlSpec], dependencies: [Int], caps: CapabilityMap, force: Bool = false,
              progress: ((StateSnapshot) -> Void)? = nil) -> StateSnapshot {
        var result = StateSnapshot()
        var attempted = Set<Int>()
        var failures: [Int: String] = [:]
        func control(_ code: Int) -> VCPValue? {
            if attempted.contains(code) { return result.state[code] }
            attempted.insert(code)
            if !force, let entry = raw[code], clock() - entry.time < lifetime {
                result.state[code] = entry.value; return entry.value
            }
            do {
                let value = try read(code)
                raw[code] = Entry(value: value, time: clock()); result.state[code] = value
                return value
            } catch {
                raw[code] = nil; failures[code] = String(describing: error); return nil
            }
        }
        for code in dependencies where caps.entries[code] != nil { _ = control(code) }
        for spec in specs where caps.supports(spec) {
            if spec.action { result.values[spec.id] = VCPValue(current: 0, maximum: 1) }
            else if spec.eqBand != nil {
                if !force, let cached = equalizer[spec.id], clock() - cached.time < lifetime { result.values[spec.id] = cached.value }
                else {
                    do {
                        let value = try readSetting(spec)
                        equalizer[spec.id] = Entry(value: value, time: clock()); result.values[spec.id] = value
                    } catch { equalizer[spec.id] = nil; result.errors[spec.id] = String(describing: error) }
                }
            } else {
                result.values[spec.id] = control(spec.code)
                result.errors[spec.id] = failures[spec.code]
            }
            progress?(result)
        }
        return result
    }
    func quick(caps: CapabilityMap, force: Bool = false) -> StateSnapshot {
        load(specs: quickControlSpecs(supportedBy: caps), dependencies: [], caps: caps, force: force)
    }
}
