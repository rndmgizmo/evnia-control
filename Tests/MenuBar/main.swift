import Foundation
func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { print("FAIL \(message)"); exit(1) }
}
let caps = try CapabilityMap("(vcp(10 12 60(11 15 21 35) 62 8D A4 A5 EC DC(00 01 20 30) E2A019(00 01 07) F6 F7(42)))")
func v(_ current: Int, _ maximum: Int = 100) -> VCPValue { VCPValue(current: current, maximum: maximum) }
let base: [Int: VCPValue] = [0x10: v(72), 0x62: v(35), 0x8d: v(1), 0xdc: v(0), 0xe2a019: v(1),
                             0xa5: v(256), 0xec: v(0x0102), 0x60: v(0x2115)]
func input(_ state: [Int: VCPValue] = base, caps: CapabilityMap? = caps, ledReady: Bool = true, ownColor: Bool = false,
           statusLight: Bool = false, lastSwatch: Swatch? = nil, busy: Bool = false, messageIsError: Bool = false) -> MenuBarInput {
    MenuBarInput(state: state, caps: caps, ledReady: ledReady, ownColor: ownColor, statusLight: statusLight,
                 lastSwatch: lastSwatch, busy: busy, connection: "USB verbunden", message: "", messageIsError: messageIsError,
                 statusLightEnabled: false, statusSummary: "Statuslicht ausgeschaltet")
}
func with(_ changes: [Int: VCPValue]) -> [Int: VCPValue] { base.merging(changes) { $1 } }

// Standard SDR state
var d = MenuBarDisplay.make(input())
require(d.brightnessPercent == 72, "brightness percent")
require(d.brightnessEnabled && !d.brightnessLocked, "SDR brightness usable")
require(d.volumePercent == 35, "volume percent")
require(d.muted, "mute value 1 means muted")
require(d.imageOptions.map(\.value) == [0, 1], "SDR picture modes only")
require(d.imageSelection == 0, "current picture mode selected")
require(d.connectionState == .connected, "connected with capabilities")

// HDR
d = MenuBarDisplay.make(input(with([0xdc: v(48)])))
require(d.brightnessLocked && !d.brightnessEnabled, "HDR locks brightness")
require(d.imageOptions.map(\.value) == [32, 48], "HDR picture modes only")

// PiP
d = MenuBarDisplay.make(input())
require(d.pipMode == .pip, "PiP mode")
require(d.pipCorner == .topRight, "packed position: top right")
require(d.pipSize == 2, "packed size: medium")
require(d.pipSource == 33, "packed secondary source: HDMI 1")
require(d.pipSources.map(\.value) == [33, 53], "advertised secondary sources")
require(d.pipModes == [.off, .pip, .pbp], "advertised PiP modes")
require(d.showsCornerAndSize, "PiP shows corner and size")
require(d.swapEnabled, "swap available in PiP")
require(d.pipSizeOptions.map(\.value) == [0, 1, 2, 3], "four PiP sizes")
d = MenuBarDisplay.make(input(with([0xa5: v(512)])))
require(!d.showsCornerAndSize && d.swapEnabled, "PbP hides corner and size, keeps swap")
d = MenuBarDisplay.make(input(with([0xa5: v(0)])))
require(!d.showsCornerAndSize && !d.swapEnabled, "PiP off hides corner, size and swap")
d = MenuBarDisplay.make(input(with([0xec: v(0x0007)])))
require(d.pipCorner == nil, "unknown packed position selects no corner")
let noPiP = try CapabilityMap("(vcp(10 12 60 62 8D DC E2A019))")
d = MenuBarDisplay.make(input(caps: noPiP))
require(!d.pipEnabled && d.pipModes.isEmpty, "firmware without PiP disables the tile")

// Ambiglow swatches
d = MenuBarDisplay.make(input(statusLight: true))
require(d.selectedSwatch == nil && d.ambiStateTitle == "App-Status vom Mac", "status light marks no swatch")
d = MenuBarDisplay.make(input(ownColor: true, lastSwatch: .red))
require(d.selectedSwatch == .red, "own color marks last sent swatch")
d = MenuBarDisplay.make(input(ownColor: true))
require(d.selectedSwatch == .custom && d.ambiStateTitle == "Eigene Farbe vom Mac", "own color from main window marks color wheel")
d = MenuBarDisplay.make(input())
require(d.selectedSwatch == .monitor && d.ambiStateTitle == "Video folgen", "monitor control marks release swatch")
require(!MenuBarDisplay.make(input(ledReady: false)).swatchesEnabled, "swatches need LED controller")

// Busy and disconnected
d = MenuBarDisplay.make(input(busy: true))
require(!d.brightnessEnabled && !d.volumeEnabled && !d.muteEnabled && !d.imageEnabled && !d.effectsEnabled
        && !d.swatchesEnabled && !d.pipEnabled && !d.swapEnabled, "busy disables every control")
d = MenuBarDisplay.make(input(caps: nil))
require(d.connectionState == .disconnected, "no capabilities means disconnected")
require(!d.brightnessEnabled && !d.volumeEnabled && !d.muteEnabled && !d.imageEnabled && !d.effectsEnabled
        && !d.swatchesEnabled && !d.pipEnabled && !d.swapEnabled, "disconnected disables every control")
require(MenuBarDisplay.make(input(busy: true)).busy && !MenuBarDisplay.make(input()).busy, "busy shown for progress indicator")
require(MenuBarDisplay.make(input(caps: nil, messageIsError: true)).connectionState == .error, "failed connection shows error")
// Slider: keyboard and VoiceOver changes arrive without a drag; they must still be sent
require(LevelCommit.value(draft: 80, editing: false, current: 72) == 80, "keyboard slider change is sent")
require(LevelCommit.value(draft: 80, editing: true, current: 72) == nil, "no send while dragging")
require(LevelCommit.value(draft: 72.2, editing: false, current: 72) == nil, "resync to the monitor value is not sent back")
require(LevelCommit.value(draft: 50, editing: false, current: nil) == nil, "unknown value is never sent")
print("PASS menu bar model: percent, HDR lock, picture filter, PiP packed values and visibility, swatches, busy and disconnected")
