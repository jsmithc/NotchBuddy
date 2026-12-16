import Foundation
import Network
import Observation

/// Measured time-to-first-token per model (exponential moving average), persisted so the
/// automatic router keeps choosing the fastest model that has actually been fast for this user.
enum ModelLatencyStore {
    private static let key = "nb.ttftEMA"
    static func id(source: String, model: String) -> String { "\(source)|\(model)" }
    static var all: [String: Double] {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: Double]) ?? [:]
    }
    static func record(source: String, model: String, seconds: Double) {
        guard seconds > 0, !model.isEmpty, model != "auto" else { return }
        var map = all
        let k = id(source: source, model: model)
        let clamped = min(seconds, 30)
        map[k] = map[k].map { $0 * 0.6 + clamped * 0.4 } ?? clamped
        UserDefaults.standard.set(map, forKey: key)
    }
}

/// Selects a destination before submission. A submitted request is never replayed on another provider.
/// Order: Crew API → Lapis API (Lapis Desktop models) → Local.
@MainActor @Observable
final class AutomaticBuddyRouter {
    enum Destination: Equatable { case crew, lapis, localOffline, localNoAccount, localUnavailable }
    static func destination(online: Bool, hasKey: Bool, reachable: Bool) -> Destination {
        if !online { return .localOffline }
        if !hasKey { return .localNoAccount }
        return reachable ? .crew : .localUnavailable
    }

    /// Full three-tier decision. `lapisModels` are the Lapis Desktop models currently listed in the catalog.
    static func route(online: Bool, hasKey: Bool, crewReachable: Bool, lapisModels: [DiscoveredModel], lapisBlocked: Bool) -> Destination {
        if !online { return .localOffline }
        if !hasKey { return .localNoAccount }
        if crewReachable { return .crew }
        if !lapisBlocked, !usableLapisModels(lapisModels).isEmpty { return .lapis }
        return .localUnavailable
    }

    static func usableLapisModels(_ models: [DiscoveredModel]) -> [DiscoveredModel] {
        models.filter { m in
            guard m.source == AIProviderKind.lapis.rawValue else { return false }
            let r = (m.readiness ?? "").lowercased()
            return !["offline", "unavailable", "down", "error"].contains(r)
        }
    }

    /// Fastest-first Lapis Desktop model: measured TTFT wins; otherwise Ornith 1.5 9B, then GPT-OSS 20B.
    static func selectLapisModel(from models: [DiscoveredModel], latency: [String: Double] = ModelLatencyStore.all) -> String? {
        let usable = usableLapisModels(models)
        guard !usable.isEmpty else { return nil }
        let measured = usable.compactMap { m -> (String, Double)? in
            latency[ModelLatencyStore.id(source: m.source, model: m.name)].map { (m.name, $0) }
        }
        if let fastest = measured.min(by: { $0.1 < $1.1 }) { return fastest.0 }
        return (usable.first { $0.name.lowercased().contains("ornith-1.5-9b") }
            ?? usable.first { $0.name.lowercased().contains("gpt-oss-20b") }
            ?? usable.first)?.name
    }

    /// Picks a fast, reliable non-senior Crew model (junior preferred, then good apprentice; never senior in Auto).
    /// Models with a measured time-to-first-token are ranked by it.
    static func selectAutoCrewModel(from models: [DiscoveredModel], latency: [String: Double] = ModelLatencyStore.all) -> String {
        let crewModels = models.filter { $0.source == AIProviderKind.lapisCrew.rawValue }
        let eligible = crewModels.filter { model in
            let s = (model.seniority ?? "").lowercased()
            return s != "senior"
        }
        guard !eligible.isEmpty else { return "auto" }

        let ranked = eligible.sorted { a, b in
            scoreAutoModel(a, latency: latency) > scoreAutoModel(b, latency: latency)
        }
        return ranked.first?.name ?? "auto"
    }

    private static func scoreAutoModel(_ model: DiscoveredModel, latency: [String: Double] = [:]) -> Int {
        var score = 0
        // Measured speed dominates: 0s → +120, 4s → 0. Unmeasured models get a neutral +45 so they still get tried.
        if let t = latency[ModelLatencyStore.id(source: model.source, model: model.name)] {
            score += Int(max(0, 4 - t) * 30)
        } else {
            score += 45
        }
        let seniority = (model.seniority ?? "").lowercased()
        if seniority == "junior" { score += 50 }
        else if seniority == "apprentice" { score += 30 }
        else { score += 15 }

        let readiness = (model.readiness ?? "").lowercased()
        if readiness == "ready" || readiness == "healthy" || readiness == "verified" || readiness.isEmpty {
            score += 40
        } else if readiness == "configured_unverified" {
            score += 5
        }

        let name = model.name.lowercased()
        if name.contains("flash") || name.contains("lightning") || name.contains("turbo") || name.contains("mini") || name.contains("fast") {
            score += 18
        }
        if name.contains("nemotron") || name.contains("deepseek") || name.contains("qwen") || name.contains("mimo") || name.contains("gemini") || name.contains("glm") {
            score += 12
        }
        if name.contains("preview") || name.contains("experimental") {
            score -= 6
        }
        return score
    }

