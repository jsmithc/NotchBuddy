import AppKit
import Foundation
import Observation

enum ExternalCodingAgent: String, CaseIterable, Codable, Identifiable, Sendable {
    case antigravity = "Antigravity"
    case codex = "Codex"
    case freebuff = "Freebuff"
    case claudeCode = "Claude Code"
    case opencode = "OpenCode"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .antigravity: return "sparkles"
        case .codex: return "terminal.fill"
        case .freebuff: return "bolt.fill"
        case .claudeCode: return "chevron.left.forwardslash.chevron.right"
        case .opencode: return "cpu.fill"
        }
    }

    var tintName: String {
        switch self {
        case .antigravity: return "purple"
        case .codex: return "cyan"
        case .freebuff: return "orange"
        case .claudeCode: return "orange"
        case .opencode: return "green"
        }
    }

    var appNames: [String] {
        switch self {
        case .antigravity: return ["Antigravity"]
        case .codex: return ["Codex", "ChatGPT"]
        case .freebuff: return ["Freebuff"]
        case .claudeCode: return ["Claude", "Terminal", "Ghostty", "iTerm2"]
        case .opencode: return ["OpenCode", "Terminal", "Ghostty"]
        }
    }

    /// Codex and Claude Code write explicit start/finish records, so "finished" can be exact.
    /// The others expose no such record, so we can only estimate (and say so).
    var hasReliableFinishSignal: Bool { self == .codex || self == .claudeCode }

    /// Only used for agents without a reliable signal. Never includes constantly-touched databases.
    var estimatedActivityPaths: [String] {
        let home = NSHomeDirectory()
        switch self {
        case .antigravity: return ["\(home)/.gemini/antigravity/brain"]
        case .freebuff: return ["\(home)/.freebuff/worktrees"]
        case .opencode: return ["\(home)/.local/share/opencode/storage", "\(home)/.opencode/sessions"]
        case .codex, .claudeCode: return []
        }
    }
}

struct AgentActivityStatus: Identifiable, Equatable {
    let agent: ExternalCodingAgent
    var isAppRunning: Bool = false
    var isWorking: Bool = false
    var lastActivityAt: Date?
    var statusText: String = "Idle"
    var detail: String?
    var id: String { agent.rawValue }
}

// MARK: - Scan models (value types, safe to produce off the main actor)

struct AgentFinishEvent: Sendable, Equatable {
    enum Outcome: Sendable, Equatable { case finished, stopped }
    let agent: ExternalCodingAgent
    let key: String
    let outcome: Outcome
    let date: Date
    let durationSeconds: Double
    let project: String
    let detail: String?
}

struct AgentScanResult: Sendable {
    let agent: ExternalCodingAgent
    var isAppRunning: Bool
    var working: Bool
    var detail: String?
    var lastActivity: Date?
    var events: [AgentFinishEvent]
}

struct CodexLifecycle: Sendable, Equatable {
    enum Kind: Sendable, Equatable { case started, complete, aborted }
    let kind: Kind
    let turnID: String
    let date: Date
    let durationMs: Double?
    let error: String?
    let lastMessage: String?
    let abortReason: String?
}

struct CodexGoal: Sendable, Equatable {
    let goalID: String
    let status: String
    let updatedAt: Date
    let timeUsedSeconds: Double
}

/// Estimates "finished" for apps that give us no real signal. Deliberately slow to conclude:
/// a model pausing to think for tens of seconds must never look like completion.
struct QuietRunEstimator: Sendable, Equatable {
    enum Outcome: Equatable { case none, quiet(runSeconds: TimeInterval) }
    static let quietSeconds: TimeInterval = 120
    static let activeWindow: TimeInterval = 25

    private(set) var runStart: Date?
    private(set) var lastActive: Date?
    var isWorking: Bool { runStart != nil }

    mutating func update(active: Bool, now: Date) -> Outcome {
        if active {
            if runStart == nil { runStart = now }
            lastActive = now
            return .none
        }
        guard let start = runStart, let last = lastActive else { return .none }
        if now.timeIntervalSince(last) >= Self.quietSeconds {
            runStart = nil
            lastActive = nil
            return .quiet(runSeconds: last.timeIntervalSince(start))
        }
        return .none
    }
}

