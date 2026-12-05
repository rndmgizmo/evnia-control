import AppKit
import UniformTypeIdentifiers

final class IntegrationView: NSObject {
    let view = NSScrollView()
    private let manager: IntegrationManager
    private let root = NSStackView()
    private let master = NSButton(checkboxWithTitle:"App-Status mit Ambiglow anzeigen",target:nil,action:nil)
    private let presence = NSButton(checkboxWithTitle:"Allgemeinen Teams-Status anzeigen",target:nil,action:nil)
    private let summary = NSTextField(wrappingLabelWithString:"")
    private let permission = NSTextField(wrappingLabelWithString:"")
    private let hardware = NSTextField(wrappingLabelWithString:"")
    private let sources = NSStackView()
    private let call = NSColorWell(), muted = NSColorWell()
    private let level = NSSlider(value:35,minValue:1,maxValue:100,target:nil,action:nil)
    private let eventSource = NSPopUpButton()
    private var eventIDs: [String] = []
    private var boxes: [String:NSButton] = [:], labels: [String:NSTextField] = [:]
    private var signature = ""
    init(manager: IntegrationManager) {
        self.manager = manager
        super.init()
        view.hasVerticalScroller = true; view.drawsBackground = false
        let document = FlippedDocumentView(); document.translatesAutoresizingMaskIntoConstraints = false
        view.documentView = document
        root.orientation = .vertical; root.alignment = .leading; root.spacing = 14
        sources.orientation = .vertical; sources.alignment = .leading; sources.spacing = 10
        root.translatesAutoresizingMaskIntoConstraints = false; document.addSubview(root)
        NSLayoutConstraint.activate([
            document.widthAnchor.constraint(equalTo:view.contentView.widthAnchor),
            root.leadingAnchor.constraint(equalTo:document.leadingAnchor,constant:20),
            root.trailingAnchor.constraint(equalTo:document.trailingAnchor,constant:-20),
            root.topAnchor.constraint(equalTo:document.topAnchor,constant:20),
            root.bottomAnchor.constraint(equalTo:document.bottomAnchor,constant:-24)
        ])
        title("Integrationen")
        note("Teams, Discord und eigene Apps können die Rückbeleuchtung als Statusanzeige nutzen. Anruf- und Mikrofonstatus haben Vorrang vor der allgemeinen Verfügbarkeit. Ohne aktiven Status wird die vorherige Beleuchtung wiederhergestellt. Manuelle Ambiglow-Änderungen schalten das Statuslicht aus.")
        master.target = self; master.action = #selector(toggle)
        master.setAccessibilityLabel("App-Status mit Ambiglow anzeigen"); root.addArrangedSubview(master)
        summary.font = .systemFont(ofSize:13,weight:.semibold); addLabel(summary)
        permission.font = .systemFont(ofSize:11); permission.textColor = .secondaryLabelColor; addLabel(permission)
        let allow = button("Bedienungshilfen freigeben …",#selector(requestPermission))
        root.addArrangedSubview(allow)
        note("Die lokale Erkennung (Beta) benötigt die macOS-Freigabe für Bedienungshilfen. Evnia liest die Beschriftung der Anruf-, Mikrofon- und eigenen Profilanzeigen aktivierter Apps. Es nimmt kein Audio auf und sendet keine Inhalte an einen Server. Nicht zugängliche Steuerungen können nicht zuverlässig erkannt werden.")
        title("Apps",small:true); root.addArrangedSubview(sources)
        note("Teams unterstützt die aktuelle Desktop-App, Teams Classic und die eingerichtete Brave-PWA. Die Desktop-Erkennung ist vorbereitet; ein Live-Test mit der installierten Teams-App steht noch aus. Für weitere PWAs muss deren eigene App-Kennung im Modul stehen.")
        presence.target = self; presence.action = #selector(togglePresence); root.addArrangedSubview(presence)
        note("Verfügbar = Grün · Beschäftigt / Nicht stören = Rot · Abwesend / Bin gleich zurück = Gelb. Offline und unbekannte Zustände geben die Beleuchtung frei. Die allgemeine Verfügbarkeit gilt außerhalb von Anrufen und verwendet dieselbe Lichtstärke.")
        let presenceTests = NSStackView(views:[button("Grün testen",#selector(testAvailable)),button("Rot testen",#selector(testBusy)),button("Gelb testen",#selector(testAway))]); presenceTests.spacing = 10
        root.addArrangedSubview(presenceTests)
        title("Anruffarben und gemeinsame Lichtstärke",small:true)
        call.color = nsColor(manager.callColor); muted.color = nsColor(manager.mutedColor)
        for (well,label) in [(call,"Statusfarbe: Mikrofon an"),(muted,"Statusfarbe: Mikrofon stumm")] {
            well.target = self; well.action = #selector(colorsChanged); well.setAccessibilityLabel(label)
            well.widthAnchor.constraint(equalToConstant:54).isActive = true
            if #available(macOS 14.0, *) { well.supportsAlpha = false }
        }
        level.doubleValue = Double(manager.level); level.target = self; level.action = #selector(colorsChanged); level.isContinuous = false
        level.widthAnchor.constraint(equalToConstant:160).isActive = true; level.setAccessibilityLabel("Lichtstärke der Statusanzeige")
        let colors = NSStackView(views:[NSTextField(labelWithString:"Mikrofon an"),call,NSTextField(labelWithString:"Stumm"),muted,NSTextField(labelWithString:"Lichtstärke"),level]); colors.spacing = 10
        root.addArrangedSubview(colors)
        note("Anruffarben sind frei wählbar. Wenn ein Mikrofon in einer App an und in einer anderen stumm ist, hat das offene Mikrofon Vorrang. Nach Gesprächsende wird der allgemeine Teams-Status angezeigt, solange dieser aktiviert und erkennbar ist.")
        let tests = NSStackView(views:[button("Anruflicht testen",#selector(testCall)),button("Stummlicht testen",#selector(testMute)),button("Test beenden",#selector(endTest))]); tests.spacing = 10
        root.addArrangedSubview(tests)
        note("Ein Lichttest dauert fünf Sekunden und funktioniert auch ohne App-Freigabe. Er prüft die Beleuchtung, nicht die Anruferkennung.")
        hardware.font = .systemFont(ofSize:11); hardware.textColor = .secondaryLabelColor; addLabel(hardware)
        title("Eigene Anbindungen",small:true)
        note("JSON-Module ergänzen weitere Apps mit lokalen Erkennungsregeln oder nehmen Statusereignisse eigener Adapter entgegen. Module enthalten keine ausführbaren Skripte und werden nach dem Import zunächst deaktiviert.")
        let moduleButtons = NSStackView(views:[button("Modul importieren …",#selector(importModule)),button("Modul-Anleitung öffnen",#selector(openGuide))]); moduleButtons.spacing = 10
        root.addArrangedSubview(moduleButtons)
        let links = NSStackView(views:[eventSource,button("Ereignis-Link kopieren",#selector(copyLink))]); links.spacing = 10
        eventSource.widthAnchor.constraint(equalToConstant:260).isActive = true; root.addArrangedSubview(links)
        note("Ereignisse benötigen den privaten Schlüssel aus diesem Link und eine aktivierte Ereignisquelle. Ein Adapter sendet den Status regelmäßig erneut; ohne weitere Ereignisse endet die Farbübernahme nach spätestens 60 Sekunden. Die Modul-Anleitung enthält das Format und vollständige Beispiele.")
        refresh()
    }
    private func nsColor(_ value: StatusColor) -> NSColor { NSColor(srgbRed:Double(value.red)/255,green:Double(value.green)/255,blue:Double(value.blue)/255,alpha:1) }
    private func rgb(_ value: NSColor) -> StatusColor {
        let c = value.usingColorSpace(.sRGB) ?? .red
        return StatusColor(red:UInt8((c.redComponent*255).rounded()),green:UInt8((c.greenComponent*255).rounded()),blue:UInt8((c.blueComponent*255).rounded()))
    }
    private func button(_ title: String, _ action: Selector) -> NSButton { let b = NSButton(title:title,target:self,action:action); b.bezelStyle = .rounded; return b }
    private func title(_ text: String, small: Bool = false) { let label = NSTextField(labelWithString:text); label.font = .systemFont(ofSize:small ? 15 : 20,weight:.semibold); root.addArrangedSubview(label) }
    private func addLabel(_ label: NSTextField) { root.addArrangedSubview(label); label.widthAnchor.constraint(equalTo:root.widthAnchor).isActive = true }
    private func note(_ text: String) { let label = NSTextField(wrappingLabelWithString:text); label.font = .systemFont(ofSize:11); label.textColor = .secondaryLabelColor; addLabel(label) }
    func refresh() {
        master.state = manager.enabled ? .on : .off
        presence.state = manager.presenceEnabled ? .on : .off
        summary.stringValue = manager.summary
        permission.stringValue = AccessibilityCallProvider.permitted ? "Bedienungshilfen: freigegeben" : "Bedienungshilfen: noch nicht freigegeben. Die Freigabe kannst nur du in den macOS-Einstellungen erteilen."
        hardware.stringValue = manager.hardwareMessage
        let next = manager.definitions.map { $0.id + $0.name }.joined(separator:"|")
        if next != signature {
            signature = next; boxes = [:]; labels = [:]
            for v in sources.arrangedSubviews { sources.removeArrangedSubview(v); v.removeFromSuperview() }
            for definition in manager.definitions {
                let box = NSButton(checkboxWithTitle:definition.name,target:self,action:#selector(sourceChanged(_:)))
                box.identifier = NSUserInterfaceItemIdentifier(definition.id); box.widthAnchor.constraint(equalToConstant:245).isActive = true
                let label = NSTextField(wrappingLabelWithString:""); label.font = .systemFont(ofSize:11); label.widthAnchor.constraint(equalToConstant:420).isActive = true
                let row = NSStackView(views:[box,label]); row.spacing = 10; sources.addArrangedSubview(row)
                boxes[definition.id] = box; labels[definition.id] = label
            }
            eventIDs = manager.definitions.filter { $0.kind == .event }.map(\.id)
            eventSource.removeAllItems(); eventSource.addItems(withTitles:eventIDs.compactMap { id in manager.definitions.first { $0.id == id }?.name })
        }
        for definition in manager.definitions {
            let enabled = manager.enabledSources.contains(definition.id)
            boxes[definition.id]?.state = enabled ? .on : .off
            labels[definition.id]?.stringValue = !enabled ? "Quelle deaktiviert" : !manager.enabled ? "Statuslicht ausgeschaltet" : manager.statuses[definition.id]?.title ?? (definition.kind == .event ? "Wartet auf Ereignisse" : "Wird geprüft …")
            if enabled, manager.enabled, let client = manager.runningClients[definition.id], !client.isEmpty {
                labels[definition.id]?.stringValue += " · " + client
            }
        }
    }
    @objc private func toggle() { manager.setEnabled(master.state == .on) }
    @objc private func togglePresence() { manager.setPresenceEnabled(presence.state == .on) }
    @objc private func sourceChanged(_ sender: NSButton) { if let id = sender.identifier?.rawValue { manager.setSource(id,enabled:sender.state == .on) } }
    @objc private func requestPermission() { AccessibilityCallProvider.requestPermission(); refresh() }
    @objc private func colorsChanged() { manager.configure(call:rgb(call.color),muted:rgb(muted.color),level:Int(level.doubleValue.rounded())) }
    @objc private func testCall() { manager.test(.inCall) }
    @objc private func testMute() { manager.test(.muted) }
    @objc private func testAvailable() { manager.test(.available) }
    @objc private func testBusy() { manager.test(.busy) }
    @objc private func testAway() { manager.test(.away) }
    @objc private func endTest() { manager.endTest() }
    @objc private func openGuide() {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("Integrations/README.md") { NSWorkspace.shared.open(url) }
    }
    @objc private func importModule() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.json]; panel.allowsMultipleSelection = false; panel.canChooseDirectories = false
        guard let window = view.window else { return }
        panel.directoryURL = Bundle.main.resourceURL?.appendingPathComponent("Integrations")
        panel.beginSheetModal(for:window) { [weak self] result in
            guard let self, result == .OK, let url = panel.url else { return }
            do {
                let size = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
                guard size <= 32768 else { throw EvniaError.invalid("Integrationsmodule dürfen höchstens 32 KB groß sein.") }
                try self.manager.importModule(Data(contentsOf:url)); self.refresh()
            } catch {
                let alert = NSAlert(); alert.messageText = "Modul konnte nicht importiert werden"; alert.informativeText = String(describing:error)
                alert.beginSheetModal(for:window)
            }
        }
    }
    @objc private func copyLink() {
        guard eventIDs.indices.contains(eventSource.indexOfSelectedItem), let url = manager.exampleURL(source:eventIDs[eventSource.indexOfSelectedItem]) else { return }
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(url.absoluteString,forType:.string)
    }
}
