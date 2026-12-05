import AppKit

/// A persistent status item hosts this popover; all hardware work remains on AppDelegate's USB queue.
final class MenuBarController: NSObject, NSPopoverDelegate {
    let popover = NSPopover()
    private let brightness = NSSlider(value: 0, minValue: 0, maxValue: 100, target: nil, action: nil)
    private let volume = NSSlider(value: 0, minValue: 0, maxValue: 100, target: nil, action: nil)
    private let brightnessLabel = NSTextField(labelWithString: "Helligkeit · wird geladen …")
    private let volumeLabel = NSTextField(labelWithString: "Lautstärke · wird geladen …")
    private let mute = NSButton(checkboxWithTitle: "Stumm", target: nil, action: nil)
    private let image = NSPopUpButton()
    private let lighting = NSPopUpButton()
    private let message = NSTextField(wrappingLabelWithString: "Monitorwerte werden geladen …")
    private let integrationStatus = NSTextField(wrappingLabelWithString:"Statuslicht ausgeschaltet")
    private let integrationToggle = NSButton(title:"Statuslicht aktivieren",target:nil,action:nil)
    private let refresh = NSButton(title: "Aktualisieren", target: nil, action: nil)
    private let updateCheck = NSButton(title:"Nach Updates suchen …",target:nil,action:nil)
    var onCheckUpdates: (() -> Void)?
    var onShowAppSettings: (() -> Void)?
    private var colorButtons: [NSButton] = []
    private var releaseButton: NSButton!
    private var imageValues: [Int] = []
    private var lightingValues: [Int] = []
    private var canBrightness = false, canVolume = false, canMute = false, canImage = false, canLighting = false, canColor = false
    private var busy = true
    var onOpen: (() -> Void)?
    var onShowIntegrations: (() -> Void)?
    var onToggleIntegrations: (() -> Void)?
    var onRefresh: (() -> Void)?
    var onSet: ((String, Int) -> Void)?
    var onColor: ((NSColor?) -> Void)?
    var onRelease: (() -> Void)?
    var onShowWindow: (() -> Void)?