/// Lock-protected scan cache so repeated polls only re-read files that actually changed.
final class AgentScanCache: @unchecked Sendable {
    struct FileKey: Equatable { let size: UInt64; let mtime: Date }
    private let lock = NSLock()
    private var codexFiles: [URL] = []
    private var codexFilesAt = Date.distantPast
    private var claudeFiles: [URL] = []
    private var claudeFilesAt = Date.distantPast
    private var codexMeta: [String: (isSubagent: Bool, project: String)] = [:]
    private var codexLifecycle: [String: (key: FileKey, value: CodexLifecycle?)] = [:]
    private var claudeResult: [String: (key: FileKey, working: Bool, event: AgentFinishEvent?)] = [:]
    private var goalsKey = ""
    private var goalsAt = Date.distantPast
    private var goals: [String: CodexGoal] = [:]
    private var activity: [String: (value: Date?, at: Date)] = [:]

    func goals(key: String, now: Date, refresh: () -> [String: CodexGoal]) -> [String: CodexGoal] {
        guard !key.isEmpty else { return [:] }
        lock.lock()
        if key == goalsKey && now.timeIntervalSince(goalsAt) < 30 {
            let cached = goals
            lock.unlock()
            return cached
        }
        lock.unlock()
        let fresh = refresh()
        lock.lock()
        goals = fresh
        goalsKey = key
        goalsAt = now
        lock.unlock()
        return fresh
    }

    func activity(paths: [String], now: Date, refresh: () -> Date?) -> Date? {
        let key = paths.joined(separator: "|")
        lock.lock()
        if let entry = activity[key], now.timeIntervalSince(entry.at) < 10 {
            let cached = entry.value
            lock.unlock()
            return cached
        }
        lock.unlock()
        let fresh = refresh()
        lock.lock()
        activity[key] = (fresh, now)
        lock.unlock()
        return fresh
    }

    func files(codex: Bool, now: Date, refresh: () -> [URL]) -> [URL] {
        lock.lock(); defer { lock.unlock() }
        if codex {
            if now.timeIntervalSince(codexFilesAt) > 20 { codexFiles = refresh(); codexFilesAt = now }
            return codexFiles
        }
        if now.timeIntervalSince(claudeFilesAt) > 20 { claudeFiles = refresh(); claudeFilesAt = now }
        return claudeFiles
    }
    func meta(_ path: String) -> (isSubagent: Bool, project: String)? { lock.lock(); defer { lock.unlock() }; return codexMeta[path] }
    func setMeta(_ path: String, _ value: (isSubagent: Bool, project: String)) { lock.lock(); codexMeta[path] = value; lock.unlock() }
    func lifecycle(_ path: String) -> (key: FileKey, value: CodexLifecycle?)? { lock.lock(); defer { lock.unlock() }; return codexLifecycle[path] }
    func setLifecycle(_ path: String, _ key: FileKey, _ value: CodexLifecycle?) { lock.lock(); codexLifecycle[path] = (key, value); lock.unlock() }
    func claude(_ path: String) -> (key: FileKey, working: Bool, event: AgentFinishEvent?)? { lock.lock(); defer { lock.unlock() }; return claudeResult[path] }
    func setClaude(_ path: String, _ key: FileKey, _ working: Bool, _ event: AgentFinishEvent?) { lock.lock(); claudeResult[path] = (key, working, event); lock.unlock() }
}

