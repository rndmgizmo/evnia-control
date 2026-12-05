import AppKit

/// Main-thread coordinator. Slow or unresponsive apps never block the USB queue or the main thread.
final class IntegrationManager {
    private let defaults = UserDefaults.standard
    private let worker = DispatchQueue(label:"local.evniamac.integration-status",qos:.utility)
    private var timer: Timer?
    private var polling = false, stopped = false
    private var generation = 0
    private var debouncers: [String:StatusDebouncer] = [:]
    private var events: [String:IntegrationEvent] = [:]
    private var preview: (CallStatus,TimeInterval)?
    private var lastColor: StatusColor?
    private(set) var definitions: [IntegrationDefinition] = []
    private(set) var statuses: [String:CallStatus] = [:]
    private(set) var runningClients: [String:String] = [:]
    private(set) var enabled: Bool
    private(set) var presenceEnabled: Bool
    private(set) var enabledSources: Set<String>
    private(set) var hardwareMessage = ""
    private(set) var summary = "Statuslicht ausgeschaltet"
    private(set) var callColor: StatusColor
    private(set) var mutedColor: StatusColor
    private(set) var level: Int
    var onUpdate: (() -> Void)?
    var onLight: ((StatusColor?) -> Void)?

    init() {
        enabled = defaults.bool(forKey:"integrations.enabled")
        presenceEnabled = defaults.object(forKey:"integrations.presenceEnabled") as? Bool ?? true
        enabledSources = Set(defaults.stringArray(forKey:"integrations.sources") ?? ["teams","discord"])
        level = defaults.object(forKey:"integrations.level") as? Int ?? 35
        callColor = defaults.data(forKey:"integrations.callColor").flatMap { try? JSONDecoder().decode(StatusColor.self,from:$0) } ?? .call
        mutedColor = defaults.data(forKey:"integrations.mutedColor").flatMap { try? JSONDecoder().decode(StatusColor.self,from:$0) } ?? .muted
        if defaults.string(forKey:"integrations.eventKey") == nil { defaults.set(UUID().uuidString,forKey:"integrations.eventKey") }
        if let folder = Bundle.main.resourceURL?.appendingPathComponent("Integrations"),
           let urls = try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil) {
            definitions = urls.filter { $0.pathExtension == "json" }.compactMap { url in (try? Data(contentsOf:url)).flatMap { try? IntegrationDefinition.decode($0) } }
        }
        for data in defaults.array(forKey:"integrations.modules") as? [Data] ?? [] {
            if let definition = try? IntegrationDefinition.decode(data) {
                definitions.removeAll { $0.id == definition.id }; definitions.append(definition)
            }
        }
        definitions.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    func start() {
        stopped = false
        timer?.invalidate(); timer = nil
        updateTimer(); tick()
    }
    func stop() { stopped = true; generation += 1; timer?.invalidate(); timer = nil; preview = nil }
    func setEnabled(_ enabled: Bool) {
        self.enabled = enabled; defaults.set(enabled,forKey:"integrations.enabled")
        generation += 1; statuses = [:]; events = [:]; debouncers = [:]; preview = nil
        updateTimer(); render(force:true); tick()
    }
    func pauseForManualControl() { if enabled || preview != nil { setEnabled(false) } }
    func setPresenceEnabled(_ enabled: Bool) {
        presenceEnabled = enabled; defaults.set(enabled,forKey:"integrations.presenceEnabled")
        generation += 1
        for definition in definitions where definition.kind == .accessibility {
            statuses[definition.id] = nil; debouncers[definition.id] = nil
        }
        render(); tick()
    }
    func setSource(_ id: String, enabled: Bool) {
        if enabled { enabledSources.insert(id) } else { enabledSources.remove(id) }
        defaults.set(Array(enabledSources),forKey:"integrations.sources")
        generation += 1; statuses[id] = nil; events[id] = nil; debouncers[id] = nil
        render(); tick()
    }
    func configure(call: StatusColor, muted: StatusColor, level: Int) {
        callColor = call; mutedColor = muted; self.level = min(100,max(1,level))
        defaults.set(try? JSONEncoder().encode(call),forKey:"integrations.callColor")
        defaults.set(try? JSONEncoder().encode(muted),forKey:"integrations.mutedColor")
        defaults.set(self.level,forKey:"integrations.level"); render(force:true)
    }
    func test(_ status: CallStatus) { preview = (status,ProcessInfo.processInfo.systemUptime + 5); updateTimer(); render(force:true) }
    func endTest() { preview = nil; updateTimer(); render(force:true) }
    func refreshOutput() { render(force:true) }
    func reportHardware(_ message: String) { hardwareMessage = message; onUpdate?() }
    func importModule(_ data: Data) throws {
        let definition = try IntegrationDefinition.decode(data)
        guard definitions.count < 24 || definitions.contains(where: { $0.id == definition.id }) else { throw EvniaError.invalid("Höchstens 24 Module sind möglich.") }
        var modules = (defaults.array(forKey:"integrations.modules") as? [Data] ?? []).filter { (try? IntegrationDefinition.decode($0).id) != definition.id }
        modules.append(data); defaults.set(modules,forKey:"integrations.modules")
        definitions.removeAll { $0.id == definition.id }; definitions.append(definition)
        definitions.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        setSource(definition.id,enabled:false)
    }
    func receive(_ url: URL) {
        do {
            let event = try IntegrationEvent.parse(url,key:defaults.string(forKey:"integrations.eventKey") ?? "",definitions:definitions,now:ProcessInfo.processInfo.systemUptime)
            guard enabled, enabledSources.contains(event.source) else { throw EvniaError.invalid("Die Integration und ihre Ereignisquelle müssen zuerst aktiviert werden.") }
            events[event.source] = event; statuses[event.source] = event.status; render()
        } catch { reportHardware(String(describing:error)) }
    }
    func exampleURL(source: String) -> URL? {
        var c = URLComponents(); c.scheme = "evnia-control"; c.host = "status"
        c.queryItems = [URLQueryItem(name:"source",value:source),URLQueryItem(name:"state",value:"inCall"),
                        URLQueryItem(name:"ttl",value:"15"),URLQueryItem(name:"key",value:defaults.string(forKey:"integrations.eventKey"))]
        return c.url
    }
    private func updateTimer() {
        if !stopped && (enabled || preview != nil) {
            if timer == nil { timer = Timer.scheduledTimer(withTimeInterval:1,repeats:true) { [weak self] _ in self?.tick() } }
        } else { timer?.invalidate(); timer = nil }
    }
    private func tick() {
        guard !stopped else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let preview, preview.1 <= now { self.preview = nil; updateTimer() }
        for (id,event) in events where event.expires <= now { events[id] = nil; statuses[id] = .unknown }
        render()
        guard enabled, !polling else { return }
        let modules = definitions.filter { enabledSources.contains($0.id) && $0.kind == .accessibility }
        let apps = NSWorkspace.shared.runningApplications
        for definition in modules {
            let identifiers = Set(apps.compactMap(\.bundleIdentifier))
            runningClients[definition.id] = definition.clients?.filter { client in client.bundleIdentifiers.contains { identifiers.contains($0) } }.map(\.name).joined(separator:" + ")
        }
        let targets = modules.map { definition in (definition,apps.filter { definition.bundleIdentifiers.contains($0.bundleIdentifier ?? "") }.map(\.processIdentifier)) }
        let permitted = AccessibilityCallProvider.permitted, revision = generation, includePresence = presenceEnabled
        polling = true
        worker.async {
            var fresh: [String:CallStatus] = [:]
            for (definition,pids) in targets {
                if pids.isEmpty { fresh[definition.id] = .notRunning; continue }
                guard permitted else { fresh[definition.id] = .permissionRequired; continue }
                let states = pids.map { AccessibilityCallProvider.read(pid:$0,definition:definition,includePresence:includePresence) }
                fresh[definition.id] = StatusResolver.combinedClients(states)
            }
            let results = fresh
            DispatchQueue.main.async {
                self.polling = false
                guard !self.stopped, revision == self.generation, self.enabled else { return }
                for (id,state) in results {
                    var debounce = self.debouncers[id] ?? StatusDebouncer()
                    self.statuses[id] = debounce.observe(state); self.debouncers[id] = debounce
                }
                self.render()
            }
        }
    }
    private func render(force: Bool = false) {
        let active = preview?.0 ?? (enabled ? StatusResolver.active(statuses.filter { enabledSources.contains($0.key) }) : nil)
        let color: StatusColor?
        if active == .inCall { color = callColor.dimmed(level) }
        else if active == .muted { color = mutedColor.dimmed(level) }
        else { color = active.flatMap { StatusColor.presence($0)?.dimmed(level) } }
        if preview != nil { summary = "Lichttest · endet nach 5 Sekunden" }
        else if !enabled { summary = "Statuslicht ausgeschaltet" }
        else if let active { summary = active.title }
        else if statuses.values.contains(.permissionRequired) { summary = "Statuslicht wartet auf Bedienungshilfen-Freigabe" }
        else { summary = "Statuslicht bereit · kein aktiver Status" }
        if force || color != lastColor { lastColor = color; onLight?(color) }
        onUpdate?()
    }
}
