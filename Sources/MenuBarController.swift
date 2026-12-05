import AppKit
import SwiftUI

/// A persistent status item hosts this popover; all hardware work remains on AppDelegate's USB queue.
/// The public surface is unchanged from the AppKit version, the content is SwiftUI (`MenuBarView`).
final class MenuBarController: NSObject, NSPopoverDelegate {
    static let swapConfirmedKey = "menubar.swapConfirmed"

    let popover = NSPopover()
    var onCheckUpdates: (() -> Void)?
    var onShowAppSettings: (() -> Void)?
    var onOpen: (() -> Void)?
    var onShowIntegrations: (() -> Void)?
    var onToggleIntegrations: (() -> Void)?
    var onRefresh: (() -> Void)?
    var onSet: ((String, Int) -> Void)?
    var onColor: ((NSColor?) -> Void)?
    var onRelease: (() -> Void)?
    var onShowWindow: (() -> Void)?

    private var input = MenuBarInput(state: [:], caps: nil, ledReady: false, ownColor: false, statusLight: false,
                                     lastSwatch: nil, busy: true, connection: "Monitor wird verbunden …",
                                     message: "Monitorwerte werden geladen …", messageIsError: false,
                                     statusLightEnabled: false, statusSummary: "Statuslicht ausgeschaltet")
    private lazy var model = MenuBarViewModel(display: MenuBarDisplay.make(input), actions: makeActions())
    private var colorCommit: DispatchWorkItem?

    override init() {
        super.init()
        let hosting = NSHostingController(rootView: MenuBarView(model: model))
        hosting.sizingOptions = .preferredContentSize
        popover.contentViewController = hosting
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
    }

    // MARK: Input from AppDelegate

    func update(state: [Int: VCPValue], caps: CapabilityMap?, ledReady: Bool, ownColor: Bool, statusLight: Bool = false,
                busy: Bool, message: String, connection: String = "", messageIsError: Bool = false) {
        input.state = state; input.caps = caps; input.ledReady = ledReady
        input.ownColor = ownColor; input.statusLight = statusLight; input.busy = busy
        input.message = message; input.messageIsError = messageIsError
        if !connection.isEmpty { input.connection = connection }
        render()
    }
    func setBusy(_ busy: Bool) { input.busy = busy; render() }
    func setMessage(_ text: String, isError: Bool = false) { input.message = text; input.messageIsError = isError; render() }
    func setIntegrationStatus(_ text: String, enabled: Bool) {
        input.statusSummary = text; input.statusLightEnabled = enabled; render()
    }
    func setUpdateAvailable(_ available: Bool) { model.canCheckUpdates = available }

    /// Sample state for `--ui-preview`, so the layout can be checked without a monitor.
    func showPreview() {
        let caps = try? CapabilityMap("(vcp(10 12 60(11 15 21 35) 62 8D A4 A5 EC DC(00 01 20 30) E2A019(00 01 02 03 04 05 06 07) F6 F7(42)))")
        func value(_ current: Int) -> VCPValue { VCPValue(current: current, maximum: 100) }
        input.state = [0x10: value(72), 0x62: value(35), 0x8d: value(2), 0xdc: value(0), 0xe2a019: value(1),
                       0xa5: value(256), 0xec: value(0x0102), 0x60: value(0x2115)]
        input.caps = caps; input.ledReady = true; input.ownColor = false; input.statusLight = false
        input.busy = false; input.connection = "USB verbunden"
        input.message = "Vorschau · keine Monitorverbindung"; input.messageIsError = false
        input.statusLightEnabled = true; input.statusSummary = "Verfügbar"
        render()
    }

    private func render() {
        model.display = MenuBarDisplay.make(input)
        model.revision &+= 1
    }

    // MARK: Popover

    func toggle(from button: NSStatusBarButton) {
        if popover.isShown { popover.performClose(nil); return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        onOpen?()
    }
    func popoverDidShow(_ notification: Notification) {
        // Give assistive technology a named, focusable surface for keyboard operation.
        popover.contentViewController?.view.window?.title = "Evnia Schnellsteuerung"
        popover.contentViewController?.view.window?.makeKey()
    }

    // MARK: Actions from the view

    private func makeActions() -> MenuBarActions {
        MenuBarActions(
            set: { [weak self] id, value in self?.onSet?(id, value) },
            pickSwatch: { [weak self] swatch in self?.pick(swatch) },
            swap: { [weak self] in DispatchQueue.main.async { self?.confirmSwap() } },
            toggleStatusLight: { [weak self] in self?.onToggleIntegrations?() },
            refresh: { [weak self] in self?.onRefresh?() },
            showWindow: { [weak self] in self?.closeThen(self?.onShowWindow) },
            showIntegrations: { [weak self] in self?.closeThen(self?.onShowIntegrations) },
            showAppSettings: { [weak self] in self?.closeThen(self?.onShowAppSettings) },
            checkUpdates: { [weak self] in self?.closeThen(self?.onCheckUpdates) },
            quit: { NSApp.terminate(nil) })
    }

    private func closeThen(_ action: (() -> Void)?) {
        popover.performClose(nil)
        action?()
    }

    private func pick(_ swatch: Swatch) {
        switch swatch {
        case .monitor:
            onRelease?()
        case .custom:
            let panel = NSColorPanel.shared
            panel.showsAlpha = false
            panel.isContinuous = true
            panel.setTarget(self)
            panel.setAction(#selector(colorPanelChanged(_:)))
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        default:
            guard let rgb = swatch.rgb else { return }
            colorCommit?.cancel()
            input.lastSwatch = swatch
            onColor?(NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1))
        }
    }

    /// The panel reports every drag step; send only after it rests, so USB is not flooded.
    @objc private func colorPanelChanged(_ panel: NSColorPanel) {
        colorCommit?.cancel()
        let color = panel.color
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.input.lastSwatch = .custom
            self.onColor?(color)
        }
        colorCommit = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private func confirmSwap() {
        if UserDefaults.standard.bool(forKey: Self.swapConfirmedKey) { onSet?("swap", 1); return }
        popover.performClose(nil)
        let alert = NSAlert()
        alert.messageText = "Bilder tauschen"
        alert.informativeText = connectionWarning
        alert.addButton(withTitle: "Tauschen")
        alert.addButton(withTitle: "Abbrechen")
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Nicht mehr fragen"
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if alert.suppressionButton?.state == .on { UserDefaults.standard.set(true, forKey: Self.swapConfirmedKey) }
        onSet?("swap", 1)
    }
}
