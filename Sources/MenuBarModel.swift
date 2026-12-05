import Foundation

/// Display logic for the menu bar quick controls. Pure Foundation, so it runs in the offline tests.

enum Swatch: String, CaseIterable {
    case warmWhite, blue, red, green, custom, monitor

    var rgb: (red: Double, green: Double, blue: Double)? {
        switch self {
        case .warmWhite: return (1, 0.65, 0.3)
        case .blue: return (0.15, 0.4, 1)
        case .red: return (1, 0.23, 0.19)
        case .green: return (0.19, 0.82, 0.35)
        case .custom, .monitor: return nil
        }
    }

    var title: String {
        switch self {
        case .warmWhite: return "Warmweiß"
        case .blue: return "Blau"
        case .red: return "Rot"
        case .green: return "Grün"
        case .custom: return "Eigene Farbe"
        case .monitor: return "Zur Monitorsteuerung"
        }
    }
}

enum PiPMode: Int { case off = 0, pip = 256, pbp = 512 }

enum PiPCorner: Int, CaseIterable {
    case topRight = 1, bottomRight = 2, topLeft = 3, bottomLeft = 4

    var title: String {
        switch self {
        case .topRight: return "Oben rechts"
        case .bottomRight: return "Unten rechts"
        case .topLeft: return "Oben links"
        case .bottomLeft: return "Unten links"
        }
    }
}

enum ConnectionState { case connected, disconnected, error }

struct MenuBarInput {
    var state: [Int: VCPValue]
    var caps: CapabilityMap?
    var ledReady: Bool
    var ownColor: Bool
    var statusLight: Bool
    var lastSwatch: Swatch?
    var busy: Bool
    var connection: String
    var message: String
    var messageIsError: Bool
    var statusLightEnabled: Bool
    var statusSummary: String
}

struct MenuBarDisplay {
    var connectionState: ConnectionState
    var connection: String
    var busy: Bool
    var brightnessPercent: Int?
    var brightnessLocked: Bool
    var brightnessEnabled: Bool
    var volumePercent: Int?
    var volumeEnabled: Bool
    var muted: Bool
    var muteEnabled: Bool
    var imageOptions: [Choice]
    var imageSelection: Int?
    var imageEnabled: Bool
    var statusLightEnabled: Bool
    var statusSummary: String
    var ambiStateTitle: String
    var effectOptions: [Choice]
    var effectSelection: Int?
    var effectsEnabled: Bool
    var selectedSwatch: Swatch?
    var swatchesEnabled: Bool
    var pipModes: [PiPMode]
    var pipMode: PiPMode?
    var pipEnabled: Bool
    var showsCornerAndSize: Bool
    var pipCorner: PiPCorner?
    var pipSize: Int?
    var pipSizeOptions: [Choice]
    var pipSources: [Choice]
    var pipSource: Int?
    var swapEnabled: Bool
    var message: String
    var messageIsError: Bool

    private static let specs: [String: ControlSpec] = Dictionary(
        controlPages.flatMap(\.controls).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    private static func spec(_ id: String) -> ControlSpec { specs[id]! }

    private static func percent(_ value: VCPValue?) -> Int? {
        guard let value, value.maximum > 0 else { return nil }
        return Int((Double(value.current) / Double(value.maximum) * 100).rounded())
    }

    static func make(_ input: MenuBarInput) -> MenuBarDisplay {
        let state = input.state, caps = input.caps
        let usable = caps != nil && !input.busy
        func advertised(_ code: Int) -> Bool { caps?.entries[code] != nil }

        let mode = state[0xdc]?.current
        let hdr = mode.map { (33...51).contains($0) } ?? false
        var imageOptions: [Choice] = []
        if let caps, let mode {
            let hdrList = (32...51).contains(mode)
            imageOptions = caps.allowedChoices(spec("image")).filter { hdrList ? (32...51).contains($0.value) : $0.value < 32 }
        }

        let ambi = spec("ambiMode")
        let lightMode = state[0xe2a019]?.current
        let ambiStateTitle: String
        if input.statusLight { ambiStateTitle = "App-Status vom Mac" }
        else if input.ownColor { ambiStateTitle = "Eigene Farbe vom Mac" }
        else { ambiStateTitle = ambi.choices.first { $0.value == lightMode }?.title ?? "–" }
        let selectedSwatch: Swatch?
        if input.statusLight { selectedSwatch = nil }
        else if input.ownColor { selectedSwatch = input.lastSwatch == nil || input.lastSwatch == .monitor ? .custom : input.lastSwatch }
        else { selectedSwatch = .monitor }

        let pip = spec("pip"), pipInput = spec("pipInput"), pipSize = spec("pipSize"), pipPosition = spec("pipPosition")
        let pipMode = state[0xa5].flatMap { PiPMode(rawValue: pip.extract($0.current)) }
        let pipSupported = caps?.supports(pip) ?? false
        let pipModes = pipSupported ? (caps?.allowedChoices(pip).compactMap { PiPMode(rawValue: $0.value) } ?? []) : []
        let packedSizePosition = state[0xec]?.current
        let swapSupported = caps?.supports(spec("swap")) ?? false

        return MenuBarDisplay(
            connectionState: caps != nil ? .connected : (input.messageIsError ? .error : .disconnected),
            connection: input.connection,
            busy: input.busy,
            brightnessPercent: percent(state[0x10]),
            brightnessLocked: hdr,
            brightnessEnabled: usable && state[0x10] != nil && mode != nil && !hdr && advertised(0x10),
            volumePercent: percent(state[0x62]),
            volumeEnabled: usable && state[0x62] != nil && advertised(0x62),
            muted: state[0x8d]?.current == 1,
            muteEnabled: usable && state[0x8d] != nil && advertised(0x8d),
            imageOptions: imageOptions,
            imageSelection: mode,
            imageEnabled: usable && mode != nil && advertised(0xdc),
            statusLightEnabled: input.statusLightEnabled,
            statusSummary: input.statusSummary,
            ambiStateTitle: ambiStateTitle,
            effectOptions: caps?.allowedChoices(ambi) ?? [],
            effectSelection: input.statusLight || input.ownColor ? nil : lightMode,
            effectsEnabled: usable && lightMode != nil && advertised(0xe2a019),
            selectedSwatch: selectedSwatch,
            swatchesEnabled: usable && input.ledReady,
            pipModes: pipModes,
            pipMode: pipMode,
            pipEnabled: usable && state[0xa5] != nil && pipSupported,
            showsCornerAndSize: pipMode == .pip,
            pipCorner: packedSizePosition.flatMap { PiPCorner(rawValue: pipPosition.extract($0)) },
            pipSize: packedSizePosition.map { pipSize.extract($0) },
            pipSizeOptions: caps?.allowedChoices(pipSize) ?? pipSize.choices,
            pipSources: caps?.allowedChoices(pipInput) ?? [],
            pipSource: state[0x60].map { pipInput.extract($0.current) },
            swapEnabled: usable && (pipMode == .pip || pipMode == .pbp) && swapSupported,
            message: input.message,
            messageIsError: input.messageIsError)
    }
}

/// When a level slider sends: on release of a drag (handled by the view) and for every keyboard or
/// VoiceOver step, which arrives without a drag. A draft that matches the monitor value is a resync, not a change.
enum LevelCommit {
    static func value(draft: Double, editing: Bool, current: Int?) -> Int? {
        let rounded = Int(draft.rounded())
        guard !editing, let current, rounded != current else { return nil }
        return rounded
    }
}
