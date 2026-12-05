import AppKit
import ApplicationServices

/// Read-only, bounded inspection of button metadata. No chat text, window titles or audio are collected.
struct AccessibilityCallProvider {
    static var permitted: Bool { AXIsProcessTrusted() }
    static func requestPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
    static func read(pid: pid_t, definition: IntegrationDefinition, includePresence: Bool = true) -> CallStatus {
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.12)
        var windows: CFTypeRef?
        guard AXUIElementCopyAttributeValue(root, kAXWindowsAttribute as CFString, &windows) == .success,
              let list = windows as? [AXUIElement], !list.isEmpty else { return .unknown }
        let deadline = ProcessInfo.processInfo.systemUptime + 0.65
        return AccessibilityTreeScanner.read(windows:list,reader:AXControlReader(),definition:definition,
                                             includePresence:includePresence,hasTime:{ ProcessInfo.processInfo.systemUptime < deadline })
    }
}

private struct AXControlReader: ControlTreeReader {
    func structure(_ node: AXUIElement) -> ControlTreeStructure<AXUIElement>? {
        var raw: CFArray?
        let attributes = [kAXRoleAttribute,kAXChildrenAttribute] as CFArray
        guard AXUIElementCopyMultipleAttributeValues(node,attributes,AXCopyMultipleAttributeOptions(rawValue:0),&raw) == .success,
              let values = raw as? [Any], values.count == 2, let role = values[0] as? String else { return nil }
        if let children = values[1] as? [AXUIElement] { return ControlTreeStructure(role:role,children:children) }
        if CFGetTypeID(values[1] as CFTypeRef) == AXValueGetTypeID() {
            let value = unsafeBitCast(values[1] as CFTypeRef,to:AXValue.self)
            guard AXValueGetType(value) == .axError else { return nil }
            var error = AXError.success
            AXValueGetValue(value,.axError,&error)
            guard error == .attributeUnsupported || error == .noValue else { return nil }
        } else if !(values[1] is NSNull) { return nil }
        return ControlTreeStructure(role:role,children:[])
    }
    func metadata(_ node: AXUIElement) -> ObservedControl? {
        var raw: CFArray?
        let attributes = [kAXTitleAttribute,kAXDescriptionAttribute,kAXHelpAttribute,kAXValueAttribute] as CFArray
        guard AXUIElementCopyMultipleAttributeValues(node,attributes,AXCopyMultipleAttributeOptions(rawValue:0),&raw) == .success,
              let values = raw as? [Any], values.count == 4 else { return nil }
        return ObservedControl(labels:values[0...2].compactMap { $0 as? String }.map { String($0.prefix(256)) },pressed:ObservedControl.booleanValue(values[3]))
    }
}
