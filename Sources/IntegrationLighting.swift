import Foundation

protocol IntegrationLightTransport: AnyObject {
    func snapshotLighting() throws -> LightingSnapshot
    func setColor(red: UInt8, green: UInt8, blue: UInt8) throws
    func readLEDFrame() throws -> [UInt8]
    func restoreLighting(_ snapshot: LightingSnapshot) throws
}
extension Monitor: IntegrationLightTransport {}

/// The caller serializes this with manual monitor operations on the USB queue.
final class IntegrationLighting {
    private let monitor: IntegrationLightTransport
    private var previous: LightingSnapshot?
    var isActive: Bool { previous != nil }
    init(monitor: IntegrationLightTransport) { self.monitor = monitor }
    func apply(_ color: StatusColor?) throws {
        guard let color else { try restore(); return }
        if previous == nil { previous = try monitor.snapshotLighting() }
        do {
            try monitor.setColor(red:color.red,green:color.green,blue:color.blue)
            guard try monitor.readLEDFrame() == color.frame else { throw EvniaError.invalid("Statusfarbe konnte nicht durch Rücklesen bestätigt werden.") }
        } catch {
            try? restore()
            throw error
        }
    }
    func restore() throws {
        if let previous { try monitor.restoreLighting(previous); self.previous = nil }
    }
    func discard() { previous = nil }
}
