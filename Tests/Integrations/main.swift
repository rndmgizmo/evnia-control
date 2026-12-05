import Foundation
func check(_ condition: @autoclosure () -> Bool, _ text: String) {
    guard condition() else { print("FAIL \(text)"); exit(1) }
}
func rejects(_ label: String, _ body: () throws -> Void) { do { try body(); print("FAIL accepted \(label)"); exit(1) } catch {} }
let teams = try IntegrationDefinition.decode(Data(contentsOf:URL(fileURLWithPath:"Integrations/teams.json")))
let discord = try IntegrationDefinition.decode(Data(contentsOf:URL(fileURLWithPath:"Integrations/discord.json")))
let custom = try IntegrationDefinition.decode(Data(contentsOf:URL(fileURLWithPath:"Integrations/custom-example.json")))
func control(_ text: String, _ value: Bool? = nil) -> ObservedControl { ObservedControl(labels:[text],pressed:value) }
check(CallMatcher.status(controls:[control("Leave"),control("Mute microphone (⌘⇧M)")],definition:teams,complete:true) == .inCall,"English Teams call")
check(CallMatcher.status(controls:[control("Verlassen"),control("Stummschaltung aufheben")],definition:teams,complete:true) == .muted,"German Teams muted")
check(CallMatcher.status(controls:[control("Verlassen"),control("Mikrofon wieder aktivieren")],definition:teams,complete:true) == .muted,"live Teams PWA muted label")
check(CallMatcher.status(controls:[control("Mute")],definition:discord,complete:true) == .idle,"mute button alone never proves call")
check(CallMatcher.status(controls:[control("Disconnect"),control("Mute",true)],definition:discord,complete:true) == .muted,"Discord toggle")
check(CallMatcher.status(controls:[control("Disconnect"),control("Mute",false)],definition:discord,complete:true) == .inCall,"Discord open microphone")
check(CallMatcher.status(controls:[control("Leave"),control("Mute"),control("Unmute")],definition:teams,complete:true) == .unknown,"contradictory state")
check(CallMatcher.status(controls:[control("Leave")],definition:teams,complete:true) == .unknown,"missing microphone state")
check(CallMatcher.status(controls:[],definition:teams,complete:false) == .unknown,"truncated/unresponsive UI never idle")
check(!CallMatcher.matches(["Unmute microphone"],["Mute"]),"negation never matches mute")
check(CallMatcher.status(controls:[control("Verbindung trennen"),control("Stummschalten",ObservedControl.booleanValue("on"))],definition:discord,complete:true) == .muted,"live Discord switch value")
check(CallMatcher.status(controls:[control("Verbindung trennen"),control("Stummschalten")],definition:discord,complete:true) == .unknown,"unreadable switch value never implies open microphone")
check(ObservedControl.booleanValue("off") == false && ObservedControl.booleanValue(NSNumber(value:true)) == true && ObservedControl.booleanValue("mixed") == nil,"AX Boolean formats")
check(StatusResolver.active(["teams":.muted,"discord":.inCall]) == .inCall,"open microphone takes priority")
check(StatusResolver.active(["teams":.unknown]) == nil,"unknown does not control LEDs")
check(ObservedControl.booleanValue(NSNumber(value:0.5)) == nil,"non-Boolean numeric values rejected")
for (label,status) in [("Verfügbar",CallStatus.available),("Available",.available),("Beschäftigt",.busy),("Nicht stören",.busy),("Busy",.busy),("Do not disturb",.busy),("Abwesend",.away),("Bin gleich zurück",.away),("Away",.away),("Be right back",.away),("Offline",.offline),("Als offline anzeigen",.offline)] {
    let prefix = ["Available","Busy","Do not disturb","Away","Be right back"].contains(label) ? "Your profile, status " : "Ihr Profil, Status "
    check(IntegrationMatcher.status(controls:[control(prefix+label)],definition:teams,complete:true) == status,"own Teams presence: \(label)")
}
let availableProfile = control("Ihr Profil, Status Verfügbar ")
check(teams.clients?.contains(where: { $0.bundleIdentifiers.contains("com.microsoft.teams2") }) == true,"native Teams client explicitly declared")
check(IntegrationMatcher.status(controls:[control("Your profile, status: Available")],definition:teams,complete:true) == .available,"own profile with native-style status delimiter")
// Synthetic accessibility fixtures, not recordings from an installed Teams desktop client.
final class FixtureNode {
    let role: String, label: String
    let children: [FixtureNode]
    let readable: Bool
    init(_ role: String, _ label: String = "", _ children: [FixtureNode] = [], readable: Bool = true) {
        self.role = role; self.label = label; self.children = children; self.readable = readable
    }
}
struct FixtureReader: ControlTreeReader {
    func structure(_ node: FixtureNode) -> ControlTreeStructure<FixtureNode>? { node.readable ? ControlTreeStructure(role:node.role,children:node.children) : nil }
    func metadata(_ node: FixtureNode) -> ObservedControl? { ObservedControl(labels:[node.label],pressed:nil) }
}
let nativeMain = FixtureNode("AXWindow","",[FixtureNode("AXWebArea","",[FixtureNode("AXButton","Your profile, status Available")])])
let nativeMeeting = FixtureNode("AXWindow","",[FixtureNode("AXToolbar","",[FixtureNode("AXButton","Leave (⌘⇧H)"),FixtureNode("AXButton","Unmute microphone (⌘⇧M)")])])
check(AccessibilityTreeScanner.read(windows:[nativeMain,nativeMeeting],reader:FixtureReader(),definition:teams) == .muted,"separate desktop meeting window overrides presence")
check(AccessibilityTreeScanner.read(windows:[nativeMeeting,nativeMain],reader:FixtureReader(),definition:teams) == .muted,"window order does not change call result")
check(AccessibilityTreeScanner.read(windows:[nativeMain],reader:FixtureReader(),definition:teams) == .available,"nested web area in native app")
check(AccessibilityTreeScanner.read(windows:[nativeMain,FixtureNode("AXWindow")],reader:FixtureReader(),definition:teams) == .available,"empty secondary native window does not hide own presence")
let missingMic = FixtureNode("AXWindow","",[FixtureNode("AXButton","Leave")])
let unrelatedMic = FixtureNode("AXWindow","",[FixtureNode("AXButton","Mute")])
check(AccessibilityTreeScanner.read(windows:[missingMic,unrelatedMic],reader:FixtureReader(),definition:teams) == .unknown,"never borrow microphone state from another window")
check(AccessibilityTreeScanner.read(windows:[nativeMain,FixtureNode("AXWindow",readable:false)],reader:FixtureReader(),definition:teams) == .unknown,"unreadable call window blocks presence")
check(AccessibilityTreeScanner.read(windows:[nativeMain],reader:FixtureReader(),definition:teams,maximumNodes:1) == .unknown,"bounded scan fails closed")
check(AccessibilityTreeScanner.read(windows:[nativeMain],reader:FixtureReader(),definition:teams,hasTime:{false}) == .unknown,"timeout fails closed")
let menuWindow = FixtureNode("AXWindow","",[FixtureNode("AXMenu","List of account manager options",[FixtureNode("AXMenuItem","Away, Change status"),FixtureNode("AXMenuItem","Available")])])
check(AccessibilityTreeScanner.read(windows:[menuWindow],reader:FixtureReader(),definition:teams) == .away,"own account menu ancestry survives traversal")
check(StatusResolver.combinedClients([.available,.unknown]) == .unknown,"unreadable native app cannot be hidden by PWA green")
check(IntegrationMatcher.status(controls:[availableProfile,control("Beschäftigt"),control("Kontakt, Status Abwesend")],definition:teams,complete:true) == .available,"contact labels and status-menu choices never override own profile")
check(IntegrationMatcher.status(controls:[control("Verfügbar")],definition:teams,complete:true) == .unknown,"unscoped status never controls LEDs")
check(IntegrationMatcher.status(controls:[control("Ihr Profil, Status Available tomorrow")],definition:teams,complete:true) == .unknown,"presence requires full exact state")
check(IntegrationMatcher.status(controls:[availableProfile,control("Ihr Profil, Status Abwesend")],definition:teams,complete:true) == .unknown,"conflicting own profiles fail closed")
check(IntegrationMatcher.status(controls:[availableProfile],definition:teams,complete:false) == .unknown,"truncated scan cannot hide a call behind green presence")
check(IntegrationMatcher.status(controls:[availableProfile],definition:teams,complete:true,includePresence:false) == .idle,"presence can be disabled independently")
check(IntegrationMatcher.status(controls:[availableProfile,control("Verlassen"),control("Mikrofon wieder aktivieren")],definition:teams,complete:true) == .muted,"call mute overrides available presence")
check(IntegrationMatcher.status(controls:[availableProfile,control("Verlassen")],definition:teams,complete:true) == .unknown,"ambiguous call never falls back to green")
let ownMenuStatus = ObservedControl(labels:["Beschäftigt, Status ändern"],pressed:nil,isOwnProfileMenu:true)
check(IntegrationMatcher.status(controls:[ownMenuStatus],definition:teams,complete:true) == .busy,"live Teams profile menu current-status item")
check(IntegrationMatcher.status(controls:[control("Beschäftigt, Status ändern")],definition:teams,complete:true) == .unknown,"menu status requires verified own account-menu ancestry")
check(IntegrationMatcher.status(controls:[ownMenuStatus,control("Verfügbar"),control("Abwesend")],definition:teams,complete:true) == .busy,"status choices do not override selected profile-menu status")
check(IntegrationMatcher.status(controls:[ownMenuStatus,availableProfile],definition:teams,complete:true) == .unknown,"inconsistent menu and profile status fail closed")
check(StatusResolver.active(["teams":.available,"discord":.muted]) == .muted,"Discord call overrides Teams presence")
check(StatusResolver.active(["one":.available,"two":.busy,"three":.away]) == .busy,"busy presence takes priority across adapters")
check(StatusResolver.active(["teams":.offline]) == nil,"offline releases LEDs")
check(StatusColor.presence(.available) == .available && StatusColor.presence(.busy) == .call && StatusColor.presence(.away) == .muted && StatusColor.presence(.offline) == nil,"presence color mapping")
check(Monitor.ledWireFrame(red:0,green:100,blue:0) == Array(repeating:[UInt8(0),0,100],count:44).flatMap { $0 },"physical green uses R/B/G wire slots")
check(Monitor.logicalLEDFrame(Array(repeating:[UInt8(0),100,0],count:44).flatMap { $0 }) == StatusColor(red:0,green:0,blue:100).frame,"device observation: previous green bytes produced blue")
check(Monitor.logicalLEDFrame(Array(repeating:[UInt8(100),80,0],count:44).flatMap { $0 }) == StatusColor(red:100,green:0,blue:80).frame,"device observation: previous yellow bytes produced magenta")
var debounce = StatusDebouncer()
check(debounce.observe(.inCall) == .unknown,"one ambiguous/transient poll")
check(debounce.observe(.inCall) == .inCall,"two consistent polls")
check(debounce.observe(.idle) == .inCall,"short UI hiccup")
check(debounce.observe(.idle) == .idle,"call end stabilized")
let url = URL(string:"evnia-control://status?source=my-app&state=inCall&ttl=5&key=test-key")!
let event = try IntegrationEvent.parse(url,key:"test-key",definitions:[custom],now:100)
check(event.expires == 105 && event.status == .inCall,"bounded event lease")
let presenceEvent = try IntegrationEvent.parse(URL(string:"evnia-control://status?source=my-app&state=available&ttl=5&key=test-key")!,key:"test-key",definitions:[custom],now:100)
check(presenceEvent.status == .available && presenceEvent.expires == 105,"custom adapters can report leased presence")
rejects("wrong key") { _ = try IntegrationEvent.parse(url,key:"wrong",definitions:[custom],now:100) }
rejects("unknown source") { _ = try IntegrationEvent.parse(url,key:"test-key",definitions:[],now:100) }
rejects("built-in source spoof") { _ = try IntegrationEvent.parse(URL(string:"evnia-control://status?source=teams&state=inCall&key=k")!,key:"k",definitions:[teams],now:0) }
rejects("unbounded lease") { _ = try IntegrationEvent.parse(URL(string:"evnia-control://status?source=my-app&state=inCall&ttl=9999&key=k")!,key:"k",definitions:[custom],now:0) }
rejects("duplicate field") { _ = try IntegrationEvent.parse(URL(string:"evnia-control://status?source=my-app&source=other&state=inCall&key=k")!,key:"k",definitions:[custom],now:0) }
rejects("unexpected action") { _ = try IntegrationEvent.parse(URL(string:"evnia-control://status?source=my-app&state=refresh&key=k")!,key:"k",definitions:[custom],now:0) }
rejects("unknown executable field") {
    var object = try JSONSerialization.jsonObject(with:Data(contentsOf:URL(fileURLWithPath:"Integrations/custom-example.json"))) as! [String:Any]
    object["script"] = "anything"
    _ = try IntegrationDefinition.decode(JSONSerialization.data(withJSONObject:object))
}
rejects("oversized module") { _ = try IntegrationDefinition.decode(Data(repeating:32,count:32769)) }
rejects("unknown nested presence rule") {
    var object = try JSONSerialization.jsonObject(with:Data(contentsOf:URL(fileURLWithPath:"Integrations/teams.json"))) as! [String:Any]
    var rules = object["presenceRules"] as! [String:Any]; rules["script"] = "anything"; object["presenceRules"] = rules
    _ = try IntegrationDefinition.decode(JSONSerialization.data(withJSONObject:object))
}
final class FakeLights: IntegrationLightTransport {
    var control: [UInt8] = [1,2,3], frame = StatusColor(red:1,green:2,blue:3).frame
    var captured = true, captures = 0, fail = false
    func snapshotLighting() throws -> LightingSnapshot { captures += 1; return LightingSnapshot(control:control,frame:frame,wasCaptured:captured) }
    func setColor(red:UInt8,green:UInt8,blue:UInt8) throws { if fail { throw EvniaError.invalid("USB test error") }; frame = StatusColor(red:red,green:green,blue:blue).frame; captured = true; control = [9,9,9] }
    func readLEDFrame() throws -> [UInt8] { frame }
    func restoreLighting(_ snapshot: LightingSnapshot) throws { control = snapshot.control; frame = snapshot.frame; captured = snapshot.wasCaptured }
}
let transport = FakeLights(), light = IntegrationLighting(monitor:transport)
let original = try transport.snapshotLighting()
try light.apply(.call); try light.apply(.muted)
check(transport.captures == 2,"one baseline snapshot across status transitions")
try light.apply(nil)
check(transport.control == original.control && transport.frame == original.frame && transport.captured == original.wasCaptured && !light.isActive,"restore previous manual color and owner")
transport.captured = false
try light.apply(.call); try light.restore()
check(!transport.captured,"restore native ownership")
transport.fail = true
rejects("USB error") { try light.apply(.muted) }
check(!light.isActive && transport.frame == original.frame,"restore on write failure")
let latest = LatestLightingRequest(), old = latest.invalidate(), new = latest.invalidate()
check(!latest.isCurrent(old) && latest.isCurrent(new),"skip superseded lighting requests")
print("PASS Teams/Discord DE+EN calls and presence, own-profile scoping, call priority, ambiguity, debounce, leases, event validation, module limits, light restoration and USB failure cleanup")
