import Foundation

enum CallStatus: String, Codable, Hashable {
    case idle, inCall, muted, available, busy, away, offline, unknown, permissionRequired, notRunning
    var title: String {
        switch self {
        case .idle: return "Kein Anruf erkannt"
        case .inCall: return "Im Anruf · Mikrofon an"
        case .muted: return "Im Anruf · Mikrofon stumm"
        case .available: return "Verfügbar"
        case .busy: return "Beschäftigt / Nicht stören"
        case .away: return "Abwesend / Bin gleich zurück"
        case .offline: return "Offline · keine Statusfarbe"
        case .unknown: return "Status nicht eindeutig erkennbar"
        case .permissionRequired: return "Bedienungshilfen-Freigabe fehlt"
        case .notRunning: return "App läuft nicht"
        }
    }
}
struct StatusColor: Codable, Equatable {
    let red: UInt8, green: UInt8, blue: UInt8
    static let call = StatusColor(red: 255, green: 59, blue: 48)
    static let muted = StatusColor(red: 255, green: 204, blue: 0)
    static let available = StatusColor(red: 52, green: 199, blue: 89)
    static func presence(_ status: CallStatus) -> StatusColor? {
        switch status {
        case .available: return .available
        case .busy: return .call
        case .away: return .muted
        default: return nil
        }
    }
    func dimmed(_ level: Int) -> StatusColor {
        func dim(_ v: UInt8) -> UInt8 { UInt8(Int(v) * min(100, max(0, level)) / 100) }
        return StatusColor(red: dim(red), green: dim(green), blue: dim(blue))
    }
    var frame: [UInt8] { Array(repeating: [red,green,blue], count: 44).flatMap { $0 } }
}
struct PresenceRules: Codable {
    let profilePrefixes: [String]
    let profileMenuNames: [String]
    let profileSuffixes: [String]
    let available: [String]
    let busy: [String]
    let away: [String]
    let offline: [String]
    var phrases: [String] { profilePrefixes + profileMenuNames + profileSuffixes + available + busy + away + offline }
}
struct IntegrationDefinition: Codable {
    struct Client: Codable {
        let name: String
        let bundleIdentifiers: [String]
    }
    enum Kind: String, Codable { case accessibility, event }
    let schemaVersion: Int
    let id: String
    let name: String
    let kind: Kind
    let bundleIdentifiers: [String]
    let clients: [Client]?
    let callButtons: [String]
    let mutedButtons: [String]
    let unmutedButtons: [String]
    let muteToggleLabels: [String]
    let presenceRules: PresenceRules?
    func validated() throws -> IntegrationDefinition {
        let validID = id.range(of: "^[a-z][a-z0-9.-]{0,63}$", options: .regularExpression) != nil
        let labels = callButtons + mutedButtons + unmutedButtons + muteToggleLabels + (presenceRules?.phrases ?? [])
        guard schemaVersion == 1, validID, !name.isEmpty, name.count <= 60,
              bundleIdentifiers.count <= 12, bundleIdentifiers.allSatisfy({ !$0.isEmpty && $0.count < 200 }),
              (clients?.count ?? 0) <= 8,
              clients?.allSatisfy({ !$0.name.isEmpty && $0.name.count <= 60 && !$0.bundleIdentifiers.isEmpty && $0.bundleIdentifiers.allSatisfy(bundleIdentifiers.contains) }) ?? true,
              labels.count <= 60, labels.allSatisfy({ !$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && $0.count <= 120 }),
              presenceRules == nil || (kind == .accessibility && !(presenceRules?.profilePrefixes.isEmpty ?? true)),
              kind == .event || (!bundleIdentifiers.isEmpty && !callButtons.isEmpty && (!mutedButtons.isEmpty || !muteToggleLabels.isEmpty) && !unmutedButtons.isEmpty) else {
            throw EvniaError.invalid("Ungültiges Integrationsmodul (Format 1, eindeutige ID und vollständige Regeln erforderlich).")
        }
        return self
    }
    static func decode(_ data: Data) throws -> IntegrationDefinition {
        guard data.count <= 32768 else { throw EvniaError.invalid("Integrationsmodule dürfen höchstens 32 KB groß sein.") }
        let fields = ["schemaVersion","id","name","kind","bundleIdentifiers","clients","callButtons","mutedButtons","unmutedButtons","muteToggleLabels","presenceRules"]
        guard let object = try JSONSerialization.jsonObject(with:data) as? [String:Any], Set(object.keys).isSubset(of:Set(fields)) else {
            throw EvniaError.invalid("Unbekannte Felder im Integrationsmodul.")
        }
        if let rules = object["presenceRules"] {
            guard let rules = rules as? [String:Any], Set(rules.keys) == Set(["profilePrefixes","profileMenuNames","profileSuffixes","available","busy","away","offline"]) else {
                throw EvniaError.invalid("Ungültige Präsenzregeln im Integrationsmodul.")
            }
        }
        if let clients = object["clients"] {
            guard let clients = clients as? [[String:Any]], clients.allSatisfy({ Set($0.keys) == Set(["name","bundleIdentifiers"]) }) else {
                throw EvniaError.invalid("Ungültige App-Varianten im Integrationsmodul.")
            }
        }
        return try JSONDecoder().decode(Self.self, from: data).validated()
    }
}
struct ObservedControl {
    let labels: [String]
    let pressed: Bool?
    let isOwnProfileMenu: Bool
    init(labels: [String], pressed: Bool?, isOwnProfileMenu: Bool = false) {
        self.labels = labels; self.pressed = pressed; self.isOwnProfileMenu = isOwnProfileMenu
    }
    static func booleanValue(_ value: Any) -> Bool? {
        if let number = value as? NSNumber, [0.0,1.0].contains(number.doubleValue) { return number.boolValue }
        if let text = value as? String {
            switch text.trimmingCharacters(in:.whitespacesAndNewlines).lowercased() {
            case "1","true","on": return true
            case "0","false","off": return false
            default: return nil
            }
        }
        return nil
    }
}
struct PresenceMatcher {
    static func status(controls: [ObservedControl], rules: PresenceRules) -> CallStatus {
        var found = Set<CallStatus>()
        for control in controls {
            for label in control.labels {
                let text = CallMatcher.normalized(label)
                var values: [String] = []
                for prefix in rules.profilePrefixes {
                    let prefix = CallMatcher.normalized(prefix) + " "
                    if text.hasPrefix(prefix) { values.append(String(text.dropFirst(prefix.count))) }
                    let colonPrefix = CallMatcher.normalized(prefix) + ": "
                    if text.hasPrefix(colonPrefix) { values.append(String(text.dropFirst(colonPrefix.count))) }
                }
                if control.isOwnProfileMenu {
                    for suffix in rules.profileSuffixes {
                        let suffix = CallMatcher.normalized(suffix)
                        if text.hasSuffix(suffix) {
                            values.append(String(text.dropLast(suffix.count)).trimmingCharacters(in:.whitespacesAndNewlines))
                        }
                    }
                }
                for value in values {
                    let mappings: [(CallStatus,[String])] = [(.available,rules.available),(.busy,rules.busy),(.away,rules.away),(.offline,rules.offline)]
                    let matches = mappings.filter { entry in entry.1.contains { CallMatcher.normalized($0) == value } }
                    // Read only the account's own status; never infer presence from a contact or menu option.
                    if matches.count == 1 { found.insert(matches[0].0) } else { found.insert(.unknown) }
                }
            }
        }
        return found.count == 1 ? found.first! : .unknown
    }
}
struct IntegrationMatcher {
    static func status(controls: [ObservedControl], definition: IntegrationDefinition, complete: Bool, includePresence: Bool = true) -> CallStatus {
        let call = CallMatcher.status(controls:controls,definition:definition,complete:complete)
        guard call == .idle, includePresence, let rules = definition.presenceRules else { return call }
        return PresenceMatcher.status(controls:controls,rules:rules)
    }
}
struct CallMatcher {
    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive,.diacriticInsensitive], locale: Locale(identifier:"en_US_POSIX"))
            .split(whereSeparator: { $0.isWhitespace }).joined(separator:" ")
    }
    // Match complete phrases or a phrase followed by help/shortcut text. "Mute" never matches "Unmute".
    static func matches(_ labels: [String], _ phrases: [String]) -> Bool {
        labels.contains { label in
            let text = normalized(label)
            return phrases.contains { phrase in
                let p = normalized(phrase)
                if text == p { return true }
                guard text.hasPrefix(p), text.count > p.count else { return false }
                return [" ","(","·",":","，",","].contains(String(text[text.index(text.startIndex, offsetBy:p.count)]))
            }
        }
    }
    static func status(controls: [ObservedControl], definition: IntegrationDefinition, complete: Bool) -> CallStatus {
        let call = controls.contains { matches($0.labels, definition.callButtons) }
        guard call else { return complete ? .idle : .unknown }
        var muted = false, live = false, indeterminate = false
        for control in controls {
            if matches(control.labels, definition.muteToggleLabels) {
                guard let pressed = control.pressed else { indeterminate = true; continue }
                if pressed { muted = true } else { live = true }
            } else {
                if matches(control.labels, definition.mutedButtons) { muted = true }
                if matches(control.labels, definition.unmutedButtons) { live = true }
            }
        }
        guard !indeterminate, muted != live else { return .unknown }
        return muted ? .muted : .inCall
    }
}
struct StatusDebouncer {
    private var pending: CallStatus?
    private var count = 0
    private(set) var current: CallStatus = .unknown
    mutating func observe(_ status: CallStatus) -> CallStatus {
        if status == pending { count += 1 } else { pending = status; count = 1 }
        if count >= 2 || status == .permissionRequired || status == .notRunning { current = status }
        return current
    }
}
struct IntegrationEvent {
    let source: String
    let status: CallStatus
    let expires: TimeInterval
    static func parse(_ url: URL, key: String, definitions: [IntegrationDefinition], now: TimeInterval) throws -> IntegrationEvent {
        guard url.absoluteString.utf8.count < 2048,
              let c = URLComponents(url:url,resolvingAgainstBaseURL:false), c.scheme == "evnia-control", c.host == "status",
              c.path.isEmpty || c.path == "/", c.user == nil, c.password == nil, c.port == nil, c.fragment == nil else {
            throw EvniaError.invalid("Ungültiger Integrations-Link.")
        }
        let items = c.queryItems ?? []
        let names = items.map(\.name)
        guard Set(names).count == names.count, Set(names).isSubset(of:["source","state","ttl","key"]) else { throw EvniaError.invalid("Unbekannte oder doppelte Ereignisfelder.") }
        let fields = Dictionary(uniqueKeysWithValues:items.map { ($0.name,$0.value ?? "") })
        guard !key.isEmpty, fields["key"] == key, let source = fields["source"],
              definitions.contains(where: { $0.id == source && $0.kind == .event }),
              let state = fields["state"], let status = CallStatus(rawValue:state), [.idle,.inCall,.muted,.available,.busy,.away,.offline].contains(status),
              let ttl = Double(fields["ttl"] ?? "15"), ttl.isFinite, (2...60).contains(ttl) else {
            throw EvniaError.invalid("Ereignis abgelehnt: Schlüssel, freigeschaltete Quelle, Status oder Lebensdauer prüfen.")
        }
        return IntegrationEvent(source:source,status:status,expires:now + ttl)
    }
}
struct StatusResolver {
    /// An unreadable window/client may contain a call. Do not show green presence over it.
    static func combinedClients(_ states: [CallStatus]) -> CallStatus {
        if states.contains(.inCall) { return .inCall }
        if states.contains(.muted) { return .muted }
        if states.isEmpty || states.contains(.unknown) { return .unknown }
        return active(Dictionary(uniqueKeysWithValues:states.enumerated().map { (String($0.offset),$0.element) }))
            ?? (states.contains(.offline) ? .offline : .idle)
    }
    static func active(_ statuses: [String:CallStatus]) -> CallStatus? {
        // An open microphone takes precedence over another application's muted call.
        return [.inCall,.muted,.busy,.away,.available].first { statuses.values.contains($0) }
    }
}
final class LatestLightingRequest {
    private let lock = NSLock()
    private var value = 0
    @discardableResult func invalidate() -> Int { lock.lock(); defer { lock.unlock() }; value += 1; return value }
    func isCurrent(_ token: Int) -> Bool { lock.lock(); defer { lock.unlock() }; return token == value }
}
