# Menüleiste im Kontrollzentrum-Stil – Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Die Menüleisten-Schnellsteuerung wird im Stil des macOS-Kontrollzentrums neu gebaut und um PiP/PbP (Modus, Quelle, Größe, Position, Tauschen) erweitert.

**Architecture:** Ein reines, testbares Modell (`MenuBarModel.swift`) leitet aus dem Monitorzustand alles ab, was angezeigt wird. Eine SwiftUI-Ansicht (`MenuBarView.swift`) zeigt es im bestehenden `NSPopover` per `NSHostingController`. `MenuBarController` behält seine Callback-Schnittstelle gegenüber `AppDelegate`; nur `update(...)` und `setMessage(...)` bekommen zusätzliche Parameter mit Standardwerten.

**Tech Stack:** Swift 5 (Sprachmodus), AppKit + SwiftUI, Ziel macOS 13, Build per `swiftc` in `build.sh`, Tests als eigene ausführbare Programme in `Tests/`.

**Spec:** `docs/superpowers/specs/2026-12-05-menubar-redesign-design.md`

## Global Constraints

- Mindestziel macOS 13: kein `@Observable`, sondern `ObservableObject` mit `@Published`.
- Hauptfenster, USB-Protokoll, Integrationen und Update-Mechanik bleiben unverändert.
- Werte senden weiter über `onSet` → `AppDelegate.applyQuickSetting` → `applySetting` → `Monitor.changeSetting` (bestätigt per Rücklesen).
- Regler senden erst beim Loslassen.
- Alle Bedienelemente wenden ohne Rückfrage an; einzige Ausnahme „Bilder tauschen“: einmalige Bestätigung mit „Nicht mehr fragen“, gespeichert unter `UserDefaults`-Schlüssel `menubar.swapConfirmed`.
- Ecken: 1 = oben rechts, 2 = unten rechts, 3 = oben links, 4 = unten links.
- Größen: 0 Standard, 1 Klein, 2 Mittel, 3 Groß (vier Segmente).
- Schnellfarben Warmweiß `(1, 0.65, 0.3)` und Blau `(0.15, 0.4, 1)` wie heute; Rot `(1, 0.23, 0.19)`, Grün `(0.19, 0.82, 0.35)`.
- Farbrad sendet entprellt 0,4 s nach der letzten Änderung.
- Statuspunkt: grün = verbunden, grau = getrennt/verbindet, orange = Fehler.
- Texte auf Deutsch; VoiceOver-Beschriftungen mit Präfix „Menübar: “ wie heute.
- Popover-Breite 320 pt, Höhe aus dem Inhalt.

## Review Focus

- Monitor wird bei offenem Popover getrennt → Kopfzeile grau mit Verbindungstext, alle Bedienelemente deaktiviert, kein Absturz. (Test in Task 1: `caps == nil`.)
- Firmware bietet kein PiP an (`A5`/`F7` fehlen in der Funktionsliste) → PiP-Kachel deaktiviert, keine Modi angeboten. (Test in Task 1.)
- Unbekannte gepackte Werte (z. B. Position 0, Größe 7) → keine Ecke/kein Segment markiert, kein Absturz. (Test in Task 1.)
- Regler wird losgelassen, während die App `busy` ist → `applyQuickSetting` verwirft den Wert; der Regler muss danach wieder den Monitorwert zeigen statt des verworfenen Entwurfs. (Umsetzung und Sichtprüfung in Task 2.)
- Farbrad wird schnell gezogen → höchstens eine Übertragung je 0,4 s Ruhe, keine USB-Flut. (Umsetzung in Task 2, Live-Prüfung in Task 4.)

---

### Task 1: Testbares Menüleisten-Modell

**Files:**
- Create: `Sources/MenuBarModel.swift`
- Create: `Tests/MenuBar/main.swift`
- Create: `Tests/MenuBar/run.sh`

