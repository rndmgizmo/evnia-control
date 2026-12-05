import Foundation
let monitor = Monitor()
let loader = StateLoader(monitor: monitor)
let start = ProcessInfo.processInfo.systemUptime
func log(_ label: String) { print(String(format:"%.4fs %@",ProcessInfo.processInfo.systemUptime - start,label)); fflush(stdout) }
func checked(_ result: StateSnapshot, count: Int) throws {
    guard result.errors.isEmpty, result.values.count == count else { throw EvniaError.invalid("Incomplete snapshot: \(result.values.count)/\(count), \(result.errors)") }
}
do {
    let cold = CommandLine.arguments.contains("--cold")
    let caps = try CapabilityMap(monitor.capabilities(forceRefresh: cold))
    log("capabilities \(cold ? "cold" : "cached") identityAvailable=\(try monitor.capabilityCacheIdentity() != nil)")
    try checked(loader.quick(caps:caps),count:5)
    _ = try monitor.prepareLighting()
    log("core menu states ready")
    let picture = controlPages[0]
    try checked(loader.load(specs:picture.controls,dependencies:StateLoader.dependencies(for:picture),caps:caps),count:picture.controls.count)
    log("picture complete")
    try checked(loader.quick(caps:caps),count:5)
    log("reopen menu complete")
    try checked(loader.load(specs:picture.controls,dependencies:StateLoader.dependencies(for:picture),caps:caps),count:picture.controls.count)
    log("reopen picture complete")
    try checked(loader.quick(caps:caps,force:true),count:5)
    log("forced menu refresh complete")
    if CommandLine.arguments.contains("--all-pages") {
        for page in controlPages {
            try checked(loader.load(specs:page.controls,dependencies:StateLoader.dependencies(for:page),caps:caps,force:true),count:page.controls.filter { caps.supports($0) }.count)
            log("verified \(page.title)")
        }
    }
    try monitor.disconnect()
} catch { print("FAIL \(error)"); exit(1) }