    var status = "Checking connection…"
    private(set) var online = true
    private var hasExplicitPathState = false
    private var monitor: NWPathMonitor?
    private var refreshTask: Task<Void, Never>?
    private var lastCheck: Date = .distantPast
    private var lastKey = ""
    private var reachable = false
    private var lapisBlockedUntil: Date = .distantPast
    private var pathGeneration = 0
    private var probeTask: Task<Bool, Never>?
    private var probeKey = ""
    private var probeID = UUID()
    private let keyReader: @MainActor () -> String
    private let availability: @Sendable (String) async -> Bool

    init(keyReader: @escaping @MainActor () -> String = { CredentialStore.read("Lapis") ?? "" },
         availability: @escaping @Sendable (String) async -> Bool = AutomaticBuddyRouter.checkAvailability) {
        self.keyReader = keyReader
        self.availability = availability
    }

    func updateConnection(online: Bool) {
        self.hasExplicitPathState = true
        self.online = online
        pathGeneration += 1
        probeID = UUID()
        lastCheck = .distantPast
        probeTask?.cancel(); probeTask = nil
    }

    func resetProbeCache() {
        lastCheck = .distantPast
        probeID = UUID()
        probeTask?.cancel(); probeTask = nil
    }

    func noteCrewCatalogReachable(state: BuddyState) {
        let key = keyReader()
        guard !key.isEmpty else { return }
        reachable = true
        online = true
        lastCheck = Date()
        lastKey = key
        if state.prefs.automaticBuddyRouting {
            applyCrewSelection(prefs: state.prefs, catalog: state.modelScanner.discoveredModels)
        }
    }

    func start(state: BuddyState) {
        let monitor = NWPathMonitor()
        self.monitor = monitor
        monitor.pathUpdateHandler = { [weak self, weak state] path in
            let connected = path.status == .satisfied
            Task { @MainActor in
                guard let self, let state else { return }
                self.updateConnection(online: connected)
                self.refreshTask?.cancel()
                self.refreshTask = Task { await self.prepare(state: state) }
            }
        }
        monitor.start(queue: DispatchQueue(label: "local.notchbuddy.connection"))
    }

    func stop() {
        monitor?.cancel(); monitor = nil
        refreshTask?.cancel(); refreshTask = nil
        probeTask?.cancel(); probeTask = nil
        lastKey = ""
    }

    nonisolated static func checkAvailability(key: String) async -> Bool {
        var request = URLRequest(url: URL(string: "https://lapis.im/api/crew/v1/models")!)
        request.timeoutInterval = 4
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("NotchBuddy/1.8", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            return (response as? HTTPURLResponse)?.statusCode == 200 && !(json?["data"] as? [[String: Any]] ?? []).isEmpty
        } catch { return false }
    }

    func prepare(state: BuddyState) async {
        await prepare(
            prefs: state.prefs,
            crewCatalog: state.modelScanner.discoveredModels,
            configureLocal: { state.configureLocalDefaults() }
        )
    }

    func prepare(prefs: BuddyPreferences, crewCatalog: [DiscoveredModel] = [], configureLocal: () -> Void = {}) async {
        guard prefs.automaticBuddyRouting else { status = "Manual provider"; return }
        let key = keyReader()
        let generation = pathGeneration
        let effectiveOnline = hasExplicitPathState ? online : true
        if effectiveOnline && !key.isEmpty && (Date().timeIntervalSince(lastCheck) > 20 || key != lastKey) {
            status = "Checking Crew availability…"
            if let _ = probeTask, key != probeKey { probeTask?.cancel(); probeTask = nil }
            if probeTask == nil {
                let check = availability
                probeID = UUID(); probeKey = key
                probeTask = Task { await check(key) }
            }
            let currentProbe = probeID
            guard let task = probeTask else { return }
            let result = await task.value
            guard !Task.isCancelled, prefs.automaticBuddyRouting else { return }
            if generation != pathGeneration || keyReader() != key || currentProbe != probeID {
                await prepare(prefs: prefs, crewCatalog: crewCatalog, configureLocal: configureLocal); return
            }
            probeTask = nil
            reachable = result
            lastCheck = Date(); lastKey = key
        }
        guard !Task.isCancelled, prefs.automaticBuddyRouting else { return }
        applyDecision(prefs: prefs, catalog: crewCatalog, key: key, online: effectiveOnline, configureLocal: configureLocal)
    }