**Interfaces:**
- Consumes: `VCPValue`, `CapabilityMap`, `Choice`, `ControlSpec.extract`, `controlPages` (Specs mit den IDs `brightness`, `volume`, `image`, `ambiMode`, `pip`, `pipInput`, `pipSize`, `pipPosition`, `swap`).
- Produces (nur Foundation, kein AppKit/SwiftUI):
  - `enum Swatch: String, CaseIterable { case warmWhite, blue, red, green, custom, monitor }` mit `var rgb: (red: Double, green: Double, blue: Double)?` (nil für `custom` und `monitor`) und `var title: String` (Warmweiß, Blau, Rot, Grün, Eigene Farbe, Zur Monitorsteuerung).
  - `enum PiPMode: Int { case off = 0, pip = 256, pbp = 512 }`
  - `enum PiPCorner: Int, CaseIterable { case topRight = 1, bottomRight = 2, topLeft = 3, bottomLeft = 4 }` mit `var title: String` (Oben rechts, …).
  - `enum ConnectionState { case connected, disconnected, error }`
  - `struct MenuBarInput { var state: [Int: VCPValue]; var caps: CapabilityMap?; var ledReady: Bool; var ownColor: Bool; var statusLight: Bool; var lastSwatch: Swatch?; var busy: Bool; var connection: String; var message: String; var messageIsError: Bool; var statusLightEnabled: Bool; var statusSummary: String }`
  - `struct MenuBarDisplay` mit den Feldern
    `connectionState: ConnectionState, connection: String,`
    `brightnessPercent: Int?, brightnessLocked: Bool, brightnessEnabled: Bool,`
    `volumePercent: Int?, volumeEnabled: Bool, muted: Bool, muteEnabled: Bool,`
    `imageOptions: [Choice], imageSelection: Int?, imageEnabled: Bool,`
    `statusLightEnabled: Bool, statusSummary: String,`
    `ambiStateTitle: String, effectOptions: [Choice], effectSelection: Int?, effectsEnabled: Bool, selectedSwatch: Swatch?, swatchesEnabled: Bool,`
    `pipModes: [PiPMode], pipMode: PiPMode?, pipEnabled: Bool, showsCornerAndSize: Bool, pipCorner: PiPCorner?, pipSize: Int?, pipSizeOptions: [Choice], pipSources: [Choice], pipSource: Int?, swapEnabled: Bool,`
    `message: String, messageIsError: Bool`
    und `static func make(_ input: MenuBarInput) -> MenuBarDisplay`.

Regeln für `make` (aus der heutigen `MenuBarController.update` übernommen, ergänzt um PiP):
- `connected = caps != nil`; jedes `…Enabled` setzt `connected && !busy` voraus.
- `connectionState`: verbunden → `.connected`; sonst `messageIsError ? .error : .disconnected`.
- HDR-Sperre der Helligkeit: Bildmodus `0xdc` in `33...51`. Bildmodus-Optionen: aktueller Modus in `32...51` → nur `32...51`, sonst nur `< 32`, jeweils aus `caps.allowedChoices`.
- Prozent = `Int((current / maximum * 100).rounded())`, nil ohne Wert oder bei `maximum == 0`.
- `muted = state[0x8d]?.current == 1`.
- `ambiStateTitle`: Statuslicht → „App-Status vom Mac“, eigene Farbe → „Eigene Farbe vom Mac“, sonst Titel des aktuellen `ambiMode` oder „–“. `effectSelection` nil bei Statuslicht oder eigener Farbe.
- `selectedSwatch`: Statuslicht → nil; eigene Farbe → `lastSwatch`, außer nil oder `.monitor` → `.custom`; sonst `.monitor`. `swatchesEnabled` braucht zusätzlich `ledReady`.
- PiP: Modus aus `0xa5`, Quelle über Spec `pipInput` aus `0x60`, Größe über `pipSize` und Ecke über `pipPosition` aus `0xec`. `pipModes` aus `caps.allowedChoices(pip)`, `pipEnabled` braucht `state[0xa5] != nil && caps.supports(pip)`. `showsCornerAndSize = pipMode == .pip`. `swapEnabled` braucht `pipMode` in `[.pip, .pbp]` und `caps.supports(swap)`.

- [ ] **Step 1: Write the failing tests in `Tests/MenuBar/main.swift`**

Stil wie `Tests/main.swift` (`require(_:_:)`, am Ende eine `PASS …`-Zeile). Gemeinsame Testdaten:

```swift
let caps = try CapabilityMap("(vcp(10 12 60(11 15 21 35) 62 8D A4 A5 EC DC(00 01 20 30) E2A019(00 01 07) F6 F7(42)))")
func v(_ current: Int, _ maximum: Int = 100) -> VCPValue { VCPValue(current: current, maximum: maximum) }
let base: [Int: VCPValue] = [0x10: v(72), 0x62: v(35), 0x8d: v(1), 0xdc: v(0), 0xe2a019: v(1),
                             0xa5: v(256), 0xec: v(0x0102), 0x60: v(0x2115)]
func input(_ state: [Int: VCPValue] = base, caps: CapabilityMap? = caps, ledReady: Bool = true, ownColor: Bool = false,
           statusLight: Bool = false, lastSwatch: Swatch? = nil, busy: Bool = false, messageIsError: Bool = false) -> MenuBarInput
```

