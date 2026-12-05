import AppKit
import CoreGraphics

final class FlippedDocumentView: NSView { override var isFlipped: Bool { true } }

final class SettingRow: NSObject {
    let spec: ControlSpec
    let view = NSStackView()
    let popup = NSPopUpButton()
    let slider = NSSlider(value: 0, minValue: 0, maxValue: 100, target: nil, action: nil)
    let number = NSTextField(labelWithString: "–")
    let detail = NSTextField(wrappingLabelWithString: "Wird ausgelesen …")
    let button = NSButton()
    var values: [Int] = []
    var enabled = false
    var onApply: ((SettingRow) -> Void)?
    init(_ spec: ControlSpec) {
        self.spec = spec
        super.init()
        view.orientation = .vertical; view.alignment = .leading; view.spacing = 5
        let title = NSTextField(labelWithString: spec.title)
        title.font = .systemFont(ofSize: 13, weight: .medium)
        title.widthAnchor.constraint(equalToConstant: 230).isActive = true
        let row = NSStackView(views: [title]); row.orientation = .horizontal; row.spacing = 10
        if !spec.action && !spec.readOnly {
            if spec.choices.isEmpty {
                slider.widthAnchor.constraint(equalToConstant: 185).isActive = true
                slider.target = self; slider.action = #selector(draftChanged)
                slider.setAccessibilityLabel(spec.title)
                number.widthAnchor.constraint(equalToConstant: 40).isActive = true
                number.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
                row.addArrangedSubview(slider); row.addArrangedSubview(number)
            } else {
                popup.widthAnchor.constraint(equalToConstant: 235).isActive = true
                popup.target = self; popup.action = #selector(draftChanged)
                popup.setAccessibilityLabel(spec.title)
                row.addArrangedSubview(popup)
            }
        } else if spec.readOnly { row.addArrangedSubview(number) }
        if !spec.readOnly {
            button.title = spec.action ? "Starten …" : "Anwenden"
            button.target = self; button.action = #selector(apply)
            button.bezelStyle = .rounded
            button.setAccessibilityLabel(spec.title + " anwenden")
            row.addArrangedSubview(button)
        }
        view.addArrangedSubview(row)
        detail.font = .systemFont(ofSize: 11); detail.textColor = .secondaryLabelColor
        detail.widthAnchor.constraint(equalToConstant: 680).isActive = true
        view.addArrangedSubview(detail)
        setBusy(true)
    }
    var selectedValue: Int {
        if spec.action { return 1 }
        if spec.choices.isEmpty { return Int(slider.doubleValue.rounded()) }
        return values.indices.contains(popup.indexOfSelectedItem) ? values[popup.indexOfSelectedItem] : -1
    }
    @objc private func draftChanged() {
        if spec.choices.isEmpty { number.stringValue = "\(selectedValue)" }
        detail.stringValue = "Noch nicht angewendet."
    }
    @objc private func apply() { onApply?(self) }
    func setBusy(_ busy: Bool) {
        button.isEnabled = enabled && !busy
        slider.isEnabled = enabled && !busy
        popup.isEnabled = enabled && !busy
    }
    func display(value: VCPValue?, caps: CapabilityMap, lock: String?, error: String?) {
        enabled = value != nil && caps.supports(spec) && lock == nil && !spec.readOnly
        guard let value else {
            detail.stringValue = caps.supports(spec) ? (error ?? "Derzeit nicht auslesbar.") : "Von dieser Firmware nicht über die Schnittstelle angeboten."
            setBusy(false); return
        }
        let current = spec.extract(value.current)
        if !spec.choices.isEmpty {
            var options = caps.allowedChoices(spec)
            if spec.code == 0xdc {
                let hdr = (32...51).contains(current)
                options = options.filter { hdr ? (32...51).contains($0.value) : $0.value < 32 }
            }
            values = options.map(\.value)
            popup.removeAllItems(); popup.addItems(withTitles: options.map(\.title))
            if let index = values.firstIndex(of: current) { popup.selectItem(at: index) }
            else {
                popup.addItem(withTitle: "Aktuell: \(current)")
                values.append(current); popup.selectItem(at: values.count - 1)
            }
        } else if !spec.readOnly && !spec.action {
            let maximum = min(value.maximum, spec.range.upperBound)
            if maximum < spec.range.lowerBound || current > maximum || current < spec.range.lowerBound { enabled = false }
            slider.minValue = Double(spec.range.lowerBound)
            slider.maxValue = Double(max(spec.range.lowerBound, maximum))
            slider.doubleValue = Double(current)
        }
        number.stringValue = "\(current)"
        if let lock { detail.stringValue = lock }
        else if spec.readOnly { detail.stringValue = "Nur Anzeige · vom Monitor gelesen" }
        else if spec.action { detail.stringValue = spec.id == "refresh" ? "Pflegevorgang mit vorheriger Bestätigung." : "Nur bei aktivem PIP/PBP." }
        else { detail.stringValue = "Vom Monitor gelesen" + (spec.note.isEmpty ? "" : " · " + spec.note) }
        setBusy(false)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTabViewDelegate {
    private var window: NSWindow!
    private let monitor = Monitor()
    private let queue = DispatchQueue(label: "local.evniamac.usb")
    private lazy var loader = StateLoader(monitor: monitor)
    private let integrations = IntegrationManager()
    private let updates = UpdateManager()
    private let loginItem = LoginItemManager()
    private var updateView: UpdateView!
    private var integrationView: IntegrationView!
    private lazy var integrationLighting = IntegrationLighting(monitor: monitor)
    private let lightingRequest = LatestLightingRequest()
    private var statusLightActive = false
    private let tabs = NSTabView()
    private let connection = NSTextField(labelWithString: "Monitor wird verbunden …")
    private let status = NSTextField(wrappingLabelWithString: "Die Verbindung wird geprüft. Einstellungen werden beim Start nur ausgelesen.")
    private let refresh = NSButton(title: "Werte neu laden", target: nil, action: nil)
    private let reconnectButton = NSButton(title: "USB neu verbinden", target: nil, action: nil)
    private let color = NSColorWell()
    private let colorLevel = NSSlider(value: 60, minValue: 0, maxValue: 100, target: nil, action: nil)
    private var colorApply: NSButton!
    private var colorRelease: NSButton!
    private var rows: [[SettingRow]] = []
    private var caps: CapabilityMap?
    private let quickCodes = quickControlCodes
    /// Whether the last connect/apply/color/release ended in an error; the menu bar shows that message in red.
    private var statusIsError = false
    private var busy = false
    private var ledReady = false
    private var statusItem: NSStatusItem!
    private var quickMenu: MenuBarController!
    private var quickState: [Int: VCPValue] = [:]
    private var ownColorActive = false
    private var pendingPage = false
    // Connection lifecycle: USB hot-plug, wake from sleep, retries and quitting.
    private var usbWatcher: USBDeviceWatcher?
    private var connectionSync: DispatchWorkItem?
    private var pendingSync = false
    private var connectRetries = 0
    private var pendingTermination: Int?
    private var terminationAttempt = 0
    private var powerOffPending = false
    private var updateRelaunchPending = false
    private static let terminationTimeout: TimeInterval = 8

    func applicationDidFinishLaunching(_ notification: Notification) {
        let backgroundLaunch = AppLaunchMode.startsInBackground(event:NSAppleEventManager.shared().currentAppleEvent,arguments:CommandLine.arguments)
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"), let icon = NSImage(contentsOf: url) {
            NSApp.applicationIconImage = icon
        }
        let menu = NSMenu(), item = NSMenuItem(), appMenu = NSMenu()
        menu.addItem(item); item.submenu = appMenu
        updates.attachMenuItem(to:appMenu)
        let settings = appMenu.addItem(withTitle:"App-Einstellungen …",action:#selector(showAppSettings),keyEquivalent:",")
        settings.target = self
        appMenu.addItem(.separator())
        let quick = appMenu.addItem(withTitle: "Schnellsteuerung", action: #selector(toggleQuickMenu), keyEquivalent: "e")
        quick.target = self; quick.keyEquivalentModifierMask = [.command, .option]
        let close = appMenu.addItem(withTitle:"Fenster schließen",action:#selector(closeMainWindow),keyEquivalent:"w")
        close.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Evnia Control beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = menu
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 730), styleMask: [.titled,.closable,.miniaturizable,.resizable], backing: .buffered, defer: false)
        window.title = "Evnia Control"; window.minSize = NSSize(width: 860, height: 630)
        window.isReleasedWhenClosed = false; window.delegate = self; window.center()
        let content = NSView(); window.contentView = content
        let root = NSStackView(); root.orientation = .vertical; root.alignment = .leading; root.spacing = 12
        root.translatesAutoresizingMaskIntoConstraints = false; content.addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            root.topAnchor.constraint(equalTo: content.topAnchor, constant: 22),
            root.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -18)
        ])
        let heading = NSTextField(labelWithString: "Evnia Control")
        heading.font = .systemFont(ofSize: 26, weight: .semibold)
        let version = NSTextField(labelWithString:"Version " + updates.version); version.font = .systemFont(ofSize:11); version.textColor = .secondaryLabelColor
        let headingRow = NSStackView(views:[heading,NSView(),version]); headingRow.spacing = 16
        root.addArrangedSubview(headingRow); headingRow.widthAnchor.constraint(equalTo:root.widthAnchor).isActive = true
        connection.textColor = .secondaryLabelColor; connection.font = .systemFont(ofSize: 12)
        root.addArrangedSubview(connection)
        tabs.delegate = self; tabs.translatesAutoresizingMaskIntoConstraints = false
        for (index, page) in controlPages.enumerated() {
            let tab = NSTabViewItem(identifier: index); tab.label = page.title
            let scroll = NSScrollView(); scroll.hasVerticalScroller = true; scroll.drawsBackground = false
            let stack = NSStackView(); stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 16
            stack.translatesAutoresizingMaskIntoConstraints = false
            let document = FlippedDocumentView(); document.translatesAutoresizingMaskIntoConstraints = false
            document.addSubview(stack); scroll.documentView = document
            NSLayoutConstraint.activate([
                document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
                stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 20),
                stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -20),
                stack.topAnchor.constraint(equalTo: document.topAnchor, constant: 20),
                stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -20)
            ])
            let title = NSTextField(labelWithString: page.title); title.font = .systemFont(ofSize: 20, weight: .semibold)
            stack.addArrangedSubview(title)
            let note = NSTextField(wrappingLabelWithString: page.note); note.textColor = .secondaryLabelColor; note.font = .systemFont(ofSize: 12)
            stack.addArrangedSubview(note); note.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            var pageRows: [SettingRow] = []
            for spec in page.controls {
                let row = SettingRow(spec); row.onApply = { [weak self] row in self?.apply(row) }
                stack.addArrangedSubview(row.view); pageRows.append(row)
                let line = NSBox(); line.boxType = .separator; stack.addArrangedSubview(line)
                line.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
            if page.title == "Ambiglow" { addFreeColor(to: stack) }
            rows.append(pageRows); tab.view = scroll; tabs.addTabViewItem(tab)
        }
        integrationView = IntegrationView(manager: integrations)
        let integrationTab = NSTabViewItem(identifier: "integrations"); integrationTab.label = "Integrationen"; integrationTab.view = integrationView.view
        tabs.addTabViewItem(integrationTab)
        updateView = UpdateView(manager:updates,loginItem:loginItem)
        let updateTab = NSTabViewItem(identifier:"updates"); updateTab.label = "App"; updateTab.view = updateView.view
        tabs.addTabViewItem(updateTab)
        loginItem.onUpdate = { [weak self] in self?.updateView?.refresh() }
        updates.onWillRelaunch = { [weak self] in self?.updateRelaunchPending = true }
        updates.onUpdate = { [weak self] in self?.updateView.refresh(); self?.quickMenu?.setUpdateAvailable(self?.updates.canCheck ?? false) }
        root.addArrangedSubview(tabs)
        tabs.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        tabs.heightAnchor.constraint(greaterThanOrEqualToConstant: 400).isActive = true
        status.font = .systemFont(ofSize: 12); status.textColor = .secondaryLabelColor
        root.addArrangedSubview(status); status.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        refresh.target = self; refresh.action = #selector(refreshPage); refresh.bezelStyle = .rounded
        reconnectButton.target = self; reconnectButton.action = #selector(reconnect); reconnectButton.bezelStyle = .rounded
        let updateButton = NSButton(title:"Nach Updates suchen …",target:updates,action:#selector(UpdateManager.checkForUpdates(_:))); updateButton.bezelStyle = .rounded
        let footer = NSStackView(views: [refresh, reconnectButton,updateButton]); footer.spacing = 12
        root.addArrangedSubview(footer)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "display", accessibilityDescription: "Evnia Control")
        quickMenu = MenuBarController()
        quickMenu.onOpen = { [weak self] in self?.refreshQuickValues() }
        quickMenu.onRefresh = { [weak self] in self?.refreshQuickValues(force: true) }
        quickMenu.onSet = { [weak self] id, value in self?.applyQuickSetting(id, value: value) }
        quickMenu.onColor = { [weak self] selected in
            guard let self else { return }
            if let selected { self.color.color = selected }
            self.applyColor()
        }
        quickMenu.onRelease = { [weak self] in self?.releaseLighting() }
        quickMenu.onShowWindow = { [weak self] in self?.showWindow() }
        quickMenu.onCheckUpdates = { [weak self] in self?.updates.checkForUpdates(nil) }
        quickMenu.onShowAppSettings = { [weak self] in self?.showAppSettings() }
        quickMenu.onShowIntegrations = { [weak self] in
            guard let self else { return }
            self.tabs.selectTabViewItem(at:controlPages.count); self.showWindow()
        }
        quickMenu.onToggleIntegrations = { [weak self] in
            guard let self else { return }; self.integrations.setEnabled(!self.integrations.enabled)
        }
        integrations.onLight = { [weak self] color in self?.applyStatusLight(color) }
        integrations.onUpdate = { [weak self] in
            guard let self else { return }
            self.integrationView.refresh()
            self.quickMenu.setIntegrationStatus(self.integrations.summary,enabled:self.integrations.enabled)
        }
        statusItem.button?.target = self; statusItem.button?.action = #selector(toggleQuickMenu)
        if !backgroundLaunch { showWindow() }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(systemWillPowerOff), name: NSWorkspace.willPowerOffNotification, object: nil)
        if CommandLine.arguments.contains("--ui-preview") {
            connection.stringValue = "Oberflächenvorschau · keine Monitorverbindung"
            status.stringValue = "Vorschau: Monitor und Statuslicht werden nicht angesteuert."
            setBusy(false)
            quickMenu.showPreview()
        } else {
            usbWatcher = USBDeviceWatcher(devices: [Monitor.ddcDevice, Monitor.lightingDevice]) { [weak self] change in
                self?.usbChanged(change)
            }
            usbWatcher?.start()
            workspace.addObserver(self, selector: #selector(systemDidWake), name: NSWorkspace.didWakeNotification, object: nil)
            connect(); integrations.start()
        }
        updates.start()
    }
    private func addFreeColor(to stack: NSStackView) {
        let title = NSTextField(labelWithString: "Eigene Farbe vom Mac")
        title.font = .systemFont(ofSize: 17, weight: .semibold); stack.addArrangedSubview(title)
        color.color = NSColor(srgbRed: 0.56, green: 0.967, blue: 0.332, alpha: 1)
        if #available(macOS 14.0, *) { color.supportsAlpha = false }
        color.widthAnchor.constraint(equalToConstant: 70).isActive = true
        color.setAccessibilityLabel("Eigene Ambiglow-Farbe")
        colorLevel.widthAnchor.constraint(equalToConstant: 180).isActive = true
        colorLevel.setAccessibilityLabel("Helligkeit der eigenen Ambiglow-Farbe")
        colorApply = NSButton(title: "Farbe anwenden", target: self, action: #selector(applyColor)); colorApply.bezelStyle = .rounded
        colorRelease = NSButton(title: "Zur Monitorsteuerung", target: self, action: #selector(releaseLighting)); colorRelease.bezelStyle = .rounded
        let label = NSTextField(labelWithString: "Lichtstärke")
        let row = NSStackView(views: [color,label,colorLevel,colorApply]); row.spacing = 12
        stack.addArrangedSubview(row); stack.addArrangedSubview(colorRelease)
    }
    private var pageIndex: Int { tabs.indexOfTabViewItem(tabs.selectedTabViewItem!) }
    @objc private func showWindow() {
        guard NSApp.modalWindow == nil, window.attachedSheet == nil, quickMenu?.popover.isShown != true else { return }
        NSApp.setActivationPolicy(.regular)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        if caps != nil && !busy { loadPage() }
    }
    @objc private func showAppSettings() {
        tabs.selectTabViewItem(at:controlPages.count+1)
        loginItem.refresh(); showWindow()
    }
    func applicationDidBecomeActive(_ notification: Notification) { loginItem.refresh() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showWindow(); return true }
    @objc private func toggleQuickMenu() { if let button = statusItem.button { quickMenu.toggle(from: button) } }
    private func updateQuickMenu(_ message: String? = nil) {
        quickMenu?.update(state: quickState, caps: caps, ledReady: ledReady, ownColor: ownColorActive, statusLight: statusLightActive,
                          busy: busy, message: message ?? status.stringValue,
                          connection: connection.stringValue, messageIsError: statusIsError)
    }
    private func setBusy(_ value: Bool) {
        busy = value
        rows.flatMap { $0 }.forEach { $0.setBusy(value) }
        refresh.isEnabled = !value && pageIndex < controlPages.count
        reconnectButton.isEnabled = !value
        colorApply?.isEnabled = ledReady && !value; colorRelease?.isEnabled = ledReady && !value
        color.isEnabled = ledReady && !value; colorLevel.isEnabled = ledReady && !value
        quickMenu?.setBusy(value)
        if !value && pendingSync {
            pendingSync = false
            DispatchQueue.main.async { self.syncConnection() }
        }
    }
    private func connect(forceCapabilities: Bool = false) {
        setBusy(true); statusIsError = false; status.stringValue = "Funktionsliste wird vom Monitor gelesen …"
        queue.async {
            do {
                let capabilities = try CapabilityMap(self.monitor.capabilities(forceRefresh: forceCapabilities))
                let quick = self.loader.quick(caps: capabilities)
                let lighting = (try? self.monitor.prepareLighting()) != nil
                DispatchQueue.main.async {
                    self.connectRetries = 0
                    self.caps = capabilities; self.quickState = quick.state; self.ledReady = lighting; self.setBusy(false)
                    self.updateQuickMenu()
                    self.integrations.refreshOutput()
                    let count = controlPages.flatMap(\.controls).filter { capabilities.supports($0) }.count
                    let display = NSScreen.screens.first { $0.localizedName.contains("49M2C8900") }
                    var timing = ""
                    if let number = display?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                       let mode = CGDisplayCopyDisplayMode(number.uint32Value) {
                        timing = " · \(mode.pixelWidth) × \(mode.pixelHeight)"
                        if mode.refreshRate > 0 { timing += " · \(Int(mode.refreshRate.rounded())) Hz" }
                    }
                    self.connection.stringValue = "Philips 49M2C8900\(timing) · \(count) Einstellungen · USB verbunden"
                    self.loadPage()
                }
            } catch {
                let message = String(describing: error)
                DispatchQueue.main.async {
                    self.statusIsError = true
                    self.setBusy(false); self.status.stringValue = message; self.connection.stringValue = "USB-Verbindung prüfen"; self.updateQuickMenu(message)
                    self.scheduleConnectRetry()
                }
            }
        }
    }
    @objc private func refreshPage() { if caps == nil { connect(forceCapabilities: true) } else { loadPage(force: true) } }
    @objc private func reconnect() {
        guard !busy else { return }
        setBusy(true); status.stringValue = "USB-Verbindung wird neu aufgebaut …"
        lightingRequest.invalidate(); ledReady = false; statusLightActive = false
        queue.async {
            // Dropped USB handles are discarded even when the old connection cannot restore LEDs.
            try? self.integrationLighting.restore()
            try? self.monitor.disconnect()
            self.integrationLighting.discard()
            self.loader.invalidate()
            DispatchQueue.main.async { self.caps = nil; self.ledReady = false; self.ownColorActive = false; self.quickState = [:]; self.setBusy(false); self.connect(forceCapabilities: true) }
        }
    }
    private func refreshQuickValues(message: String? = nil, force: Bool = false) {
        if CommandLine.arguments.contains("--ui-preview") { quickMenu?.setMessage("Vorschau · keine Monitorverbindung"); return }
        guard !busy else { quickMenu?.setMessage("Monitorwerte werden aktualisiert …"); return }
        guard let capabilities = caps else { connect(); return }
        setBusy(true); quickMenu.setMessage("Monitorwerte werden aktualisiert …")
        let expected = quickControlSpecs(supportedBy: capabilities).count
        queue.async {
            let values = self.loader.quick(caps: capabilities, force: force).state
            DispatchQueue.main.async {
                self.quickState = values; self.setBusy(false)
                if message == nil { self.statusIsError = false }
                let text = message ?? (values.count >= expected ? "Änderungen werden direkt am Monitor bestätigt." : "Einige Monitorwerte sind nicht verfügbar. Bitte USB-Verbindung prüfen.")
                self.status.stringValue = text; self.updateQuickMenu(text)
                if self.pendingPage { self.loadPage() }
            }
        }
    }
    private func applyQuickSetting(_ id: String, value: Int) {
        guard !busy, let spec = controlPages.flatMap(\.controls).first(where: { $0.id == id }) else { return }
        var raw = value
        if id == "brightness" || id == "volume" {
            guard let maximum = quickState[spec.code]?.maximum, maximum > 0 else { return }
            raw = Int((Double(value) / 100 * Double(maximum)).rounded())
        }
        applySetting(spec, value: raw)
    }
    func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        updateView?.refresh()
        guard caps != nil else { return }
        refresh.isEnabled = !busy && pageIndex < controlPages.count
        guard pageIndex < controlPages.count else { integrationView?.refresh(); return }
        if busy { pendingPage = true } else { loadPage() }
    }
    private func lockReason(_ spec: ControlSpec, state: [Int: VCPValue]) -> String? {
        let mode = state[0xdc]?.current ?? -1
        let hdr = (33...51).contains(mode)
        let pip = (state[0xa5]?.current ?? 0) != 0
        if state[0xdc] == nil && (spec.hdrLocked || ["temperature","gamut","gamma","red","green","blue"].contains(spec.id)) {
            return "Bildmodus nicht auslesbar. Werte neu laden."
        }
        if state[0xa5] == nil && ["adaptive","crosshair","shadow","sniper","lag","frame","audioInput"].contains(spec.id) {
            return "PIP/PBP-Zustand nicht auslesbar. Werte neu laden."
        }
        if spec.hdrLocked && hdr { return "Im aktiven HDR-Modus gesperrt. HDR in macOS ausschalten und Werte neu laden." }
        if hdr && ["temperature","gamut","gamma","red","green","blue"].contains(spec.id) { return "Diese Farbeinstellung gehört zum SDR-Bildmodus." }
        if spec.id == "image", let mode = state[0xdc]?.current, mode == 32 { return nil }
        if pip && ["adaptive","crosshair","shadow","sniper","lag","frame"].contains(spec.id) { return "Bei aktivem PIP/PBP gesperrt." }
        if ["frameSize","frameLight","frameContrast","frameX","frameY"].contains(spec.id), state[0xe2a008]?.current == 0 { return "Zuerst SmartFrame einschalten." }
        if spec.id == "frame" && [0,14].contains(mode) { return "SmartFrame ist in Standard und EasyRead gesperrt." }
        if ["frame","lag"].contains(spec.id), (state[0xe2a006]?.current ?? 0) != 0 { return "Bei aktivem Scharfschützen gesperrt." }
        if spec.id == "sniperPosition" && state[0xe2a006]?.current == 0 { return "Zuerst den Scharfschützen einschalten." }
        if spec.id == "audioInput" && !pip { return "Audio-Signalquelle ist für PIP/PBP verfügbar." }
        if spec.id.hasPrefix("pip") && spec.id != "pip" && !pip { return "Zuerst PIP oder PBP einschalten." }
        if spec.id.hasPrefix("ambi") && spec.id != "ambiMode" {
            let lightMode = state[0xe2a019]?.current ?? 0
            if lightMode == 0 { return "Zuerst einen Ambiglow-Lichtmodus wählen." }
            if lightMode == 1 && spec.id != "ambiBrightness" { return "Dieser Parameter wird beim Folgen des Videos automatisch gesteuert." }
            if lightMode == 2 && ["ambiBrightness","ambiSpeed"].contains(spec.id) { return "Dieser Parameter wird beim Folgen des Audios automatisch gesteuert." }
            if lightMode == 7 && spec.id == "ambiSpeed" { return "Statische Beleuchtung hat keine Geschwindigkeit." }
        }
        return nil
    }
    private func loadPage(message: String? = nil, force: Bool = false) {
        guard !busy, pageIndex < controlPages.count, let capabilities = caps else { return }
        let index = pageIndex, page = controlPages[index]
        setBusy(true); status.stringValue = "\(page.title): aktuelle Werte werden ausgelesen …"
        pendingPage = false
        queue.async {
            let result = self.loader.load(specs: page.controls, dependencies: StateLoader.dependencies(for: page),
                                          caps: capabilities, force: force) { partial in
                DispatchQueue.main.async {
                    for row in self.rows[index] where partial.values[row.spec.id] != nil || partial.errors[row.spec.id] != nil {
                        row.display(value: partial.values[row.spec.id], caps: capabilities,
                                    lock: self.lockReason(row.spec, state: partial.state), error: partial.errors[row.spec.id])
                        row.setBusy(true)
                    }
                }
            }
            DispatchQueue.main.async {
                for row in self.rows[index] {
                    row.display(value: result.values[row.spec.id], caps: capabilities,
                                lock: self.lockReason(row.spec, state: result.state), error: result.errors[row.spec.id])
                }
                self.setBusy(false)
                if message == nil { self.statusIsError = false }
                self.status.stringValue = message ?? "Werte vom Monitor geladen. Änderungen werden erst mit „Anwenden“ übertragen."
                let readCodes = Set(StateLoader.dependencies(for: page) + page.controls.filter { $0.eqBand == nil }.map(\.code))
                for code in self.quickCodes where readCodes.contains(code) { self.quickState[code] = result.state[code] }
                self.updateQuickMenu()
                if index != self.pageIndex || self.pendingPage { self.loadPage() }
            }
        }
    }
    private func apply(_ row: SettingRow) {
        guard !busy, caps != nil else { return }
        let spec = row.spec, value = row.selectedValue
        if let warning = spec.warning {
            let alert = NSAlert(); alert.messageText = spec.title; alert.informativeText = warning
            alert.addButton(withTitle: spec.action ? "Starten" : "Ändern"); alert.addButton(withTitle: "Abbrechen")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        applySetting(spec, value: value)
    }
    private func applySetting(_ spec: ControlSpec, value: Int) {
        guard !busy, let capabilities = caps else { return }
        if (0xe2a019...0xe2a01e).contains(spec.code) { integrations.pauseForManualControl(); lightingRequest.invalidate() }
        setBusy(true); statusIsError = false; status.stringValue = "\(spec.title) wird übertragen …"
        quickMenu?.setMessage(status.stringValue)
        queue.async {
            self.loader.invalidate()
            let message: String
            var failed = false
            do {
                if (0xe2a019...0xe2a01e).contains(spec.code) { try self.integrationLighting.restore() }
                message = try self.monitor.changeSetting(spec, to: value, caps: capabilities)
            }
            catch { message = String(describing: error); failed = true }
            let fresh = self.loader.quick(caps: capabilities).state
            let captured = failed
            DispatchQueue.main.async {
                self.statusIsError = captured
                self.quickState = fresh
                if (0xe2a019...0xe2a01e).contains(spec.code) { self.statusLightActive = false }
                if spec.id == "ambiMode" { self.ownColorActive = false }
                self.setBusy(false)
                if self.window.isVisible { self.loadPage(message: message) }
                else { self.refreshQuickValues(message: message) }
            }
        }
    }
    @objc private func applyColor() {
        guard !busy, let rgb = color.color.usingColorSpace(.sRGB) else { return }
        let factor = colorLevel.doubleValue / 100
        func channel(_ component: CGFloat) -> UInt8 { UInt8(min(255, max(0, (Double(component) * factor * 255).rounded()))) }
        let red = channel(rgb.redComponent), green = channel(rgb.greenComponent), blue = channel(rgb.blueComponent)
        integrations.pauseForManualControl(); lightingRequest.invalidate()
        setBusy(true); statusIsError = false; status.stringValue = "Eigene Farbe wird übertragen …"
        quickMenu?.setMessage(status.stringValue)
        queue.async {
            let message: String
            var active = false
            self.loader.invalidate()
            do {
                try self.integrationLighting.restore()
                try self.monitor.setColor(red: red, green: green, blue: blue)
                active = true
                let expected = Array(repeating: [red,green,blue], count:44).flatMap { $0 }
                let confirmed = (try? self.monitor.readLEDFrame()) == expected
                message = confirmed ? "Eigene Farbe an alle 44 LEDs übertragen und zurückgelesen." : "Eigene Farbe übertragen; LED-Rücklesen war nicht verfügbar."
            } catch { message = String(describing: error) }
            let captured = active
            DispatchQueue.main.async { self.statusIsError = !captured; self.statusLightActive = false; self.ownColorActive = captured; self.setBusy(false); self.status.stringValue = message; self.updateQuickMenu(message) }
        }
    }
    @objc private func releaseLighting() {
        guard !busy else { return }
        integrations.pauseForManualControl(); lightingRequest.invalidate()
        setBusy(true); statusIsError = false
        queue.async {
            let message: String
            var released = false
            self.loader.invalidate()
            do { try self.integrationLighting.restore(); try self.monitor.releaseLighting(); message = "LEDs wieder unter Monitorsteuerung."; released = true }
            catch { message = String(describing: error) }
            let returned = released
            DispatchQueue.main.async {
                self.statusIsError = !returned
                if returned { self.statusLightActive = false; self.ownColorActive = false }
                self.setBusy(false)
                if self.window.isVisible { self.loadPage(message: message) }
                else { self.refreshQuickValues(message: message) }
            }
        }
    }
    private func applyStatusLight(_ color: StatusColor?) {
        let request = lightingRequest.invalidate()
        guard color == nil || ledReady else { integrations.reportHardware("Monitor wird verbunden. Statuslicht wartet …"); return }
        queue.async {
            guard self.lightingRequest.isCurrent(request) else { return }
            do {
                let wasActive = self.integrationLighting.isActive
                try self.integrationLighting.apply(color)
                DispatchQueue.main.async {
                    guard self.lightingRequest.isCurrent(request) else { return }
                    self.statusLightActive = color != nil
                    self.integrations.reportHardware(color == nil ? (wasActive ? "Vorherige Beleuchtung wiederhergestellt." : "Keine Statusfarbe aktiv.") : "Statusfarbe an alle 44 LEDs übertragen und zurückgelesen.")
                    self.updateQuickMenu()
                }
            } catch {
                let message = "Statuslicht: \(error)"
                DispatchQueue.main.async {
                    guard self.lightingRequest.isCurrent(request) else { return }
                    self.statusLightActive = false; self.integrations.reportHardware(message); self.updateQuickMenu()
                }
            }
        }
    }
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { integrations.receive(url) }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard pendingTermination == nil else { return .terminateLater }
        let origin = TerminationPolicy.origin(quitEvent: NSAppleEventManager.shared().currentAppleEvent,
                                              powerOff: powerOffPending, updateRelaunch: updateRelaunchPending)
        integrations.stop(); lightingRequest.invalidate()
        connectionSync?.cancel(); pendingSync = false
        setBusy(true)
        terminationAttempt += 1
        let attempt = terminationAttempt
        pendingTermination = attempt
        queue.async {
            var failure: Error?
            do { try self.integrationLighting.restore(); try self.monitor.disconnect() } catch { failure = error }
            let result = failure
            // A thrown error means our own light was on the LEDs and could not be handed back.
            DispatchQueue.main.async { self.finishTermination(attempt, origin: origin, error: result, lightingOwned: true) }
        }
        // The USB queue may be busy (first capability read takes ~14 s) or hang on a dead device.
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.terminationTimeout) {
            self.finishTermination(attempt, origin: origin,
                                   error: EvniaError.invalid("Der Monitor ist beschäftigt oder antwortet nicht."),
                                   lightingOwned: self.ownColorActive || self.statusLightActive)
        }
        return .terminateLater
    }
    private func finishTermination(_ attempt: Int, origin: QuitOrigin, error: Error?, lightingOwned: Bool) {
        guard pendingTermination == attempt else { return }
        pendingTermination = nil
        guard let error, TerminationPolicy.decide(restored: false, lightingOwned: lightingOwned, origin: origin) == .ask else {
            NSApp.reply(toApplicationShouldTerminate: true); return
        }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Beleuchtung konnte nicht zurückgegeben werden"
        alert.informativeText = "\(error)\n\nBeim Beenden bleibt die zuletzt vom Mac gesendete Farbe am Monitor. Später lässt sie sich in Evnia Control mit „Zur Monitorsteuerung“ oder im Monitormenü unter Ambiglow zurücksetzen."
        alert.addButton(withTitle: "Trotzdem beenden")
        alert.addButton(withTitle: "Abbrechen")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            NSApp.reply(toApplicationShouldTerminate: true)
        } else {
            NSApp.reply(toApplicationShouldTerminate: false)
            // The quit attempt already dropped the USB handles; start over from a clean connection.
            integrations.start(); setBusy(false)
            markDisconnected("LED-Rückgabe fehlgeschlagen · Verbindung wird neu aufgebaut …")
            status.stringValue = "LED-Rückgabe fehlgeschlagen: \(error)"
            scheduleConnectionSync(after: 1)
        }
    }
    @objc private func systemWillPowerOff(_ notification: Notification) {
        powerOffPending = true
        // If the user cancels the log out or shutdown, a later ⌘Q is a normal manual quit again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 120) { self.powerOffPending = false }
    }

    // MARK: Automatic reconnection

    private func usbChanged(_ change: USBDeviceWatcher.Change) {
        guard pendingTermination == nil else { return }
        if change == .removed { markDisconnected("Monitor-USB getrennt · verbindet automatisch, sobald er wieder da ist") }
        else { connectRetries = 0 }
        // Hub, DDC bridge and LED controller enumerate one after another; let them settle.
        scheduleConnectionSync(after: change == .removed ? 1 : 2.5)
    }
    /// Forget the connection without talking to the device: its old handles cannot restore anything.
    private func markDisconnected(_ message: String) {
        lightingRequest.invalidate()
        caps = nil; ledReady = false; statusLightActive = false; ownColorActive = false; quickState = [:]
        queue.async {
            self.integrationLighting.discard()
            try? self.monitor.disconnect()
            self.loader.invalidate()
        }
        for row in rows.flatMap({ $0 }) { row.enabled = false }
        setBusy(busy)
        connection.stringValue = message
        updateQuickMenu(message)
    }
    private func scheduleConnectionSync(after delay: TimeInterval) {
        connectionSync?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.syncConnection() }
        connectionSync = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
    private func syncConnection() {
        guard pendingTermination == nil else { return }
        if caps != nil {
            // The LED controller can enumerate after the DDC bridge, e.g. while the monitor powers up.
            if !ledReady && USBDeviceWatcher.isPresent(Monitor.lightingDevice) { retryLighting() }
            return
        }
        guard USBDeviceWatcher.isPresent(Monitor.ddcDevice) else {
            let message = "Monitor-USB nicht gefunden · verbindet automatisch, sobald er erscheint"
            connection.stringValue = message; updateQuickMenu(message)
            return
        }
        if busy { pendingSync = true; return }
        connect()
    }
    private func retryLighting() {
        queue.async {
            guard (try? self.monitor.prepareLighting()) != nil else { return }
            DispatchQueue.main.async {
                guard self.caps != nil, !self.ledReady else { return }
                self.ledReady = true; self.setBusy(self.busy)
                self.integrations.refreshOutput(); self.updateQuickMenu()
            }
        }
    }
    /// A monitor that is still starting up may be present but not answer yet.
    private func scheduleConnectRetry() {
        guard pendingTermination == nil, connectRetries < 4 else { return }
        connectRetries += 1
        scheduleConnectionSync(after: Double(connectRetries) * 5)
    }
    @objc private func systemDidWake(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.verifyConnectionAfterWake() }
    }
    private func verifyConnectionAfterWake() {
        guard pendingTermination == nil else { return }
        guard caps != nil else { syncConnection(); return }
        queue.async {
            // readControl retries and reopens dropped handles, so a failure here means the device is not usable.
            let alive = (try? self.monitor.readControl(0x10)) != nil
            guard !alive else { return }
            DispatchQueue.main.async {
                guard self.pendingTermination == nil, self.caps != nil else { return }
                self.markDisconnected("Monitor nach dem Ruhezustand nicht erreichbar · verbindet erneut …")
                self.scheduleConnectionSync(after: 1)
            }
        }
    }
    @objc private func closeMainWindow() { window.performClose(nil) }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        NSApp.setActivationPolicy(.accessory)
        return false
    }
}
