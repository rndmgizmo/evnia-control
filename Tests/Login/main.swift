import AppKit
func check(_ value: @autoclosure () -> Bool,_ label: String) { if !value() { fatalError(label) }; print("PASS " + label) }
func event(_ id: AEEventID = kAEOpenApplication,_ data: OSType? = nil) -> NSAppleEventDescriptor {
    let e=NSAppleEventDescriptor(eventClass:kCoreEventClass,eventID:id,targetDescriptor:nil,returnID:AEReturnID(kAutoGenerateReturnID),transactionID:AETransactionID(kAnyTransactionID))
    if let data { e.setParam(NSAppleEventDescriptor(enumCode:data),forKeyword:keyAEPropData) }
    return e
}
check(!AppLaunchMode.startsInBackground(event:nil,arguments:[]),"manual CLI launch shows window")
check(!AppLaunchMode.startsInBackground(event:event(),arguments:[]),"manual app opening shows window")
check(AppLaunchMode.startsInBackground(event:event(kAEOpenApplication,keyAELaunchedAsLogInItem),arguments:[]),"login Apple event starts hidden")
check(!AppLaunchMode.startsInBackground(event:event(kAEReopenApplication,keyAELaunchedAsLogInItem),arguments:[]),"reopen is not mistaken for login")
check(AppLaunchMode.startsInBackground(event:nil,arguments:["--background"]),"explicit background startup")
final class FakeLogin: LoginItemServicing {
    var state = LoginItemState.off
    var registers=0, unregisters=0, approval=false, fail=false
    func register() throws { registers += 1; if fail { throw NSError(domain:"test",code:1) }; state = approval ? .requiresApproval : .enabled }
    func unregister() throws { unregisters += 1; if fail { throw NSError(domain:"test",code:2) }; state = .off }
}
let service=FakeLogin(), manager=LoginItemManager(service:service,canConfigure:true)
check(!manager.isSelected,"default startup disabled")
manager.setEnabled(true); check(manager.isSelected && manager.state == .enabled && service.registers==1,"register reflected from OS state")
manager.setEnabled(true); check(service.registers==1,"enabled state not re-registered")
manager.setEnabled(false); check(!manager.isSelected && service.unregisters==1,"unregister reflected from OS state")
service.approval=true; manager.setEnabled(true); check(manager.state == .requiresApproval && manager.isSelected,"pending approval is visible")
manager.setEnabled(false); check(service.state == .off,"pending approval can be removed")
service.fail=true; manager.setEnabled(true); check(!manager.isSelected && manager.errorMessage != nil,"failed registration never claims success")
service.fail=false; manager.setEnabled(true); service.fail=true; manager.setEnabled(false); check(manager.isSelected && manager.errorMessage != nil,"failed unregister does not lie about active item")
service.state = .off; manager.refresh(); check(!manager.isSelected,"external OS change reflected")
let blocked=LoginItemManager(service:service,canConfigure:false);let before=service.registers
blocked.setEnabled(true);check(service.registers==before,"temporary preview cannot register a login item")
