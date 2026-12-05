import Foundation
import IOKit
import IOKit.usb

// MARK: - Termination

enum QuitOrigin: Equatable {
    /// ⌘Q, menu or Dock: the user can still decide to keep the app running.
    case user
    /// Log out, restart or shut down: never block the system.
    case system
    /// Sparkle relaunch after an update: never block the installation.
    case update
}

enum TerminationDecision: Equatable { case terminate, ask }

enum TerminationPolicy {
    static func origin(quitEvent: NSAppleEventDescriptor?, powerOff: Bool, updateRelaunch: Bool) -> QuitOrigin {
        if updateRelaunch { return .update }
        if powerOff { return .system }
        // macOS attaches a quit reason only to quit events sent for log out, restart and shut down.
        if let event = quitEvent, event.eventClass == AEEventClass(kCoreEventClass),
           event.eventID == AEEventID(kAEQuitApplication),
           event.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason)) != nil {
            return .system
        }
        return .user
    }

    /// Only a manual quit may be held back, and only when our own light could not be returned.
    static func decide(restored: Bool, lightingOwned: Bool, origin: QuitOrigin) -> TerminationDecision {
        restored || !lightingOwned || origin != .user ? .terminate : .ask
    }
}

// MARK: - USB presence

/// Reports appearing and disappearing USB devices on the main queue.
/// Devices already connected at start are not reported as changes.
final class USBDeviceWatcher {
    enum Change { case appeared, removed }

    private let devices: [USBDeviceID]
    private let onChange: (Change) -> Void
    private var port: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []

    init(devices: [USBDeviceID], onChange: @escaping (Change) -> Void) {
        self.devices = devices
        self.onChange = onChange
    }

    deinit { stop() }

    func start() {
        guard port == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let kinds: [(String, IOServiceMatchingCallback)] = [
            (kIOFirstMatchNotification, USBDeviceWatcher.appeared),
            (kIOTerminatedNotification, USBDeviceWatcher.removed)
        ]
        for device in devices {
            for (kind, callback) in kinds {
                var iterator: io_iterator_t = IO_OBJECT_NULL
                guard IOServiceAddMatchingNotification(port, kind, Self.matching(device), callback, context, &iterator) == kIOReturnSuccess else { continue }
                iterators.append(iterator)
                // Draining arms the notification. Existing devices are the starting state, not a change.
                Self.drain(iterator)
            }
        }
    }

    func stop() {
        iterators.forEach { IOObjectRelease($0) }
        iterators = []
        if let port { IONotificationPortDestroy(port) }
        port = nil
    }

    static func isPresent(_ device: USBDeviceID) -> Bool {
        var iterator: io_iterator_t = IO_OBJECT_NULL
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching(device), &iterator) == kIOReturnSuccess else { return false }
        defer { IOObjectRelease(iterator) }
        return drain(iterator)
    }

    private static func matching(_ device: USBDeviceID) -> CFDictionary {
        let dictionary = IOServiceMatching(kIOUSBDeviceClassName) as NSMutableDictionary
        dictionary[kUSBVendorID] = NSNumber(value: device.vendorID)
        dictionary[kUSBProductID] = NSNumber(value: device.productID)
        return dictionary
    }

    @discardableResult
    private static func drain(_ iterator: io_iterator_t) -> Bool {
        var found = false
        while case let service = IOIteratorNext(iterator), service != IO_OBJECT_NULL {
            found = true
            IOObjectRelease(service)
        }
        return found
    }

    private static let appeared: IOServiceMatchingCallback = { context, iterator in
        guard let context, USBDeviceWatcher.drain(iterator) else { return }
        Unmanaged<USBDeviceWatcher>.fromOpaque(context).takeUnretainedValue().onChange(.appeared)
    }

    private static let removed: IOServiceMatchingCallback = { context, iterator in
        guard let context, USBDeviceWatcher.drain(iterator) else { return }
        Unmanaged<USBDeviceWatcher>.fromOpaque(context).takeUnretainedValue().onChange(.removed)
    }
}
