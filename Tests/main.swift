import Foundation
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
print("PASS deduplication, packed values, shared cache, manual refresh, expiry, invalidation, EQ bands, read failures, capability identity and corruption")