    /// Applies the Crew → Lapis API → Local decision from the router's current knowledge. No network.
    private func applyDecision(prefs: BuddyPreferences, catalog: [DiscoveredModel], key: String, online effectiveOnline: Bool, configureLocal: () -> Void) {
        let lapisModels = catalog.filter { $0.source == AIProviderKind.lapis.rawValue }
        switch Self.route(online: effectiveOnline, hasKey: !key.isEmpty, crewReachable: reachable,
                          lapisModels: lapisModels, lapisBlocked: Date() < lapisBlockedUntil) {
        case .crew:
            applyCrewSelection(prefs: prefs, catalog: catalog)
        case .lapis:
            applyLapisSelection(prefs: prefs, catalog: catalog)
        case .localOffline:
            selectLocal(prefs, configureLocal: configureLocal, status: "Offline · Local Buddy")
        case .localNoAccount:
            selectLocal(prefs, configureLocal: configureLocal, status: "Local · Connect Lapis to use Crew online")
        case .localUnavailable:
            selectLocal(prefs, configureLocal: configureLocal, status: "Crew & Lapis API unavailable · Using Local")
        }
    }

    /// Send-path entry point: never waits on the network when the router already knows where to go.
    /// Cached state is applied instantly and revalidated in the background; only a cold start waits,
    /// and then for at most 1.5 s.
    func prepareForSend(state: BuddyState) async {
        let prefs = state.prefs
        guard prefs.automaticBuddyRouting else { return }
        let key = keyReader()
        let age = Date().timeIntervalSince(lastCheck)
        let known = key == lastKey && lastCheck != .distantPast
        if !online || key.isEmpty || known {
            applyDecision(prefs: prefs, catalog: state.modelScanner.discoveredModels, key: key,
                          online: hasExplicitPathState ? online : true, configureLocal: { state.configureLocalDefaults() })
            if online, !key.isEmpty, age > 20 {
                refreshTask?.cancel()
                refreshTask = Task { await self.prepare(state: state) }
            }
            return
        }
        // Cold start: the launch catalog fetch usually already answered; otherwise give the probe 1.5 s.
        let probe = Task { await self.prepare(state: state) }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await probe.value }
            group.addTask { try? await Task.sleep(for: .milliseconds(1500)) }
            await group.next()
            group.cancelAll()
        }
        if !reachable, state.modelScanner.discoveredModels.contains(where: { $0.source == AIProviderKind.lapisCrew.rawValue }) {
            reachable = true // a Crew catalog is already loaded; take the fast path rather than guess offline
        }
        applyDecision(prefs: prefs, catalog: state.modelScanner.discoveredModels, key: key,
                      online: hasExplicitPathState ? online : true, configureLocal: { state.configureLocalDefaults() })
    }

    /// Warms DNS/TLS to lapis.im and refreshes reachability so the next send starts streaming immediately.
    func warmUp(state: BuddyState) {
        guard state.prefs.automaticBuddyRouting, online, !keyReader().isEmpty else { return }
        guard Date().timeIntervalSince(lastCheck) > 20 else { return }
        refreshTask?.cancel()
        refreshTask = Task { await self.prepare(state: state) }
    }

    func noteFirstToken(provider: AIProviderKind, model: String, seconds: Double) {
        guard provider == .lapisCrew || provider == .lapis else { return }
        ModelLatencyStore.record(source: provider.rawValue, model: model, seconds: seconds)
    }

    private func applyLapisSelection(prefs: BuddyPreferences, catalog: [DiscoveredModel]) {
        if prefs.aiProvider != .lapis { prefs.switchProvider(.lapis) }
        guard let chosen = Self.selectLapisModel(from: catalog.filter { $0.source == AIProviderKind.lapis.rawValue }) else { return }
        prefs.aiModel = chosen
        status = "Crew unavailable · Lapis API → \(chosen)"
    }

    private func applyCrewSelection(prefs: BuddyPreferences, catalog: [DiscoveredModel]) {
        if prefs.aiProvider != .lapisCrew { prefs.switchProvider(.lapisCrew) }
        prefs.aiEndpoint = AIProviderKind.lapisCrew.defaultEndpoint
        let chosen = Self.selectAutoCrewModel(from: catalog)
        prefs.aiModel = chosen
        if chosen == "auto" {
            status = "Online · Crew Auto (junior / apprentice)"
        } else {
            let tier = catalog.first(where: { $0.name == chosen })?.seniority ?? "junior"
            status = "Online · Crew Auto → \(chosen) (\(tier))"
        }
    }

    func noteCrewFailure() {
        probeID = UUID()
        probeTask?.cancel(); probeTask = nil
        reachable = false
        lastCheck = Date()
        status = "Crew interrupted · Lapis API or Local on the next message"
    }

    /// Lapis Desktop is a single machine; if a request to it fails, skip it for 90 s and fall to Local.
    func noteLapisFailure() {
        lapisBlockedUntil = Date().addingTimeInterval(90)
        status = "Lapis API interrupted · Local on the next message"
    }

    private func selectLocal(_ prefs: BuddyPreferences, configureLocal: () -> Void, status: String) {
        if prefs.aiProvider != .local { prefs.switchProvider(.local) }
        configureLocal()
        self.status = status
    }
}