Assertions (je ein `require` mit sprechender Meldung):
- Standard: `brightnessPercent == 72`, `brightnessEnabled`, `!brightnessLocked`, `volumePercent == 35`, `muted`, `imageOptions.map(\.value) == [0, 1]`, `imageSelection == 0`, `connectionState == .connected`.
- HDR (`0xdc: v(48)`): `brightnessLocked`, `!brightnessEnabled`, `imageOptions.map(\.value) == [32, 48]`.
- PiP: `pipMode == .pip`, `pipCorner == .topRight`, `pipSize == 2`, `pipSource == 33`, `pipSources.map(\.value) == [33, 53]`, `pipModes == [.off, .pip, .pbp]`, `showsCornerAndSize`, `swapEnabled`, `pipSizeOptions.map(\.value) == [0, 1, 2, 3]`.
- PbP (`0xa5: v(512)`): `!showsCornerAndSize`, `swapEnabled`.
- Aus (`0xa5: v(0)`): `!showsCornerAndSize`, `!swapEnabled`.
- Unbekannte gepackte Werte (`0xec: v(0x0007)`): `pipCorner == nil`.
- Kein PiP in der Funktionsliste (`CapabilityMap("(vcp(10 12 60 62 8D DC E2A019))")`): `!pipEnabled`, `pipModes.isEmpty`.
- Farbfelder: Statuslicht → `selectedSwatch == nil` und `ambiStateTitle == "App-Status vom Mac"`; eigene Farbe + `lastSwatch: .red` → `.red`; eigene Farbe ohne `lastSwatch` → `.custom` und `ambiStateTitle == "Eigene Farbe vom Mac"`; weder noch → `.monitor` und `ambiStateTitle == "Video folgen"`; `ledReady: false` → `!swatchesEnabled`.
- `busy: true` → `!brightnessEnabled && !volumeEnabled && !muteEnabled && !imageEnabled && !effectsEnabled && !swatchesEnabled && !pipEnabled && !swapEnabled`.
- `caps: nil` → `connectionState == .disconnected` und alle `…Enabled` false; `caps: nil, messageIsError: true` → `.error`.

`Tests/MenuBar/run.sh` nach dem Muster von `Tests/Integrations/run.sh`, kompiliert `Sources/Monitor.swift Sources/Controls.swift Sources/Catalog.swift Sources/USBDeviceInterface.swift Sources/StateLoader.swift Sources/MenuBarModel.swift Tests/MenuBar/main.swift` nach `build/menubar-tests` mit `-framework IOKit` und führt es aus.

- [ ] **Step 2: Run tests to verify they fail**

Run: `chmod +x Tests/MenuBar/run.sh && Tests/MenuBar/run.sh`
Expected: Compilerfehler „cannot find 'MenuBarInput' in scope“.

- [ ] **Step 3: Implement the types and `MenuBarDisplay.make(_:)` in `Sources/MenuBarModel.swift`**

Specs per `controlPages.flatMap(\.controls).first { $0.id == … }` nachschlagen (einmal als `private let` gebündelt).

- [ ] **Step 4: Run tests to verify they pass**

Run: `Tests/MenuBar/run.sh && Tests/run.sh`
Expected: beide enden mit einer `PASS …`-Zeile.

- [ ] **Step 5: Commit**

```bash
git add Sources/MenuBarModel.swift Tests/MenuBar
git commit -m "Add testable menu bar display model"
```

---

### Task 2: SwiftUI-Ansicht und neuer `MenuBarController`

**Files:**
- Create: `Sources/MenuBarView.swift`
- Modify: `Sources/MenuBarController.swift` (vollständig ersetzen)
- Modify: `build.sh` (`-framework SwiftUI` in der `swiftc`-Zeile ergänzen)

