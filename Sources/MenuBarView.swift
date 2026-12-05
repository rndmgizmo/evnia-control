import SwiftUI

/// What the menu bar view can ask the app to do. All hardware work stays behind these closures.
struct MenuBarActions {
    var set: (String, Int) -> Void
    var pickSwatch: (Swatch) -> Void
    var swap: () -> Void
    var toggleStatusLight: () -> Void
    var refresh: () -> Void
    var showWindow: () -> Void
    var showIntegrations: () -> Void
    var showAppSettings: () -> Void
    var checkUpdates: () -> Void
    var quit: () -> Void
}

final class MenuBarViewModel: ObservableObject {
    @Published var display: MenuBarDisplay
    @Published var canCheckUpdates = false
    /// Bumped on every display update, so sliders can drop a draft the app did not apply.
    @Published var revision = 0
    var actions: MenuBarActions

    init(display: MenuBarDisplay, actions: MenuBarActions) {
        self.display = display
        self.actions = actions
    }
}

struct MenuBarView: View {
    @ObservedObject var model: MenuBarViewModel

    var body: some View {
        let display = model.display
        VStack(spacing: 8) {
            MenuBarHeader(display: display, canCheckUpdates: model.canCheckUpdates, actions: model.actions)
            LevelsTile(display: display, revision: model.revision, actions: model.actions)
            // The picture mode names are long ("HDR True Black 400"); the status light needs only a switch.
            HStack(alignment: .top, spacing: 8) {
                PictureModeTile(display: display, actions: model.actions)
                StatusLightTile(display: display, actions: model.actions)
                    .frame(width: 128)
            }
            .fixedSize(horizontal: false, vertical: true)
            AmbiglowTile(display: display, actions: model.actions)
            PictureInPictureTile(display: display, actions: model.actions)
            HStack(alignment: .center) {
                Text(display.message)
                    .font(.caption)
                    .foregroundColor(display.messageIsError ? .orange : .secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button("App öffnen") { model.actions.showWindow() }
                    .accessibilityLabel("Menübar: App öffnen")
            }
        }
        .padding(12)
        .frame(width: 320)
    }
}

// MARK: - Building blocks

private struct Tile<Content: View>: View {
    /// Half-width tiles side by side stretch to the taller one.
    var stretches = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) { content }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: stretches ? .infinity : nil, alignment: .topLeading)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

private struct TileTitle: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack {
            Text(title).font(.caption.weight(.semibold))
            Spacer(minLength: 6)
            if let detail { Text(detail).font(.caption).foregroundColor(.secondary).lineLimit(1) }
        }
    }
}

/// Picker over monitor choices that only reports real changes, never the placeholder.
private struct ChoicePicker: View {
    let label: String
    let options: [Choice]
    let selection: Int?
    let choose: (Int) -> Void

    var body: some View {
        Picker(label, selection: Binding(
            get: { selection ?? -1 },
            set: { value in if value >= 0 && value != selection { choose(value) } })) {
            ForEach(options, id: \.value) { Text($0.title).tag($0.value) }
            if !options.contains(where: { $0.value == selection }) { Text("–").tag(selection ?? -1) }
        }
        .labelsHidden()
        .accessibilityLabel("Menübar: " + label)
    }
}

// MARK: - Header

private struct MenuBarHeader: View {
    let display: MenuBarDisplay
    let canCheckUpdates: Bool
    let actions: MenuBarActions

    private var appVersion: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] as? String ?? "–") (\(info["CFBundleVersion"] as? String ?? "–"))"
    }

    private var dotColor: Color {
        switch display.connectionState {
        case .connected: return .green
        case .disconnected: return .gray
        case .error: return .orange
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                Circle().fill(dotColor).frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text("Evnia 49M2C8900").font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 6)
                if display.busy { ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 16, height: 16) }
                if display.connectionState == .connected {
                    Text("USB verbunden").font(.caption).foregroundColor(.secondary)
                }
                Menu {
                    Text("Evnia Control · Version " + appVersion)
                    Divider()
                    Button("Werte aktualisieren") { actions.refresh() }
                    Button("Integrationen …") { actions.showIntegrations() }
                    Button("App-Einstellungen …") { actions.showAppSettings() }
                    Button("Nach Updates suchen …") { actions.checkUpdates() }.disabled(!canCheckUpdates)
                    Divider()
                    Button("Evnia Control beenden") { actions.quit() }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 15))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Menübar: Weitere Aktionen")
            }
            if display.connectionState != .connected {
                Text(display.connection).font(.caption).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 2)
        .padding(.bottom, 2)
    }
}

