import AppKit
import Sparkle
final class Delegate: NSObject, SPUUpdaterDelegate {
    func updaterShouldRelaunchApplication(_ updater: SPUUpdater) -> Bool { false }
}
let delegate = Delegate()
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let controller = SPUStandardUpdaterController(startingUpdater:false,updaterDelegate:delegate,userDriverDelegate:nil)
controller.startUpdater()
print("SPARKLE_STARTED canCheck=\(controller.updater.canCheckForUpdates)")
controller.checkForUpdates(nil)
app.run()