**Interfaces:**
- Consumes: alles aus Task 1; `connectionWarning` aus `Catalog.swift`.
- Produces:
  - `final class MenuBarViewModel: ObservableObject { @Published var display: MenuBarDisplay; @Published var canCheckUpdates: Bool; var actions: MenuBarActions }`
  - `struct MenuBarActions { var set: (String, Int) -> Void; var pickSwatch: (Swatch) -> Void; var swap: () -> Void; var toggleStatusLight: () -> Void; var refresh: () -> Void; var showWindow: () -> Void; var showIntegrations: () -> Void; var showAppSettings: () -> Void; var checkUpdates: () -> Void; var quit: () -> Void }`
  - `struct MenuBarView: View` (init mit `model: MenuBarViewModel`)
  - `MenuBarController` behält alle heutigen öffentlichen Mitglieder (`popover`, alle `on…`-Closures, `toggle(from:)`, `setBusy(_:)`, `setIntegrationStatus(_:enabled:)`, `setUpdateAvailable(_:)`). Geändert:
    - `func update(state: [Int: VCPValue], caps: CapabilityMap?, ledReady: Bool, ownColor: Bool, statusLight: Bool = false, busy: Bool, message: String, connection: String = "", messageIsError: Bool = false)`
    - `func setMessage(_ text: String, isError: Bool = false)`
    - neu: `func showPreview()` (Beispielzustand aus der Spec: verbunden, SDR, PiP oben rechts, Mittel, HDMI 1).

Verhalten des Controllers:
- Hält ein `MenuBarInput`; jede Setter-Methode ändert es und setzt `model.display = MenuBarDisplay.make(input)`.
- `pickSwatch`: Presets → `onColor(NSColor(srgbRed:…))` und `lastSwatch` merken; `.monitor` → `onRelease()`; `.custom` → `NSColorPanel.shared` öffnen (Ziel/Aktion auf den Controller, `isContinuous = true`), jede Panel-Änderung startet einen 0,4-s-`DispatchWorkItem` neu, der `onColor(panel.color)` sendet und `lastSwatch = .custom` setzt.
- `swap`: Ist `menubar.swapConfirmed` nicht gesetzt, Popover schließen und `NSAlert` mit Titel „Bilder tauschen“, Text `connectionWarning`, Knöpfen „Tauschen“/„Abbrechen“ und `showsSuppressionButton = true` („Nicht mehr fragen“) zeigen. Bei „Tauschen“ ggf. den Schlüssel setzen und `onSet("swap", 1)` aufrufen.
- Popover: `NSHostingController(rootView: MenuBarView(model: model))`, `sizingOptions = .preferredContentSize`, `behavior = .transient`, `popoverDidShow` macht das Fenster wie heute zum Key-Window mit Titel „Evnia Schnellsteuerung“. `toggle(from:)` ruft beim Öffnen `onOpen`.

Aufbau der Ansicht laut Spec-Abschnitt „Aufbau“: Kopfzeile, Regler-Kachel, zwei halbe Kacheln, Ambiglow-Kachel, Bild-im-Bild-Kachel, Fußzeile. Kacheln mit `.background(.quaternary, in: RoundedRectangle(cornerRadius: 11))` auf `.regularMaterial`; SF Symbols (`sun.max.fill`, `speaker.wave.2.fill`, `speaker.slash.fill`, `arrow.counterclockwise`, `arrow.left.arrow.right`, `ellipsis.circle`). „…“ als `Menu` mit den Einträgen aus der Spec. Eckwähler als eigene `CornerPicker`-View: abgerundetes Rechteck im Seitenverhältnis 32:9, vier Eck-Knöpfe, gewählte Ecke in Akzentfarbe; zugänglich als Gruppe mit den Ecken-Titeln. Ein- und Ausblenden von Ecke/Größe mit `withAnimation`.

Regler: lokaler `@State`-Entwurf; `Slider(value:in:onEditingChanged:)` sendet bei `editing == false` `actions.set("brightness"|"volume", Int(wert))`. Solange nicht gezogen wird, übernimmt der Entwurf bei jeder Änderung von `display` den Monitorwert (`.onChange(of: display.brightnessPercent)`), damit ein verworfener Wert zurückspringt (Review Focus).

Bedienung ruft: Stumm → `set("mute", muted ? 2 : 1)`; Bildmodus → `set("image", wert)`; Effekte → `set("ambiMode", wert)`; Modus → `set("pip", mode.rawValue)`; Ecke → `set("pipPosition", corner.rawValue)`; Größe → `set("pipSize", wert)`; Quelle → `set("pipInput", wert)`.

- [ ] **Step 1: `MenuBarView.swift` und den neuen `MenuBarController.swift` schreiben, `build.sh` anpassen**

- [ ] **Step 2: Bauen**

