import Foundation
let monitor = Monitor()
let start = ProcessInfo.processInfo.systemUptime
func elapsed() -> Double { ProcessInfo.processInfo.systemUptime - start }
func log(_ label: String) { print(String(format:"%.3fs %@", elapsed(),label)); fflush(stdout) }
do {
    let caps = try CapabilityMap(monitor.capabilities())
    log("capabilities bytes=\(caps.raw.utf8.count)")
    _ = try monitor.prepareLighting()
    var state: [Int:VCPValue] = [:]
    for code in [0x10,0x62,0x8d,0xdc,0xe2a019,0xa5,0xe2a008,0xe2a006] where caps.entries[code] != nil { state[code] = try monitor.readControl(code) }
    log("old page prerequisites")
    for spec in controlPages[0].controls where caps.supports(spec) {
        if state[spec.code] == nil { state[spec.code] = try monitor.readSetting(spec) }
    }
    log("old startup / picture complete")
    for code in [0x10,0x62,0x8d,0xdc,0xe2a019] { _ = try monitor.readControl(code) }
    log("old menu refresh complete")
    try monitor.disconnect()
} catch { print("FAIL \(error)"); exit(1) }