/// Monitors external coding agents. "Finished" is only announced when the agent itself says a
/// turn ended (Codex `task_complete`, Claude Code `end_turn`) and nothing is continuing it
/// (e.g. an active Codex goal). Apps without such a signal get clearly-labelled estimates, off by default.
@MainActor
@Observable
final class CodingAgentMonitor {
    var enabled: Bool = UserDefaults.standard.object(forKey: "nb.agentMonitorEnabled") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "nb.agentMonitorEnabled")
            if enabled { startMonitoring() } else { stop() }
        }
    }
    /// Master switch for every agent pill (finish, stopped, hook events).
    var notifyOnFinish: Bool = UserDefaults.standard.object(forKey: "nb.agentNotifyFinish") as? Bool ?? true {
        didSet { UserDefaults.standard.set(notifyOnFinish, forKey: "nb.agentNotifyFinish") }
    }
    /// Ignore finishes of runs shorter than this.
    var notifyMinSeconds: Int = UserDefaults.standard.object(forKey: "nb.agentNotifyMinSeconds") as? Int ?? 30 {
        didSet { UserDefaults.standard.set(notifyMinSeconds, forKey: "nb.agentNotifyMinSeconds") }
    }
    var notifiedAgents: [String] = UserDefaults.standard.stringArray(forKey: "nb.agentNotifyAgents") ?? ["Codex", "Claude Code"] {
        didSet { UserDefaults.standard.set(notifiedAgents, forKey: "nb.agentNotifyAgents") }
    }

    var statuses: [AgentActivityStatus] = ExternalCodingAgent.allCases.map { AgentActivityStatus(agent: $0) }
    var activeWorkingAgent: AgentActivityStatus? { statuses.first(where: \.isWorking) }
    var onAgentEventPill: (@MainActor (String, String?, String, String, URL?) -> Void)?

    static let settleSeconds: TimeInterval = 12
    static let freshnessSeconds: TimeInterval = 180

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var isScanning = false
    @ObservationIgnored private var seeded = false
    @ObservationIgnored private var seenKeys = Set<String>()
    @ObservationIgnored private var estimators: [ExternalCodingAgent: QuietRunEstimator] = [:]
    @ObservationIgnored private var hookWorkingSince: [ExternalCodingAgent: Date] = [:]
    @ObservationIgnored private let cache = AgentScanCache()

    init() {
        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return }
        if enabled { startMonitoring() }
    }

    func isNotifying(_ agent: ExternalCodingAgent) -> Bool { notifiedAgents.contains(agent.rawValue) }

    func setNotifying(_ agent: ExternalCodingAgent, _ on: Bool) {
        var set = Set(notifiedAgents)
        if on { set.insert(agent.rawValue) } else { set.remove(agent.rawValue) }
        notifiedAgents = ExternalCodingAgent.allCases.map(\.rawValue).filter(set.contains)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        seeded = false
    }

    func startMonitoring() {
        guard timer == nil else { return }
        seeded = false
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    func focusApp(for agent: ExternalCodingAgent) {
        let running = NSWorkspace.shared.runningApplications
        for name in agent.appNames {
            if let app = running.first(where: { ($0.localizedName ?? "").localizedCaseInsensitiveContains(name) }) {
                app.activate(options: [.activateAllWindows])
                return
            }
        }
        for name in agent.appNames {
            let appURL = URL(fileURLWithPath: "/Applications/\(name).app")
            if FileManager.default.fileExists(atPath: appURL.path) {
                NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
                return
            }
        }
    }

    private func focusURL(_ agent: ExternalCodingAgent) -> URL? {
        URL(string: "notchbuddy://focus-agent?tool=\(agent.rawValue.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")")
    }

    /// Shows a sample pill regardless of the notification settings (used by the Test button).
    func showTestPill() {
        onAgentEventPill?("Codex finished", "NotchBuddy · took 4m 12s", "checkmark.circle.fill", "green", focusURL(.codex))
    }

    /// Explicit `notchbuddy://agent?tool=codex&state=running|waiting|done|error&title=...` hooks.
    func handleHookEvent(toolRaw: String, stateRaw: String, title: String?, repo: String?) {
        let lower = toolRaw.lowercased()
        let agent: ExternalCodingAgent = {
            if lower.contains("anti") { return .antigravity }
            if lower.contains("codex") { return .codex }
            if lower.contains("freebuff") { return .freebuff }
            if lower.contains("claude") { return .claudeCode }
            return .opencode
        }()
        let state = stateRaw.lowercased()
        let label = title?.isEmpty == false ? title! : "\(agent.rawValue) \(state.capitalized)"
        let sub = repo?.isEmpty == false ? repo : nil

        if let idx = statuses.firstIndex(where: { $0.agent == agent }) {
            let working = (state == "running" || state == "working")
            statuses[idx].isAppRunning = true
            statuses[idx].isWorking = working
            statuses[idx].lastActivityAt = Date()
            statuses[idx].statusText = working ? "Working (hook)" : label
            hookWorkingSince[agent] = working ? Date() : nil
        }

        guard notifyOnFinish else { return }
        let url = focusURL(agent)
        switch state {
        case "waiting", "approval", "input":
            onAgentEventPill?(label, sub ?? "Waiting for your approval", "hand.raised.fill", "orange", url)
        case "done", "finished", "complete":
            onAgentEventPill?(label, sub ?? "\(agent.rawValue) finished", "checkmark.circle.fill", "green", url)
        case "error", "failed":
            onAgentEventPill?(label, sub ?? "\(agent.rawValue) hit an error", "exclamationmark.triangle.fill", "red", url)
        default:
            break
        }
    }

    // MARK: - Polling

    private func poll() {
        guard enabled, !isScanning else { return }
        isScanning = true
        let runningNames = Set(NSWorkspace.shared.runningApplications.compactMap { $0.localizedName?.lowercased() })
        let cache = self.cache
        Task.detached(priority: .utility) {
            let now = Date()
            let results = Self.scanAll(now: now, runningNames: runningNames, cache: cache)
            await MainActor.run { [weak self] in
                self?.apply(results, now: now)
                self?.isScanning = false
            }
        }
    }

    private func apply(_ results: [AgentScanResult], now: Date) {
        for r in results {
            guard let idx = statuses.firstIndex(where: { $0.agent == r.agent }) else { continue }
            var working = r.working
            var detail = r.detail

            if r.agent.hasReliableFinishSignal {
                for e in r.events { consider(e, now: now) }
            } else {
                var est = estimators[r.agent] ?? QuietRunEstimator()
                let active = r.isAppRunning && (r.lastActivity.map { now.timeIntervalSince($0) < QuietRunEstimator.activeWindow } ?? false)
                if case .quiet(let run) = est.update(active: active, now: now) {
                    announceQuiet(r.agent, runSeconds: run)
                }
                estimators[r.agent] = est
                working = est.isWorking
                detail = working ? "Estimated from file activity" : nil
            }

            if let since = hookWorkingSince[r.agent], now.timeIntervalSince(since) < 600 { working = true }

            var next = statuses[idx]
            next.isAppRunning = r.isAppRunning
            next.isWorking = working
            next.lastActivityAt = r.lastActivity
            next.detail = detail
            next.statusText = working ? "Working" : (r.isAppRunning ? "Running" : "Not running")
            if next != statuses[idx] { statuses[idx] = next }
        }
        seeded = true
        if seenKeys.count > 1000 { seenKeys.removeAll() }
    }

    private func consider(_ e: AgentFinishEvent, now: Date) {
        if seenKeys.contains(e.key) { return }
        // First scan after launch/enable only records history so nothing old is announced.
        guard seeded else { seenKeys.insert(e.key); return }
        let age = now.timeIntervalSince(e.date)
        guard age <= Self.freshnessSeconds else { seenKeys.insert(e.key); return }
        // Let the agent prove it is really done (e.g. a follow-up turn may start right away).
        guard age >= Self.settleSeconds else { return }
        seenKeys.insert(e.key)
        guard notifyOnFinish, isNotifying(e.agent) else { return }
        guard e.outcome == .stopped || e.durationSeconds >= Double(notifyMinSeconds) else { return }

        let url = focusURL(e.agent)
        let took = Self.formatDuration(e.durationSeconds)
        switch e.outcome {
        case .finished:
            let sub = [e.project, e.durationSeconds >= 1 ? "took \(took)" : nil].compactMap { $0 }.joined(separator: " · ")
            onAgentEventPill?("\(e.agent.rawValue) finished", sub.isEmpty ? e.detail : sub, "checkmark.circle.fill", "green", url)
        case .stopped:
            onAgentEventPill?("\(e.agent.rawValue) stopped", e.detail ?? e.project, "exclamationmark.triangle.fill", "orange", url)
        }
    }

    private func announceQuiet(_ agent: ExternalCodingAgent, runSeconds: TimeInterval) {
        guard notifyOnFinish, isNotifying(agent), seeded else { return }
        guard runSeconds >= max(60, Double(notifyMinSeconds)) else { return }
        onAgentEventPill?(
            "\(agent.rawValue) went quiet",
            "No activity for 2 min after \(Self.formatDuration(runSeconds)) — may be done or waiting on you",
            "pause.circle.fill", "cyan", focusURL(agent)
        )
    }

    nonisolated static func formatDuration(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return "\(s / 3600)h \((s % 3600) / 60)m"
    }

    // MARK: - Scanning (off the main actor)

    nonisolated static func scanAll(now: Date, runningNames: Set<String>, cache: AgentScanCache) -> [AgentScanResult] {
        ExternalCodingAgent.allCases.map { agent in
            let running = agent.appNames.contains { c in runningNames.contains(where: { $0.contains(c.lowercased()) }) }
            switch agent {
            case .codex:
                var r = scanCodex(now: now, cache: cache); r.isAppRunning = running; return r
            case .claudeCode:
                var r = scanClaude(now: now, cache: cache); r.isAppRunning = running; return r
            default:
                let paths = agent.estimatedActivityPaths
                let last = cache.activity(paths: paths, now: now) { latestActivityDate(paths: paths) }
                return AgentScanResult(agent: agent, isAppRunning: running, working: false, detail: nil,
                                       lastActivity: last, events: [])
            }
        }
    }

    /// Snapshot for `--diagnose-agents`.
    nonisolated static func diagnose() -> [AgentScanResult] {
        let names = Set(NSWorkspace.shared.runningApplications.compactMap { $0.localizedName?.lowercased() })
        return scanAll(now: Date(), runningNames: names, cache: AgentScanCache())
    }

    nonisolated static func latestActivityDate(paths: [String]) -> Date? {
        let fm = FileManager.default
        var newest: Date?
        for path in paths {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: path, isDirectory: &isDir) else { continue }
            if let m = (try? fm.attributesOfItem(atPath: path)[.modificationDate]) as? Date, newest == nil || m > newest! { newest = m }
            if isDir.boolValue, let children = try? fm.contentsOfDirectory(atPath: path) {
                for child in children.prefix(40) {
                    let full = (path as NSString).appendingPathComponent(child)
                    if let m = (try? fm.attributesOfItem(atPath: full)[.modificationDate]) as? Date, newest == nil || m > newest! { newest = m }
                }
            }
        }
        return newest
    }

    private nonisolated static func recentJSONL(root: String, namePrefix: String?, directChildOfProject: Bool) -> [URL] {
        let rootURL = URL(fileURLWithPath: root)
        guard let en = FileManager.default.enumerator(
            at: rootURL, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]) else { return [] }
        let cutoff = Date().addingTimeInterval(-24 * 3600)
        var out: [(URL, Date)] = []
        for case let url as URL in en {
            guard url.pathExtension == "jsonl" else { continue }
            if let p = namePrefix, !url.lastPathComponent.hasPrefix(p) { continue }
            if directChildOfProject, url.deletingLastPathComponent().deletingLastPathComponent().path != rootURL.path { continue }
            let v = try? url.resourceValues(forKeys: [.contentModificationDateKey])
            guard let m = v?.contentModificationDate, m > cutoff else { continue }
            out.append((url, m))
        }
        return out.sorted { $0.1 > $1.1 }.prefix(10).map(\.0)
    }

    private nonisolated static func fileKey(_ url: URL) -> (key: AgentScanCache.FileKey, mtime: Date)? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let m = attrs[.modificationDate] as? Date else { return nil }
        let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
        return (AgentScanCache.FileKey(size: size, mtime: m), m)
    }

    private nonisolated static func readTailLines(_ url: URL, bytes: Int) -> [Substring] {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? fh.close() }
        guard let size = try? fh.seekToEnd() else { return [] }
        let start = size > UInt64(bytes) ? size - UInt64(bytes) : 0
        try? fh.seek(toOffset: start)
        guard let data = try? fh.readToEnd() else { return [] }
        var lines = String(decoding: data, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: true)
        if start > 0, !lines.isEmpty { lines.removeFirst() } // first line is cut mid-record
        return lines
    }

    nonisolated static func parseISO(_ s: String?) -> Date? {
        guard let s else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    nonisolated static func firstLine(_ s: String, limit: Int = 90) -> String {
        let line = s.split(whereSeparator: \.isNewline).first.map(String.init) ?? s
        let clean = line.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.count > limit ? String(clean.prefix(limit - 1)) + "…" : clean
    }

    nonisolated static func shortError(_ raw: String) -> String {
        if let r = raw.range(of: "message': '([^']*)", options: .regularExpression) {
            let m = String(raw[r]).replacingOccurrences(of: "message': '", with: "")
            return firstLine(m)
        }
        return firstLine(raw)
    }

    // MARK: Codex

    nonisolated static func findCodexLifecycle(in lines: [Substring]) -> CodexLifecycle? {
        for line in lines.reversed() {
            guard line.contains("\"event_msg\"") else { continue }
            guard line.contains("task_started") || line.contains("task_complete") || line.contains("turn_aborted") else { continue }
            guard let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  obj["type"] as? String == "event_msg",
                  let payload = obj["payload"] as? [String: Any],
                  let ptype = payload["type"] as? String else { continue }
            let kind: CodexLifecycle.Kind
            switch ptype {
            case "task_started": kind = .started
            case "task_complete": kind = .complete
            case "turn_aborted": kind = .aborted
            default: continue
            }
            guard let date = parseISO(obj["timestamp"] as? String) else { continue }
            var err: String?
            if let e = payload["error"], !(e is NSNull) { err = "\(e)" }
            var msg: String?
            if let m = payload["last_agent_message"] as? String, !m.isEmpty { msg = m }
            return CodexLifecycle(
                kind: kind,
                turnID: (payload["turn_id"] as? String) ?? "\(date.timeIntervalSince1970)",
                date: date,
                durationMs: (payload["duration_ms"] as? NSNumber)?.doubleValue,
                error: err, lastMessage: msg,
                abortReason: payload["reason"] as? String
            )
        }
        return nil
    }

    /// Pure decision logic for one Codex session — kept free of I/O so it can be unit-tested.
    nonisolated static func evaluateCodex(
        lifecycle l: CodexLifecycle, goal: CodexGoal?, project: String, fileAge: TimeInterval, now: Date
    ) -> (working: Bool, detail: String?, event: AgentFinishEvent?) {
        switch l.kind {
        case .started:
            // Mid-turn. Only distrust it if the log has been dead for 30 minutes (crash).
            return (fileAge < 1800, "\(project) · \(formatDuration(now.timeIntervalSince(l.date)))", nil)
        case .complete, .aborted:
            // A turn ending is NOT "done" while an active goal keeps feeding it new turns.
            if let g = goal, g.status == "active", fileAge < 600 {
                return (true, "\(project) · goal in progress", nil)
            }
            let goalEnds: Set<String> = ["complete", "blocked", "usage_limited", "budget_limited"]
            if let g = goal, goalEnds.contains(g.status), g.updatedAt >= l.date.addingTimeInterval(-5) {
                let detail: String
                switch g.status {
                case "complete": detail = "Goal complete"
                case "blocked": detail = "Goal blocked — needs you"
                case "usage_limited": detail = "Hit your usage limit"
                default: detail = "Token budget reached"
                }
                let outcome: AgentFinishEvent.Outcome = g.status == "complete" ? .finished : .stopped
                return (false, nil, AgentFinishEvent(
                    agent: .codex, key: "goal-\(g.goalID)-\(g.status)", outcome: outcome,
                    date: max(g.updatedAt, l.date), durationSeconds: g.timeUsedSeconds,
                    project: project, detail: outcome == .stopped ? detail : project + " · " + detail))
            }
            if l.kind == .aborted { return (false, nil, nil) } // you interrupted it yourself
            let outcome: AgentFinishEvent.Outcome = l.error == nil ? .finished : .stopped
            let detail = l.error.map(shortError) ?? l.lastMessage.map { firstLine($0) }
            return (false, nil, AgentFinishEvent(
                agent: .codex, key: "turn-\(l.turnID)", outcome: outcome, date: l.date,
                durationSeconds: (l.durationMs ?? 0) / 1000, project: project, detail: detail))
        }
    }

    private nonisolated static func codexGoalsKey() -> String {
        let db = NSHomeDirectory() + "/.codex/goals_1.sqlite"
        let fm = FileManager.default
        guard fm.fileExists(atPath: db) else { return "" }
        var parts: [String] = []
        for suffix in ["", "-wal", "-shm"] {
            let path = db + suffix
            if let attrs = try? fm.attributesOfItem(atPath: path) {
                let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
                let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
                parts.append("\(suffix):\(size):\(Int(mtime))")
            } else {
                parts.append("\(suffix):missing")
            }
        }
        return parts.joined(separator: "|")
    }

    private nonisolated static func codexGoals() -> [String: CodexGoal] {
        let db = NSHomeDirectory() + "/.codex/goals_1.sqlite"
        guard FileManager.default.fileExists(atPath: db) else { return [:] }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        p.arguments = ["-readonly", "-separator", "\t", db,
                       "select thread_id, goal_id, status, updated_at_ms, time_used_seconds from thread_goals"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [:] }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        var result: [String: CodexGoal] = [:]
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard f.count >= 5, let ms = Double(f[3]) else { continue }
            result[f[0]] = CodexGoal(goalID: f[1], status: f[2], updatedAt: Date(timeIntervalSince1970: ms / 1000), timeUsedSeconds: Double(f[4]) ?? 0)
        }
        return result
    }

    nonisolated static func scanCodex(now: Date, cache: AgentScanCache) -> AgentScanResult {
        let root = NSHomeDirectory() + "/.codex/sessions"
        let files = cache.files(codex: true, now: now) { recentJSONL(root: root, namePrefix: "rollout-", directChildOfProject: false) }
        var goals: [String: CodexGoal]?
        var working = false
        var detail: String?
        var newest: Date?
        var events: [AgentFinishEvent] = []

        for url in files {
            guard let (fk, mtime) = fileKey(url) else { continue }
            let path = url.path
            let fileAge = now.timeIntervalSince(mtime)
            guard fileAge < 24 * 3600 else { continue }

            var meta = cache.meta(path)
            if meta == nil {
                meta = readCodexMeta(url)
                cache.setMeta(path, meta!)
            }
            guard let m = meta, !m.isSubagent else { continue } // sub-agent threads never speak for the parent

            var lifecycle: CodexLifecycle?
            if let c = cache.lifecycle(path), c.key == fk {
                lifecycle = c.value
            } else {
                for window in [1 << 20, 8 << 20] {
                    lifecycle = findCodexLifecycle(in: readTailLines(url, bytes: window))
                    if lifecycle != nil { break }
                }
                cache.setLifecycle(path, fk, lifecycle)
            }
            guard let l = lifecycle else { continue }

            let threadID = String(url.deletingPathExtension().lastPathComponent.suffix(36))
            var goal: CodexGoal?
            if l.kind != .started {
                if goals == nil {
                    goals = cache.goals(key: codexGoalsKey(), now: now) { codexGoals() }
                }
                goal = goals?[threadID]
            }
            let verdict = evaluateCodex(lifecycle: l, goal: goal, project: m.project, fileAge: fileAge, now: now)
            if verdict.working {
                working = true
                if detail == nil { detail = verdict.detail }
                if newest == nil || mtime > newest! { newest = mtime }
            }
            if let e = verdict.event { events.append(e) }
        }
        return AgentScanResult(agent: .codex, isAppRunning: false, working: working, detail: detail, lastActivity: newest, events: events)
    }

    private nonisolated static func readCodexMeta(_ url: URL) -> (isSubagent: Bool, project: String) {
        let fallback = (isSubagent: false, project: "Codex")
        guard let fh = try? FileHandle(forReadingFrom: url) else { return fallback }
        defer { try? fh.close() }
        guard let data = try? fh.read(upToCount: 1 << 20),
              let nl = data.firstIndex(of: 0x0A),
              let obj = try? JSONSerialization.jsonObject(with: data[..<nl]) as? [String: Any],
              let payload = obj["payload"] as? [String: Any] else { return fallback }
        let isSub: Bool = {
            if let src = payload["source"] as? [String: Any], src["subagent"] != nil { return true }
            return payload["parent_thread_id"] != nil
        }()
        let cwd = (payload["cwd"] as? String) ?? ""
        let project = cwd.isEmpty ? "Codex" : URL(fileURLWithPath: cwd).lastPathComponent
        return (isSub, project)
    }

    // MARK: Claude Code

    nonisolated static func evaluateClaude(
        lines: [Substring], fileAge: TimeInterval, fallbackProject: String
    ) -> (working: Bool, event: AgentFinishEvent?) {
        func text(of message: [String: Any]?) -> String? {
            guard let c = message?["content"] else { return nil }
            if let s = c as? String { return s }
            if let arr = c as? [[String: Any]] {
                return arr.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }.joined(separator: "\n")
            }
            return nil
        }
        var entries: [[String: Any]] = []
        for line in lines.reversed() {
            guard line.contains("\"type\":\"assistant\"") || line.contains("\"type\":\"user\"") else { continue }
            guard let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let type = obj["type"] as? String, type == "user" || type == "assistant",
                  (obj["isSidechain"] as? Bool) != true else { continue }
            entries.append(obj)
            if entries.count > 400 { break }
        }
        guard let last = entries.first else { return (false, nil) }
        let message = last["message"] as? [String: Any]
        let type = last["type"] as? String

        if type == "assistant", let stop = message?["stop_reason"] as? String, ["end_turn", "stop_sequence"].contains(stop) {
            let end = parseISO(last["timestamp"] as? String) ?? Date()
            // The turn began at the most recent real user prompt (not a tool result).
            var start = end
            for e in entries.dropFirst() where (e["type"] as? String) == "user" {
                let m = e["message"] as? [String: Any]
                if let t = text(of: m), !t.isEmpty, let d = parseISO(e["timestamp"] as? String) { start = d; break }
            }
            let cwd = (last["cwd"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent } ?? fallbackProject
            let key = (last["uuid"] as? String) ?? "claude-\(end.timeIntervalSince1970)"
            return (false, AgentFinishEvent(
                agent: .claudeCode, key: "claude-\(key)", outcome: .finished, date: end,
                durationSeconds: max(0, end.timeIntervalSince(start)), project: cwd,
                detail: text(of: message).map { firstLine($0) }))
        }
        if type == "user", let t = text(of: message), t.hasPrefix("[Request interrupted") { return (false, nil) }
        // Mid-turn: last thing written was a prompt, a tool call, or a tool result.
        return (fileAge < 600, nil)
    }

    nonisolated static func scanClaude(now: Date, cache: AgentScanCache) -> AgentScanResult {
        let root = NSHomeDirectory() + "/.claude/projects"
        let files = cache.files(codex: false, now: now) { recentJSONL(root: root, namePrefix: nil, directChildOfProject: true) }
        var working = false
        var detail: String?
        var newest: Date?
        var events: [AgentFinishEvent] = []
        for url in files {
            guard let (fk, mtime) = fileKey(url) else { continue }
            let fileAge = now.timeIntervalSince(mtime)
            guard fileAge < 24 * 3600 else { continue }
            let project = url.deletingLastPathComponent().lastPathComponent.split(separator: "-").last.map(String.init) ?? "Claude Code"
            var res: (working: Bool, event: AgentFinishEvent?)
            if let c = cache.claude(url.path), c.key == fk {
                // Same bytes as last time; only the "stale" clock can change the answer.
                res = (c.working && fileAge < 600, c.event)
            } else {
                res = (false, nil)
                for window in [512 << 10, 4 << 20] {
                    res = evaluateClaude(lines: readTailLines(url, bytes: window), fileAge: fileAge, fallbackProject: project)
                    if res.working || res.event != nil { break }
                }
                cache.setClaude(url.path, fk, res.working, res.event)
            }
            if res.working {
                working = true
                if detail == nil { detail = project }
                if newest == nil || mtime > newest! { newest = mtime }
            }
            if let e = res.event { events.append(e) }
        }
        return AgentScanResult(agent: .claudeCode, isAppRunning: false, working: working, detail: detail, lastActivity: newest, events: events)
    }
}