// MARK: - Brightness and volume

private struct LevelsTile: View {
    let display: MenuBarDisplay
    let revision: Int
    let actions: MenuBarActions

    var body: some View {
        Tile {
            LevelSlider(title: "Helligkeit", symbol: "sun.max.fill", value: display.brightnessPercent,
                        enabled: display.brightnessEnabled, revision: revision) { actions.set("brightness", $0) }
            if display.brightnessLocked {
                Text("HDR – Helligkeit gesperrt").font(.caption2).foregroundColor(.secondary).padding(.leading, 26)
            }
            HStack(spacing: 8) {
                LevelSlider(title: "Lautstärke", symbol: "speaker.wave.2.fill", value: display.volumePercent,
                            enabled: display.volumeEnabled, revision: revision) { actions.set("volume", $0) }
                Button { actions.set("mute", display.muted ? 2 : 1) } label: {
                    Image(systemName: display.muted ? "speaker.slash.fill" : "speaker.fill")
                        .font(.system(size: 12))
                        .foregroundColor(display.muted ? .white : .primary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(display.muted ? Color.accentColor : Color.primary.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .disabled(!display.muteEnabled)
                .help(display.muted ? "Stummschaltung aufheben" : "Stumm")
                .accessibilityLabel("Menübar: Stumm")
                .accessibilityAddTraits(display.muted ? .isSelected : [])
            }
        }
    }
}

/// Sends only when released. While not dragging it follows the monitor's confirmed value.
private struct LevelSlider: View {
    let title: String
    let symbol: String
    let value: Int?
    let enabled: Bool
    let revision: Int
    let commit: (Int) -> Void
    @State private var draft: Double = 0
    @State private var editing = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundColor(.secondary).frame(width: 18)
                .accessibilityHidden(true)
            Slider(value: $draft, in: 0...100) { isEditing in
                editing = isEditing
                if !isEditing, let level = LevelCommit.value(draft: draft, editing: false, current: value) { commit(level) }
            }
            .controlSize(.small)
            .disabled(!enabled)
            .accessibilityLabel("Menübar: " + title)
            Text(value == nil ? "–" : "\(Int(draft.rounded())) %")
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
                .frame(width: 38, alignment: .trailing)
        }
        .onAppear { draft = Double(value ?? 0) }
        .onChange(of: revision) { _ in if !editing { draft = Double(value ?? 0) } }
        .onChange(of: draft) { new in
            if let level = LevelCommit.value(draft: new, editing: editing, current: value) { commit(level) }
        }
    }
}

// MARK: - Picture mode and status light

private struct PictureModeTile: View {
    let display: MenuBarDisplay
    let actions: MenuBarActions

    var body: some View {
        Tile(stretches: true) {
            TileTitle(title: "Bildmodus")
            ChoicePicker(label: "Bildmodus", options: display.imageOptions, selection: display.imageSelection) {
                actions.set("image", $0)
            }
            .disabled(!display.imageEnabled)
        }
    }
}

private struct StatusLightTile: View {
    let display: MenuBarDisplay
    let actions: MenuBarActions

    var body: some View {
        Tile(stretches: true) {
            HStack {
                Text("Statuslicht").font(.caption.weight(.semibold))
                Spacer(minLength: 4)
                Toggle("Statuslicht", isOn: Binding(get: { display.statusLightEnabled },
                                                    set: { _ in actions.toggleStatusLight() }))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                    .accessibilityLabel("Menübar: Statuslicht")
            }
            Text(display.statusSummary)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(display.statusSummary)
        }
    }
}

// MARK: - Ambiglow

private struct AmbiglowTile: View {
    let display: MenuBarDisplay
    let actions: MenuBarActions

    var body: some View {
        Tile {
            TileTitle(title: "Ambiglow", detail: display.ambiStateTitle)
            HStack(spacing: 10) {
                ForEach(Swatch.allCases, id: \.self) { swatch in
                    SwatchButton(swatch: swatch, selected: display.selectedSwatch == swatch) { actions.pickSwatch(swatch) }
                }
            }
            .disabled(!display.swatchesEnabled)
            HStack {
                Text("Effekte").font(.caption).foregroundColor(.secondary)
                Spacer()
                ChoicePicker(label: "Ambiglow-Effekte", options: display.effectOptions, selection: display.effectSelection) {
                    actions.set("ambiMode", $0)
                }
                .fixedSize()
                .disabled(!display.effectsEnabled)
            }
        }
    }
}

private struct SwatchButton: View {
    let swatch: Swatch
    let selected: Bool
    let action: () -> Void

