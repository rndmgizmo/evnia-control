import Foundation
import IOKit
func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { print("FAIL \(message)"); exit(1) }
}
let caps = try CapabilityMap("(vcp(10 60(11 15 21 35) EC DC(00 30) 62 8D E2A019 E2A001(00 01 02 03 04) E2A039))")
let all = controlPages.flatMap(\.controls)
let primary = all.first { $0.id == "input" }!, secondary = all.first { $0.id == "pipInput" }!
var now = 0.0, reads: [Int] = [], bands: [Int] = [], fail = false
let loader = StateLoader(read: { code in
    reads.append(code)
    if fail { throw EvniaError.invalid("test error") }
    return VCPValue(current: code == 0x60 ? 0x3515 : 50, maximum: 100)
}, readSetting: { spec in
    bands.append(spec.eqBand!)
    return VCPValue(current: spec.eqBand!, maximum: 16)
}, clock: { now })
var result = loader.load(specs: [primary,secondary], dependencies: [0x60], caps: caps, force: true)
require(reads == [0x60], "duplicate packed-source reads")
require(primary.extract(result.values["input"]!.current) == 21 && secondary.extract(result.values["pipInput"]!.current) == 53, "packed-source values")
_ = loader.load(specs: [primary], dependencies: [], caps: caps)
require(reads.count == 1, "fresh cache hit")
_ = loader.load(specs: [primary], dependencies: [], caps: caps, force: true)
require(reads.count == 2, "explicit refresh bypass")
now = 9
_ = loader.load(specs: [primary], dependencies: [], caps: caps)
require(reads.count == 3, "expired cache refreshed")
loader.invalidate()
_ = loader.load(specs: [primary], dependencies: [], caps: caps)
require(reads.count == 4, "write/reconnect invalidation")
let eq = all.filter { $0.eqBand != nil }
result = loader.load(specs: eq, dependencies: [], caps: caps)
require(bands == [0,1,2,3,4] && result.values["eq4"]?.current == 4, "separate equalizer bands")
_ = loader.load(specs: eq, dependencies: [], caps: caps)
require(bands.count == 5, "equalizer cache")
fail = true
result = loader.load(specs: [primary,secondary], dependencies: [], caps: caps, force: true)
require(result.values.isEmpty && result.errors.count == 2, "failed reads remove old values")
fail = false
_ = loader.load(specs: [primary], dependencies: [], caps: caps)
require(reads.count == 6, "failure never cached")
let suite = "local.evniamac.tests." + UUID().uuidString
let defaults = UserDefaults(suiteName: suite)!
defer { defaults.removePersistentDomain(forName: suite) }
let cache = CapabilityCache(defaults: defaults)
let date = Date(timeIntervalSince1970: 100000)
cache.save(caps.raw, identity: "connection-a", now: date)
require(cache.load(identity: "connection-a", now: date) == caps.raw, "capability cache")
require(cache.load(identity: "connection-b", now: date) == nil, "changed device/boot invalidates capabilities")
require(cache.load(identity: "connection-a", now: date.addingTimeInterval(86401)) == nil, "capability expiry")
cache.save("corrupt", identity: "connection-a", now: date)
require(cache.load(identity: "connection-a", now: date) == nil, "corrupt capability rejection")
require(StateLoader.dependencies(for: controlPages[0]) == [0xdc], "picture reads only needed prerequisites")
// Dead USB handles are dropped; ordinary protocol or timeout errors keep the connection.
require(Monitor.isDeadHandle(EvniaError.requestFailed(address: 0x10, code: kIOReturnNoDevice)), "removed device drops handle")
require(Monitor.isDeadHandle(EvniaError.requestFailed(address: 0xe100, code: kIOReturnNotResponding)), "unresponsive device drops handle")
require(!Monitor.isDeadHandle(EvniaError.requestFailed(address: 0x10, code: kIOReturnTimeout)), "timeout keeps handle")
require(!Monitor.isDeadHandle(EvniaError.invalid("checksum")), "protocol error keeps handle")
// Quitting: never block log out, shutdown or an update; ask only on a manual quit with our light stuck.
func quitEvent(reason: UInt32?) -> NSAppleEventDescriptor {
    let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEQuitApplication),
                                       targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
    if let reason { event.setAttribute(NSAppleEventDescriptor(enumCode: reason), forKeyword: AEKeyword(kAEQuitReason)) }
    return event
}
require(TerminationPolicy.origin(quitEvent: nil, powerOff: false, updateRelaunch: false) == .user, "menu quit is manual")
require(TerminationPolicy.origin(quitEvent: quitEvent(reason: nil), powerOff: false, updateRelaunch: false) == .user, "Dock quit is manual")
require(TerminationPolicy.origin(quitEvent: quitEvent(reason: UInt32(kAELogOut)), powerOff: false, updateRelaunch: false) == .system, "log out quit reason")
require(TerminationPolicy.origin(quitEvent: quitEvent(reason: UInt32(kAEShutDown)), powerOff: false, updateRelaunch: false) == .system, "shutdown quit reason")
require(TerminationPolicy.origin(quitEvent: nil, powerOff: true, updateRelaunch: false) == .system, "power-off notification")
require(TerminationPolicy.origin(quitEvent: quitEvent(reason: UInt32(kAELogOut)), powerOff: false, updateRelaunch: true) == .update, "update relaunch")
require(TerminationPolicy.decide(restored: false, lightingOwned: true, origin: .user) == .ask, "manual quit with stuck light asks")
require(TerminationPolicy.decide(restored: false, lightingOwned: true, origin: .system) == .terminate, "system quit never blocked")
require(TerminationPolicy.decide(restored: false, lightingOwned: true, origin: .update) == .terminate, "update never blocked")
require(TerminationPolicy.decide(restored: false, lightingOwned: false, origin: .user) == .terminate, "timeout without own light quits")
require(TerminationPolicy.decide(restored: true, lightingOwned: true, origin: .user) == .terminate, "restored light quits")
require(!USBDeviceWatcher.isPresent(USBDeviceID(vendorID: 0xFFFF, productID: 0xFFFE)), "absent device not present")
require(quickControlCodes == [0xdc, 0x10, 0x62, 0x8d, 0xe2a019, 0xa5, 0xec, 0x60], "quick controls include PiP state")
let quickWithoutPiP = try CapabilityMap("(vcp(10 12 62 8D DC E2A019))")
require(quickControlSpecs(supportedBy: quickWithoutPiP).map(\.code) == [0xdc, 0x10, 0x62, 0x8d, 0xe2a019], "quick completeness counts only advertised codes")
print("PASS deduplication, packed values, shared cache, manual refresh, expiry, invalidation, EQ bands, read failures, capability identity and corruption, dead USB handles, quit policy")
