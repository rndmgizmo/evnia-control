import Foundation

struct ControlTreeStructure<Node> {
    let role: String
    let children: [Node]
}
protocol ControlTreeReader {
    associatedtype Node
    func structure(_ node: Node) -> ControlTreeStructure<Node>?
    func metadata(_ node: Node) -> ObservedControl?
}

/// Window-scoped traversal shared by the real AX reader and offline compatibility fixtures.
/// Never combine a microphone control in a different window with a leave-call button.
struct AccessibilityTreeScanner {
    static func read<R: ControlTreeReader>(windows: [R.Node], reader: R, definition: IntegrationDefinition,
                                          includePresence: Bool = true, maximumNodes: Int = 1800,
                                          hasTime: () -> Bool = { true }) -> CallStatus {
        guard !windows.isEmpty else { return .unknown }
        var count = 0
        var states: [CallStatus] = []
        var presenceControls: [ObservedControl] = []
        for window in windows {
            var stack = [(window,0,false)]
            var controls: [ObservedControl] = []
            var complete = true
            while let (node,depth,parentMenu) = stack.popLast() {
                guard count < maximumNodes, hasTime() else { complete = false; break }
                count += 1
                guard let structure = reader.structure(node) else { complete = false; continue }
                let role = structure.role
                var ownMenu = parentMenu
                if includePresence, role == "AXMenu", let rules = definition.presenceRules {
                    if let metadata = reader.metadata(node) {
                        ownMenu = parentMenu || metadata.labels.contains { label in
                            rules.profileMenuNames.contains { CallMatcher.normalized($0) == CallMatcher.normalized(label) }
                        }
                    } else { complete = false }
                }
                if ["AXButton","AXCheckBox","AXSwitch","AXToggleButton","AXMenuButton","AXPopUpButton"].contains(role) || (ownMenu && role == "AXMenuItem") {
                    if let metadata = reader.metadata(node) {
                        controls.append(ObservedControl(labels:metadata.labels,pressed:metadata.pressed,isOwnProfileMenu:ownMenu))
                    } else { complete = false }
                }
                if !structure.children.isEmpty {
                    if depth < 35 { stack.append(contentsOf:structure.children.reversed().map { ($0,depth+1,ownMenu) }) }
                    else { complete = false }
                }
            }
            states.append(CallMatcher.status(controls:controls,definition:definition,complete:complete))
            presenceControls.append(contentsOf:controls)
        }
        let call = StatusResolver.combinedClients(states)
        guard call == .idle, includePresence, let rules = definition.presenceRules else { return call }
        return PresenceMatcher.status(controls:presenceControls,rules:rules)
    }
}
