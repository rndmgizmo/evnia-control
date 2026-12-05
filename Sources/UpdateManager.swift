import AppKit
import Sparkle

/// Sparkle owns downloading, signature verification, atomic replacement and relaunch.
/// Its normal termination request passes through AppDelegate's queued LED restoration.
final class UpdateManager: NSObject, SPUUpdaterDelegate {
    private lazy var controller = SPUStandardUpdaterController(startingUpdater:false,updaterDelegate:self,userDriverDelegate:nil)
    private var observation: NSKeyValueObservation?
    var onUpdate: (() -> Void)?
    /// Called right before Sparkle quits the app to install an update.
    var onWillRelaunch: (() -> Void)?
    func updaterWillRelaunchApplication(_ updater: SPUUpdater) { onWillRelaunch?() }
    var canCheck: Bool { controller.updater.canCheckForUpdates }
    var automaticChecks: Bool { controller.updater.automaticallyChecksForUpdates }
    var lastCheck: Date? { controller.updater.lastUpdateCheckDate }
    var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] as? String ?? "–") (\(info["CFBundleVersion"] as? String ?? "–"))"
    }
    func start() {
        observation = controller.updater.observe(\.canCheckForUpdates,options:[.initial,.new]) { [weak self] _,_ in
            DispatchQueue.main.async { self?.onUpdate?() }
        }
        controller.startUpdater()
    }
    @objc func checkForUpdates(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps:true)
        controller.checkForUpdates(sender)
    }
    func setAutomaticChecks(_ value: Bool) {
        controller.updater.automaticallyChecksForUpdates = value
        onUpdate?()
    }
    func attachMenuItem(to menu: NSMenu) {
        let item = menu.addItem(withTitle:"Nach Updates suchen …",action:#selector(SPUStandardUpdaterController.checkForUpdates(_:)),keyEquivalent:"")
        item.target = controller
    }
    func showReleases() {
        if let url = URL(string:"https://github.com/rndmgizmo/evnia-control/releases") { NSWorkspace.shared.open(url) }
    }
}

final class UpdateView: NSObject {
    let view = NSScrollView()
    private let manager: UpdateManager
    private let loginItem: LoginItemManager
    private let loginToggle = NSButton(checkboxWithTitle:"Beim Anmelden starten",target:nil,action:nil)
    private let loginStatus = NSTextField(wrappingLabelWithString:"")
    private let loginSettings = NSButton(title:"Anmeldeobjekte in macOS öffnen …",target:nil,action:nil)
    private let check = NSButton(title:"Nach Updates suchen …",target:nil,action:nil)
    private let automatic = NSButton(checkboxWithTitle:"Automatisch nach Updates suchen",target:nil,action:nil)
    private let lastCheck = NSTextField(wrappingLabelWithString:"")
    init(manager: UpdateManager, loginItem: LoginItemManager) {
        self.manager = manager; self.loginItem = loginItem
        super.init()
        view.hasVerticalScroller = true; view.drawsBackground = false
        let document = FlippedDocumentView(); document.translatesAutoresizingMaskIntoConstraints = false
        view.documentView = document
        let root = NSStackView(); root.orientation = .vertical; root.alignment = .leading; root.spacing = 16
        root.translatesAutoresizingMaskIntoConstraints = false; document.addSubview(root)
        NSLayoutConstraint.activate([document.widthAnchor.constraint(equalTo:view.contentView.widthAnchor),root.leadingAnchor.constraint(equalTo:document.leadingAnchor,constant:20),root.trailingAnchor.constraint(equalTo:document.trailingAnchor,constant:-20),root.topAnchor.constraint(equalTo:document.topAnchor,constant:20),root.bottomAnchor.constraint(equalTo:document.bottomAnchor,constant:-20)])
        func label(_ text: String, _ size: CGFloat = 12) {
            let field = NSTextField(wrappingLabelWithString:text); field.font = .systemFont(ofSize:size)
            root.addArrangedSubview(field); field.widthAnchor.constraint(equalTo:root.widthAnchor).isActive = true
        }
        label("App-Einstellungen",20); label("Installiert: Evnia Control " + manager.version)
        label("Start beim Anmelden",15)
        loginToggle.target = self; loginToggle.action = #selector(toggleLogin); root.addArrangedSubview(loginToggle)
        label("Startet automatisch nur in der Menübar – ohne Fenster und ohne Dock-Symbol. „App öffnen“ zeigt das Fenster bei Bedarf wieder an.")
        loginStatus.font = .systemFont(ofSize:11); loginStatus.textColor = .secondaryLabelColor; root.addArrangedSubview(loginStatus)
        loginStatus.widthAnchor.constraint(equalTo:root.widthAnchor).isActive = true
        loginSettings.target = self; loginSettings.action = #selector(openLoginSettings); loginSettings.bezelStyle = .rounded; root.addArrangedSubview(loginSettings)
        label("Updates",15)
        label("Neue Versionen werden von GitHub geladen und vor der Installation auf ihre Signatur geprüft. Mit „Installieren und neu starten“ aktualisiert sich die App selbst. Deine Einstellungen bleiben erhalten.")
        check.target = manager; check.action = #selector(UpdateManager.checkForUpdates(_:)); check.bezelStyle = .rounded
        root.addArrangedSubview(check)
        automatic.target = self; automatic.action = #selector(toggleAutomatic); root.addArrangedSubview(automatic)
        label("Die automatische Suche ist zunächst ausgeschaltet. Wenn du sie aktivierst, sucht die App ungefähr einmal täglich. Downloads und Installation bestätigst du selbst. Dabei erhält GitHub deine IP-Adresse; Monitor- und App-Status werden nicht übertragen.")
        lastCheck.font = .systemFont(ofSize:11); lastCheck.textColor = .secondaryLabelColor; root.addArrangedSubview(lastCheck)
        let releases = NSButton(title:"Versionen auf GitHub öffnen",target:self,action:#selector(openReleases)); releases.bezelStyle = .rounded; root.addArrangedSubview(releases)
        label("Für Updates muss die App in einem beschreibbaren Programme-Ordner liegen. Eine im DMG gestartete Kopie zuerst nach Programme ziehen.")
        refresh()
    }
    func refresh() {
        loginToggle.isEnabled = loginItem.canConfigure
        loginToggle.state = loginItem.isSelected ? .on : .off
        loginStatus.stringValue = loginItem.statusText
        loginSettings.isHidden = loginItem.state != .requiresApproval
        check.isEnabled = manager.canCheck
        automatic.state = manager.automaticChecks ? .on : .off
        lastCheck.stringValue = manager.lastCheck.map { "Letzte Suche: " + DateFormatter.localizedString(from:$0,dateStyle:.medium,timeStyle:.short) } ?? "Noch nicht nach Updates gesucht."
    }
    @objc private func toggleAutomatic() { manager.setAutomaticChecks(automatic.state == .on) }
    @objc private func toggleLogin() { loginItem.setEnabled(loginToggle.state == .on) }
    @objc private func openLoginSettings() { loginItem.openSystemSettings() }
    @objc private func openReleases() { manager.showReleases() }
}