    @ViewBuilder private var fill: some View {
        if let rgb = swatch.rgb {
            Circle().fill(Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue, opacity: 1))
        } else if swatch == .custom {
            Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
        } else {
            Circle().fill(Color.primary.opacity(0.12))
                .overlay(Image(systemName: "arrow.counterclockwise").font(.system(size: 11, weight: .semibold)))
        }
    }

    var body: some View {
        Button(action: action) {
            fill
                .frame(width: 26, height: 26)
                .padding(3)
                .overlay(Circle().strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .help(swatch.title)
        .accessibilityLabel("Menübar: " + swatch.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Picture in picture

private struct PictureInPictureTile: View {
    let display: MenuBarDisplay
    let actions: MenuBarActions

    private func title(_ mode: PiPMode) -> String {
        switch mode {
        case .off: return "Aus"
        case .pip: return "PiP"
        case .pbp: return "PbP"
        }
    }

    private var sourceTitle: String? {
        guard display.pipMode == .pip || display.pipMode == .pbp else { return nil }
        return display.pipSources.first { $0.value == display.pipSource }.map { "Quelle: " + $0.title }
    }

    var body: some View {
        Tile {
            TileTitle(title: "Bild im Bild", detail: sourceTitle)
            if display.pipModes.isEmpty {
                Text("Von dieser Firmware nicht angeboten.").font(.caption).foregroundColor(.secondary)
            } else {
                Picker("Bild im Bild", selection: Binding(
                    get: { display.pipMode?.rawValue ?? -1 },
                    set: { value in if value != display.pipMode?.rawValue { actions.set("pip", value) } })) {
                    ForEach(display.pipModes, id: \.self) { Text(title($0)).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .disabled(!display.pipEnabled)
                .accessibilityLabel("Menübar: Bild im Bild")

                if display.showsCornerAndSize {
                    CornerPicker(selection: display.pipCorner) { actions.set("pipPosition", $0.rawValue) }
                        .disabled(!display.pipEnabled)
                        .padding(.top, 2)
                    Picker("PiP-Größe", selection: Binding(
                        get: { display.pipSize ?? -1 },
                        set: { value in if value != display.pipSize { actions.set("pipSize", value) } })) {
                        ForEach(display.pipSizeOptions, id: \.value) { Text($0.title).tag($0.value) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .disabled(!display.pipEnabled)
                    .accessibilityLabel("Menübar: PiP-Größe")
                }
                if display.pipMode == .pip || display.pipMode == .pbp {
                    HStack {
                        Text("Zweite Quelle").font(.caption).foregroundColor(.secondary)
                        Spacer()
                        ChoicePicker(label: "Zweite Bildquelle", options: display.pipSources, selection: display.pipSource) {
                            actions.set("pipInput", $0)
                        }
                        .fixedSize()
                        .disabled(!display.pipEnabled)
                    }
                    Button { actions.swap() } label: {
                        Label("Bilder tauschen", systemImage: "arrow.left.arrow.right")
                    }
                    .disabled(!display.swapEnabled)
                    .accessibilityLabel("Menübar: Bilder tauschen")
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: display.pipMode)
    }
}

/// Stylised 32:9 monitor; click a corner to move the inset picture there.
private struct CornerPicker: View {
    let selection: PiPCorner?
    let choose: (PiPCorner) -> Void

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size, inset: CGFloat = 5
            let corner = CGSize(width: size.width * 0.26, height: size.height * 0.4)
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.25))
                RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.secondary.opacity(0.7), lineWidth: 2)
                ForEach(PiPCorner.allCases, id: \.self) { item in
                    let left = item == .topLeft || item == .bottomLeft
                    let top = item == .topLeft || item == .topRight
                    Button { if item != selection { choose(item) } } label: {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(item == selection ? Color.accentColor : Color.primary.opacity(0.14))
                    }
                    .buttonStyle(.plain)
                    .frame(width: corner.width, height: corner.height)
                    .position(x: left ? inset + corner.width / 2 : size.width - inset - corner.width / 2,
                              y: top ? inset + corner.height / 2 : size.height - inset - corner.height / 2)
                    .help(item.title)
                    .accessibilityLabel("Menübar: PiP-Position " + item.title)
                    .accessibilityAddTraits(item == selection ? .isSelected : [])
                }
            }
        }
        .aspectRatio(32.0 / 9.0, contentMode: .fit)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Menübar: PiP-Position")
    }
}
