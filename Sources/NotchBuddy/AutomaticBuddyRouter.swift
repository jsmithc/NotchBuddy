import Foundation
import Network
import Observation

/// Selects a destination before submission. A submitted request is never replayed on another provider.
@MainActor @Observable
final class AutomaticBuddyRouter {
    enum Destination: Equatable { case crew, localOffline, localNoAccount, localUnavailable }
    static func destination(online: Bool, hasKey: Bool, reachable: Bool) -> Destination {
        if !online { return .localOffline }
        if !hasKey { return .localNoAccount }
        return reachable ? .crew : .localUnavailable
    }

    var status = "Checking connection…"
    private(set) var online = false
    private var monitor: NWPathMonitor?
    private var refreshTask: Task<Void, Never>?
    private var lastCheck: Date = .distantPast
    private var lastKey = ""
    private var reachable = false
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
        self.online = online
        pathGeneration += 1
        probeID = UUID()
        lastCheck = .distantPast
        probeTask?.cancel(); probeTask = nil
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
        request.setValue("NotchBuddy/1.6.2", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            return (response as? HTTPURLResponse)?.statusCode == 200 && !(json?["data"] as? [[String: Any]] ?? []).isEmpty
        } catch { return false }
    }

    func prepare(state: BuddyState) async {
        await prepare(prefs: state.prefs, configureLocal: { state.configureLocalDefaults() })
    }

    func prepare(prefs: BuddyPreferences, configureLocal: () -> Void = {}) async {
        guard prefs.automaticBuddyRouting else { status = "Manual provider"; return }
        let key = keyReader()
        let generation = pathGeneration
        if online && !key.isEmpty && (Date().timeIntervalSince(lastCheck) > 20 || key != lastKey) {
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
                await prepare(prefs: prefs, configureLocal: configureLocal); return
            }
            probeTask = nil
            reachable = result
            lastCheck = Date(); lastKey = key
        }
        guard !Task.isCancelled, prefs.automaticBuddyRouting else { return }
        switch Self.destination(online: online, hasKey: !key.isEmpty, reachable: reachable) {
        case .crew:
            if prefs.aiProvider != .lapisCrew { prefs.switchProvider(.lapisCrew) }
            prefs.aiEndpoint = AIProviderKind.lapisCrew.defaultEndpoint
            prefs.aiModel = "auto"
            status = "Online · Crew chooses for speed and reliability"
        case .localOffline:
            selectLocal(prefs, configureLocal: configureLocal, status: "Offline · Local Buddy")
        case .localNoAccount:
            selectLocal(prefs, configureLocal: configureLocal, status: "Local · Connect Lapis to use Crew online")
        case .localUnavailable:
            selectLocal(prefs, configureLocal: configureLocal, status: "Crew unavailable · Using Local")
        }
    }

    func noteCrewFailure() {
        probeID = UUID()
        probeTask?.cancel(); probeTask = nil
        reachable = false
        lastCheck = Date()
        status = "Crew interrupted · Local on the next message"
    }

    private func selectLocal(_ prefs: BuddyPreferences, configureLocal: () -> Void, status: String) {
        if prefs.aiProvider != .local { prefs.switchProvider(.local) }
        configureLocal()
        self.status = status
    }
}
