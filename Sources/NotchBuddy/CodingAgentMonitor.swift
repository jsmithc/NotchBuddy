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
        case .claudeCode: return "amber"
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

    var watchPaths: [String] {
        let home = NSHomeDirectory()
        switch self {
        case .antigravity:
            return ["\(home)/.gemini/antigravity/brain"]
        case .codex:
            return ["\(home)/.codex/logs_2.sqlite-wal", "\(home)/.codex/sessions", "\(home)/.codex/.codex-global-state.sqlite"]
        case .freebuff:
            return ["\(home)/.freebuff", "\(home)/.config/freebuff"]
        case .claudeCode:
            return ["\(home)/.claude/projects"]
        case .opencode:
            return ["\(home)/.opencode", "\(home)/.local/share/opencode"]
        }
    }
}

struct AgentActivityStatus: Identifiable, Equatable {
    let agent: ExternalCodingAgent
    var isAppRunning: Bool = false
    var isWorking: Bool = false
    var lastActivityAt: Date?
    var statusText: String = "Idle"
    var id: String { agent.rawValue }
}

/// Monitors external coding agents (Antigravity, Codex, Freebuff, Claude Code, OpenCode) via
/// lightweight process + local session file mtime detection AND explicit `notchbuddy://agent` hooks.
@MainActor
@Observable
final class CodingAgentMonitor {
    var enabled: Bool = UserDefaults.standard.object(forKey: "nb.agentMonitorEnabled") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "nb.agentMonitorEnabled")
            if enabled { startMonitoring() } else { stop() }
        }
    }
    var statuses: [AgentActivityStatus] = ExternalCodingAgent.allCases.map { AgentActivityStatus(agent: $0) }
    var activeWorkingAgent: AgentActivityStatus? { statuses.first(where: \.isWorking) }

    var onAgentEventPill: (@MainActor (String, String?, String, String, URL?) -> Void)?

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var workingSince: [ExternalCodingAgent: Date] = [:]
    @ObservationIgnored private var lastNotifiedDone: [ExternalCodingAgent: Date] = [:]

    init() {
        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return }
        if enabled {
            startMonitoring()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func startMonitoring() {
        guard timer == nil else { return }
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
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

    /// Handles explicit `notchbuddy://agent?tool=codex&state=running|waiting|done|error&title=...` hooks.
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
            statuses[idx].isAppRunning = true
            statuses[idx].isWorking = (state == "running" || state == "working")
            statuses[idx].lastActivityAt = Date()
            statuses[idx].statusText = label
        }

        let focusURL = URL(string: "notchbuddy://focus-agent?tool=\(agent.rawValue.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")")
        switch state {
        case "waiting", "approval", "input":
            onAgentEventPill?(label, sub ?? "Waiting for your approval", "hand.raised.fill", "orange", focusURL)
        case "done", "finished", "complete":
            onAgentEventPill?(label, sub ?? "\(agent.rawValue) finished", "checkmark.circle.fill", "green", focusURL)
        case "error", "failed":
            onAgentEventPill?(label, sub ?? "\(agent.rawValue) hit an error", "exclamationmark.triangle.fill", "red", focusURL)
        default:
            break
        }
    }

    private func poll() {
        guard enabled else { return }
        let runningNames = Set(NSWorkspace.shared.runningApplications.compactMap { $0.localizedName?.lowercased() })
        let now = Date()

        Task.detached(priority: .utility) {
            var results: [(ExternalCodingAgent, Bool, Date?)] = []
            for agent in ExternalCodingAgent.allCases {
                let isRunning = agent.appNames.contains { candidate in
                    runningNames.contains(where: { $0.contains(candidate.lowercased()) })
                }
                let latestMTime = Self.latestActivityDate(paths: agent.watchPaths)
                results.append((agent, isRunning, latestMTime))
            }

            await MainActor.run { [weak self] in
                guard let self else { return }
                for (agent, isRunning, latestMTime) in results {
                    guard let idx = self.statuses.firstIndex(where: { $0.agent == agent }) else { continue }
                    let wasWorking = self.statuses[idx].isWorking
                    let recentlyActive = isRunning && (latestMTime.map { now.timeIntervalSince($0) < 12.0 } ?? false)

                    self.statuses[idx].isAppRunning = isRunning
                    self.statuses[idx].isWorking = recentlyActive
                    self.statuses[idx].lastActivityAt = latestMTime
                    self.statuses[idx].statusText = recentlyActive ? "Active" : (isRunning ? "Running" : "Not running")

                    if recentlyActive && !wasWorking {
                        self.workingSince[agent] = now
                    } else if !recentlyActive && wasWorking {
                        let started = self.workingSince[agent] ?? now
                        self.workingSince[agent] = nil
                        let runDuration = now.timeIntervalSince(started)
                        let cooldownOK = self.lastNotifiedDone[agent].map { now.timeIntervalSince($0) > 30 } ?? true
                        if runDuration >= 14.0 && cooldownOK {
                            self.lastNotifiedDone[agent] = now
                            let focusURL = URL(string: "notchbuddy://focus-agent?tool=\(agent.rawValue.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")")
                            self.onAgentEventPill?(
                                "\(agent.rawValue) Finished",
                                "Click Open to jump back to \(agent.rawValue)",
                                "checkmark.circle.fill",
                                agent.tintName,
                                focusURL
                            )
                        }
                    }
                }
            }
        }
    }

    nonisolated private static func latestActivityDate(paths: [String]) -> Date? {
        let fm = FileManager.default
        var newest: Date?
        for path in paths {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: path, isDirectory: &isDir) else { continue }
            if let m = (try? fm.attributesOfItem(atPath: path)[.modificationDate]) as? Date {
                if newest == nil || m > newest! { newest = m }
            }
            if isDir.boolValue,
               let children = try? fm.contentsOfDirectory(atPath: path) {
                for child in children.prefix(35) {
                    let full = (path as NSString).appendingPathComponent(child)
                    if let m = (try? fm.attributesOfItem(atPath: full)[.modificationDate]) as? Date {
                        if newest == nil || m > newest! { newest = m }
                    }
                }
            }
        }
        return newest
    }
}