    override init() {
        super.init()
        let controller = NSViewController()
        controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 730))
        let root = NSStackView(); root.orientation = .vertical; root.alignment = .leading; root.spacing = 11
        root.translatesAutoresizingMaskIntoConstraints = false; controller.view.addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor, constant: 18),
            root.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor, constant: -18),
            root.topAnchor.constraint(equalTo: controller.view.topAnchor, constant: 18)
        ])
        let title = NSTextField(labelWithString: "Evnia · Schnellsteuerung")
        title.font = .systemFont(ofSize: 18, weight: .semibold); root.addArrangedSubview(title)
        let model = NSTextField(labelWithString: "Philips 49M2C8900 · Version \(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "–")")
        model.font = .systemFont(ofSize: 11); model.textColor = .secondaryLabelColor; root.addArrangedSubview(model)
        addSeparator(to: root)
        for (slider, label, name, action) in [
            (brightness, brightnessLabel, "Menübar: Helligkeit", #selector(brightnessChanged)),
            (volume, volumeLabel, "Menübar: Lautstärke", #selector(volumeChanged))
        ] {
            label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            root.addArrangedSubview(label)
            slider.target = self; slider.action = action; slider.isContinuous = false
            slider.setAccessibilityLabel(name)
            root.addArrangedSubview(slider); slider.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        }
        mute.target = self; mute.action = #selector(muteChanged); mute.setAccessibilityLabel("Menübar: Stumm")
        root.addArrangedSubview(mute)
        addSeparator(to: root)
        for (title, popup, action) in [("Bildmodus", image, #selector(imageChanged)), ("Ambiglow", lighting, #selector(lightingChanged))] {
            let label = NSTextField(labelWithString: title); label.font = .systemFont(ofSize: 12, weight: .medium)
            root.addArrangedSubview(label)
            popup.target = self; popup.action = action; popup.setAccessibilityLabel("Menübar: " + title)
            root.addArrangedSubview(popup); popup.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        }
        let warm = NSButton(title: "Warmweiß", target: self, action: #selector(warmColor))
        let blue = NSButton(title: "Blau", target: self, action: #selector(blueColor))
        let own = NSButton(title: "Eigene Farbe", target: self, action: #selector(ownColor))
        colorButtons = [warm,blue,own]; colorButtons.forEach { $0.bezelStyle = .rounded }
        let colors = NSStackView(views: colorButtons); colors.spacing = 6; root.addArrangedSubview(colors)
        releaseButton = NSButton(title: "Zur Monitorsteuerung", target: self, action: #selector(releaseLighting))
        releaseButton.bezelStyle = .rounded; root.addArrangedSubview(releaseButton)
        addSeparator(to: root)
        message.font = .systemFont(ofSize: 11); message.textColor = .secondaryLabelColor
        root.addArrangedSubview(message); message.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        message.heightAnchor.constraint(greaterThanOrEqualToConstant: 32).isActive = true
        refresh.target = self; refresh.action = #selector(refreshValues); refresh.bezelStyle = .rounded
        let all = NSButton(title: "App öffnen", target: self, action: #selector(showWindow)); all.bezelStyle = .rounded
        let quit = NSButton(title: "Beenden", target: NSApp, action: #selector(NSApplication.terminate(_:))); quit.bezelStyle = .rounded
        let footer = NSStackView(views: [refresh,all,quit]); footer.spacing = 8; root.addArrangedSubview(footer)
        integrationStatus.font = .systemFont(ofSize:11); integrationStatus.textColor = .secondaryLabelColor
        root.addArrangedSubview(integrationStatus); integrationStatus.widthAnchor.constraint(equalTo:root.widthAnchor).isActive = true
        integrationToggle.target = self; integrationToggle.action = #selector(toggleIntegrations); integrationToggle.bezelStyle = .rounded
        let configure = NSButton(title:"Integrationen …",target:self,action:#selector(showIntegrations)); configure.bezelStyle = .rounded
        let integrations = NSStackView(views:[integrationToggle,configure]); integrations.spacing = 8; root.addArrangedSubview(integrations)
        updateCheck.target = self; updateCheck.action = #selector(checkUpdates); updateCheck.bezelStyle = .rounded; root.addArrangedSubview(updateCheck)
        let settings = NSButton(title:"App-Einstellungen …",target:self,action:#selector(showAppSettings)); settings.bezelStyle = .rounded; root.addArrangedSubview(settings)
        popover.contentViewController = controller; popover.contentSize = NSSize(width: 360, height: 730)
        popover.behavior = .transient; popover.animates = false; popover.delegate = self
        setBusy(true)
    }
    func setUpdateAvailable(_ available: Bool) { updateCheck.isEnabled = available }
    @objc private func checkUpdates() { popover.performClose(nil); onCheckUpdates?() }
    @objc private func showAppSettings() { popover.performClose(nil); onShowAppSettings?() }
    func popoverDidShow(_ notification: Notification) {
        // Give assistive technology a named, focusable surface for keyboard operation.
        popover.contentViewController?.view.window?.title = "Evnia Schnellsteuerung"
        popover.contentViewController?.view.window?.makeKey()
    }
    private func addSeparator(to stack: NSStackView) {
        let line = NSBox(); line.boxType = .separator; stack.addArrangedSubview(line)
        line.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }
    func toggle(from button: NSStatusBarButton) {
        if popover.isShown { popover.performClose(nil); return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        onOpen?()
    }
    func setBusy(_ busy: Bool) {
        self.busy = busy
        brightness.isEnabled = canBrightness && !busy; volume.isEnabled = canVolume && !busy
        mute.isEnabled = canMute && !busy; image.isEnabled = canImage && !busy
        lighting.isEnabled = canLighting && !busy
        colorButtons.forEach { $0.isEnabled = canColor && !busy }
        releaseButton?.isEnabled = canColor && !busy; refresh.isEnabled = !busy
    }
    func setIntegrationStatus(_ text: String, enabled: Bool) {
        integrationStatus.stringValue = text
        integrationToggle.title = enabled ? "Statuslicht pausieren" : "Statuslicht aktivieren"
    }
    func setMessage(_ text: String) { message.stringValue = text }
    func update(state: [Int: VCPValue], caps: CapabilityMap?, ledReady: Bool, ownColor: Bool, statusLight: Bool = false, busy: Bool, message: String) {
        let mode = state[0xdc]?.current
        let hdr = mode.map { (33...51).contains($0) } ?? false
        canBrightness = state[0x10] != nil && mode != nil && !hdr && caps?.entries[0x10] != nil
        canVolume = state[0x62] != nil && caps?.entries[0x62] != nil
        canMute = state[0x8d] != nil && caps?.entries[0x8d] != nil
        canImage = mode != nil && caps?.entries[0xdc] != nil
        canLighting = state[0xe2a019] != nil && caps?.entries[0xe2a019] != nil
        canColor = ledReady
        for (code, slider, label, title) in [(0x10,brightness,brightnessLabel,"Helligkeit"),(0x62,volume,volumeLabel,"Lautstärke")] {
            if let value = state[code], value.maximum > 0 {
                slider.doubleValue = min(100, max(0, Double(value.current) / Double(value.maximum) * 100))
                label.stringValue = "\(title) · \(Int(slider.doubleValue.rounded())) %" + (code == 0x10 && hdr ? " · HDR gesperrt" : "")
            } else { label.stringValue = "\(title) · nicht verfügbar" }
        }
        mute.state = state[0x8d]?.current == 1 ? .on : .off
        let all = controlPages.flatMap(\.controls)
        image.removeAllItems(); imageValues = []
        lighting.removeAllItems(); lightingValues = []
        if let caps, let spec = all.first(where: { $0.id == "image" }) {
            let options = caps.allowedChoices(spec).filter { mode.map { (32...51).contains($0) } == true ? (32...51).contains($0.value) : $0.value < 32 }
            image.addItems(withTitles: options.map(\.title)); imageValues = options.map(\.value)
            if let mode, let index = imageValues.firstIndex(of: mode) { image.selectItem(at: index) }
            else { image.addItem(withTitle: "Bildmodus nicht verfügbar"); image.selectItem(at: imageValues.count); imageValues.append(-1); canImage = false }
        }
        if let caps, let spec = all.first(where: { $0.id == "ambiMode" }) {
            let options = caps.allowedChoices(spec)
            lighting.addItems(withTitles: options.map(\.title)); lightingValues = options.map(\.value)
            if ownColor || statusLight { lighting.addItem(withTitle: statusLight ? "App-Status vom Mac" : "Eigene Farbe vom Mac"); lighting.selectItem(at: lightingValues.count); lightingValues.append(-1) }
            else if let current = state[0xe2a019]?.current, let index = lightingValues.firstIndex(of: current) { lighting.selectItem(at: index) }
        }
        self.message.stringValue = message
        setBusy(busy)
    }
    @objc private func brightnessChanged() { onSet?("brightness", Int(brightness.doubleValue.rounded())) }
    @objc private func volumeChanged() { onSet?("volume", Int(volume.doubleValue.rounded())) }
    @objc private func muteChanged() { onSet?("mute", mute.state == .on ? 1 : 2) }
    @objc private func imageChanged() {
        guard imageValues.indices.contains(image.indexOfSelectedItem), imageValues[image.indexOfSelectedItem] >= 0 else { return }
        onSet?("image", imageValues[image.indexOfSelectedItem])
    }
    @objc private func lightingChanged() {
        guard lightingValues.indices.contains(lighting.indexOfSelectedItem), lightingValues[lighting.indexOfSelectedItem] >= 0 else { return }
        onSet?("ambiMode", lightingValues[lighting.indexOfSelectedItem])
    }
    @objc private func warmColor() { onColor?(NSColor(srgbRed: 1, green: 0.65, blue: 0.3, alpha: 1)) }
    @objc private func blueColor() { onColor?(NSColor(srgbRed: 0.15, green: 0.4, blue: 1, alpha: 1)) }
    @objc private func ownColor() { onColor?(nil) }
    @objc private func releaseLighting() { onRelease?() }
    @objc private func refreshValues() { onRefresh?() }
    @objc private func toggleIntegrations() { onToggleIntegrations?() }
    @objc private func showIntegrations() { popover.performClose(nil); onShowIntegrations?() }
    @objc private func showWindow() { popover.performClose(nil); onShowWindow?() }
}
