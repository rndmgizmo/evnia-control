import AppKit
import ServiceManagement

enum LoginItemState { case off, enabled, requiresApproval, unavailable }
protocol LoginItemServicing {
    var state: LoginItemState { get }
    func register() throws
    func unregister() throws
}
private struct SystemLoginItemService: LoginItemServicing {
    var state: LoginItemState {
        switch SMAppService.mainApp.status {
        case .notRegistered: return .off
        case .enabled: return .enabled
        case .requiresApproval: return .requiresApproval
        case .notFound: return .unavailable
        @unknown default: return .unavailable
        }
    }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
}

/// The OS registration is the source of truth. No optimistic, separately saved toggle.
final class LoginItemManager {
    private let service: LoginItemServicing
    let canConfigure: Bool
    private(set) var state: LoginItemState = .off
    private(set) var errorMessage: String?
    var onUpdate: (() -> Void)?
    var isSelected: Bool { state == .enabled || state == .requiresApproval }
    var statusText: String {
        if !canConfigure { return "Zum Aktivieren die App zuerst in Programme installieren und von dort öffnen." }
        if let errorMessage { return errorMessage }
        switch state {
        case .off: return "Automatischer Start ist ausgeschaltet."
        case .enabled: return "Aktiv · startet beim Anmelden nur in der Menübar."
        case .requiresApproval: return "In macOS noch erlauben: Systemeinstellungen → Allgemein → Anmeldeobjekte."
        case .unavailable: return "Anmeldeobjekt derzeit nicht verfügbar. Die installierte App erneut öffnen."
        }
    }
    init(service: LoginItemServicing? = nil, canConfigure: Bool? = nil) {
        self.service = service ?? SystemLoginItemService()
        let url = Bundle.main.bundleURL.standardizedFileURL
        let parents = [URL(fileURLWithPath:"/Applications"),FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]
        self.canConfigure = canConfigure ?? (url.pathExtension == "app" && parents.contains { url.path.hasPrefix($0.path + "/") } && !CommandLine.arguments.contains("--ui-preview"))
        refresh()
    }
    func refresh() { state = service.state; onUpdate?() }
    func setEnabled(_ enabled: Bool) {
        guard canConfigure else { onUpdate?(); return }
        state = service.state
        errorMessage = nil
        do {
            if enabled && state != .enabled && state != .requiresApproval { try service.register() }
            if !enabled && (state == .enabled || state == .requiresApproval) { try service.unregister() }
        } catch { errorMessage = "Automatischer Start konnte nicht geändert werden: " + error.localizedDescription }
        refresh()
    }
    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}

enum AppLaunchMode {
    /// Evaluate at didFinishLaunching, when the launch Apple event is available.
    static func startsInBackground(event: NSAppleEventDescriptor?, arguments: [String]) -> Bool {
        if arguments.contains("--background") { return true }
        return event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword:keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}