Run: `./build.sh 2>&1 | grep -cE "error:"`
Expected: `0`; `build/Evnia Control.app/Contents/MacOS/EvniaControl` hat einen neuen Zeitstempel.

- [ ] **Step 3: Offline-Tests unverändert grün**

Run: `Tests/run.sh && Tests/Integrations/run.sh && Tests/MenuBar/run.sh`
Expected: drei `PASS …`-Zeilen.

- [ ] **Step 4: Commit**

```bash
git add Sources/MenuBarView.swift Sources/MenuBarController.swift build.sh
git commit -m "Rebuild menu bar quick controls in SwiftUI"
```

---

### Task 3: Anbindung in `AppDelegate` und `StateLoader`

**Files:**
- Modify: `Sources/StateLoader.swift:19` (`quickControlCodes`)
- Modify: `Sources/AppDelegate.swift` (`updateQuickMenu`, Fehlerpfade, Vorschau, Farbrad-Synchronisation)
- Test: `Tests/main.swift`

**Interfaces:**
- Consumes: `MenuBarController.update(..., connection:, messageIsError:)`, `setMessage(_:isError:)`, `showPreview()` aus Task 2.
- Produces: `quickControlCodes == [0xdc, 0x10, 0x62, 0x8d, 0xe2a019, 0xa5, 0xec, 0x60]`.

- [ ] **Step 1: Failing test in `Tests/main.swift` vor der `PASS`-Zeile**

```swift
require(quickControlCodes == [0xdc, 0x10, 0x62, 0x8d, 0xe2a019, 0xa5, 0xec, 0x60], "quick controls include PiP state")
```

- [ ] **Step 2: Run to verify it fails**

Run: `Tests/run.sh`
Expected: `FAIL quick controls include PiP state`

- [ ] **Step 3: `quickControlCodes` erweitern**

- [ ] **Step 4: `AppDelegate` anbinden**
  - Neue Eigenschaft `private var statusIsError = false`. In den Fehlerpfaden von `connect`, `applySetting`, `applyColor` und `releaseLighting` auf `true` setzen, bei Erfolg und zu Beginn jeder dieser Operationen auf `false`.
  - `updateQuickMenu(_:)` übergibt `connection: connection.stringValue, messageIsError: statusIsError`.
  - Im `--ui-preview`-Zweig von `applicationDidFinishLaunching` nach `setBusy(false)` `quickMenu.showPreview()` aufrufen.
  - `onColor` bleibt: eine übergebene Farbe setzt weiter `color.color` im Hauptfenster und wendet sie an.

- [ ] **Step 5: Tests und Build**

Run: `Tests/run.sh && Tests/MenuBar/run.sh && ./build.sh 2>&1 | grep -c "error:"`
Expected: zwei `PASS …`-Zeilen, dann `0`.

- [ ] **Step 6: Commit**

```bash
git add Sources/StateLoader.swift Sources/AppDelegate.swift Tests/main.swift
git commit -m "Wire PiP state, connection status and errors into the menu bar"
```

---

### Task 4: Sicht- und Live-Prüfung

**Files:** keine Codeänderung, außer zur Behebung gefundener Fehler (dann in eigenem Commit).

- [ ] **Step 1: Vorschau ohne Monitor**

Laufenden Testbuild beenden, dann `"build/Evnia Control.app/Contents/MacOS/EvniaControl" --ui-preview &` starten und das Popover per App-Menü „Schnellsteuerung“ (⌥⌘E) öffnen. Screenshots im Hell- und Dunkelmodus.
Expected: Layout wie Variante A; Popover deutlich niedriger als 730 pt; PbP blendet Ecke und Größe aus; Eckwähler markiert oben rechts.

- [ ] **Step 2: Live am Monitor (mit dem Benutzer)**

Testbuild normal starten. Prüfen: Helligkeit (Regler loslassen → bestätigt), Stumm, Bildmodus, Farbfeld Rot, Farbrad schnell ziehen (eine Übertragung nach Ruhe), ⟲, PiP ein → Ecke, Größe, Quelle ändern → PbP → Bilder tauschen (Bestätigung erscheint einmal) → Aus.
Expected: jede Änderung meldet „… vom Monitor bestätigt.“ in der Fußzeile; Fehler erscheinen orange.

- [ ] **Step 3: Alle Offline-Tests**

Run: `Tests/run.sh && Tests/Integrations/run.sh && Tests/Login/run.sh && Tests/MenuBar/run.sh`
Expected: alle `PASS`.
