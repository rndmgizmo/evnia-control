import Foundation
let monitor = Monitor(), light: IntegrationLighting
light = IntegrationLighting(monitor:monitor)
func require(_ condition: @autoclosure () throws -> Bool, _ text: String) throws {
    guard try condition() else { throw EvniaError.invalid(text) }
    print("PASS \(text)"); fflush(stdout)
}
var failed = false
do {
    let native = try monitor.snapshotLighting()
    try light.apply(StatusColor.available.dimmed(35))
    try require(try monitor.readLEDFrame() == StatusColor.available.dimmed(35).frame,"available indicator: corrected green frame read back")
    Thread.sleep(forTimeInterval:1)
    try light.apply(StatusColor.call.dimmed(35))
    try require(try monitor.readLEDFrame() == StatusColor.call.dimmed(35).frame,"call indicator: all 44 LEDs read back")
    Thread.sleep(forTimeInterval:1.5)
    try light.apply(StatusColor.muted.dimmed(35))
    try require(try monitor.readLEDFrame() == StatusColor.muted.dimmed(35).frame,"muted indicator: all 44 LEDs read back")
    Thread.sleep(forTimeInterval:1.5)
    try light.restore()
    let restored = try monitor.snapshotLighting()
    try require(restored.control == native.control && !restored.wasCaptured,"native lighting control restored")
    let manual = StatusColor(red:0,green:60,blue:80)
    try monitor.setColor(red:manual.red,green:manual.green,blue:manual.blue)
    let manualState = try monitor.snapshotLighting()
    try light.apply(StatusColor.call.dimmed(35))
    Thread.sleep(forTimeInterval:1)
    try light.restore()
    let returned = try monitor.snapshotLighting()
    let logical = try monitor.readLEDFrame()
    print("DETAIL manual raw=\(Array(manualState.frame.prefix(3))) returned raw=\(Array(returned.frame.prefix(3))) logical=\(Array(logical.prefix(3))) controls=\(returned.control == manualState.control) owner=\(returned.wasCaptured)")
    try require(manualState.frame == Monitor.ledWireFrame(red:manual.red,green:manual.green,blue:manual.blue) && returned.frame == manualState.frame && returned.control == manualState.control && returned.wasCaptured && (try monitor.readLEDFrame()) == manual.frame,"previous manual color and ownership restored")
    try monitor.releaseLighting()
    let final = try monitor.snapshotLighting()
    try require(final.control == native.control && !final.wasCaptured,"final native lighting baseline restored")
} catch { print("FAIL \(error)"); failed = true }
do { try light.restore(); try monitor.disconnect() } catch { print("CLEANUP ERROR \(error)"); failed = true }
exit(failed ? 1 : 0)
