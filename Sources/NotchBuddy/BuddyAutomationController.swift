import AppKit
import Foundation
import Observation

enum AutomationSchedule: Codable, Equatable, Sendable {
    case daily(hour: Int, minute: Int, weekdaysOnly: Bool)
    case interval(minutes: Int)

    var displayLabel: String {
        switch self {
        case .daily(let hour, let minute, let weekdaysOnly):
            var comps = DateComponents()
            comps.hour = hour
            comps.minute = minute
            let df = DateFormatter()
            df.dateFormat = "h:mm a"
            let timeStr = Calendar.current.date(from: comps).map { df.string(from: $0) } ?? String(format: "%02d:%02d", hour, minute)
            return weekdaysOnly ? "Weekdays · \(timeStr)" : "Daily · \(timeStr)"
        case .interval(let minutes):
            if minutes >= 60 && minutes % 60 == 0 {
                let hrs = minutes / 60
                return "Every \(hrs) hr\(hrs == 1 ? "" : "s")"
            }
            return "Every \(minutes) min"
        }
    }
}

struct BuddyAutomation: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var title: String
    var enabled: Bool = true
    var schedule: AutomationSchedule
    var prompt: String
    var includeLiveContext: Bool = true
    var isBuiltInMorningBrief: Bool = false
    var lastRunAt: Date?
    var lastSessionID: UUID?
    /// Speak the result with the system voice when it finishes. Optional so automations saved
    /// before this setting existed still decode.
    var readAloud: Bool?

    var speaksResult: Bool { readAloud ?? false }

    /// The built-in brief prompt shipped before v2.4. Saved briefs that still use it are upgraded.
    static let legacyMorningBriefPrompt = "Prepare my concise, energizing Morning Brief for today. Summarize today's calendar events, priority reminders, important unread emails, and GitHub items if connected. Keep it crisp and scannable with short bullets, and call out my #1 focus first."

    static let morningBriefPrompt = "Prepare my Morning Brief for today as one short rundown. Open with my #1 focus, then cover: today's meetings (times, and which have a join link), reminders that are due today or overdue, the unread email that matters (skip newsletters and notifications), the weather, and GitHub items if connected. Use short bullets under a few headings. Skip any section with nothing in it, and don't invent anything that isn't in the live data below."

    static func defaultMorningBrief() -> BuddyAutomation {
        BuddyAutomation(
            title: "Morning Brief",
            enabled: true,
            schedule: .daily(hour: 7, minute: 30, weekdaysOnly: false),
            prompt: morningBriefPrompt,
            includeLiveContext: true,
            isBuiltInMorningBrief: true,
            readAloud: false
        )
    }
}

/// Manages scheduled NotchBuddy & Buddy automations (including the default 7:30 AM Morning Brief)
/// with sleep/wake catch-up and direct Notch Pill + Buddy chat delivery.
@MainActor
@Observable
final class BuddyAutomationController {
    var automations: [BuddyAutomation] = []
    var runningAutomationID: UUID?

    var onTriggerRun: (@MainActor (BuddyAutomation) -> Void)?

    @ObservationIgnored private var tickTimer: Timer?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?

    private var storeURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/NotchBuddy/automations.json")
    }

    init() {
        load()
        if automations.isEmpty {
            automations = [BuddyAutomation.defaultMorningBrief()]
            save()
        }
        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return }
        startScheduler()
    }

    func stop() {
        tickTimer?.invalidate()
        tickTimer = nil
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
    }

    private func load() {
        if let data = try? Data(contentsOf: storeURL),
           let decoded = try? JSONDecoder().decode([BuddyAutomation].self, from: data),
           !decoded.isEmpty {
            automations = Self.migrated(decoded)
        }
    }

    /// Upgrades the built-in brief's prompt when the user never edited it.
    static func migrated(_ items: [BuddyAutomation]) -> [BuddyAutomation] {
        items.map { item in
            guard item.isBuiltInMorningBrief, item.prompt == BuddyAutomation.legacyMorningBriefPrompt else { return item }
            var upgraded = item
            upgraded.prompt = BuddyAutomation.morningBriefPrompt
            return upgraded
        }
    }

    var morningBrief: BuddyAutomation? {
        automations.first(where: \.isBuiltInMorningBrief)
    }

    func setReadAloud(id: UUID, _ on: Bool) {
        guard let idx = automations.firstIndex(where: { $0.id == id }) else { return }
        automations[idx].readAloud = on
        save()
    }

    func save() {
        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return }
        let dir = storeURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if let data = try? JSONEncoder().encode(automations) {
            try? data.write(to: storeURL, options: .atomic)
        }
    }

    func addAutomation(title: String, schedule: AutomationSchedule, prompt: String, includeLiveContext: Bool = true) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, !cleanPrompt.isEmpty else { return }
        automations.append(BuddyAutomation(
            title: cleanTitle,
            enabled: true,
            schedule: schedule,
            prompt: cleanPrompt,
            includeLiveContext: includeLiveContext
        ))
        save()
    }

    func toggle(_ automation: BuddyAutomation) {
        guard let idx = automations.firstIndex(where: { $0.id == automation.id }) else { return }
        automations[idx].enabled.toggle()
        save()
    }

    func updateDailyTime(id: UUID, hour: Int, minute: Int, weekdaysOnly: Bool) {
        guard let idx = automations.firstIndex(where: { $0.id == id }) else { return }
        automations[idx].schedule = .daily(hour: min(max(hour, 0), 23), minute: min(max(minute, 0), 59), weekdaysOnly: weekdaysOnly)
        save()
    }

    func delete(_ automation: BuddyAutomation) {
        automations.removeAll { $0.id == automation.id }
        save()
    }

    func markRan(id: UUID, sessionID: UUID) {
        guard let idx = automations.firstIndex(where: { $0.id == id }) else { return }
        automations[idx].lastRunAt = Date()
        automations[idx].lastSessionID = sessionID
        runningAutomationID = nil
        save()
    }

    func runNow(_ automation: BuddyAutomation) {
        runningAutomationID = automation.id
        onTriggerRun?(automation)
    }

    // MARK: - Buddy Chat Skill (manage_automations)

    func automation(matching query: String) -> BuddyAutomation? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return nil }
        if let id = UUID(uuidString: query), let found = automations.first(where: { $0.id == id }) { return found }
        if let exact = automations.first(where: { $0.title.lowercased() == q }) { return exact }
        return automations.first(where: { $0.title.lowercased().contains(q) })
    }

    @discardableResult
    func createAutomation(title: String, schedule: AutomationSchedule, prompt: String, includeLiveContext: Bool) -> BuddyAutomation? {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, !cleanPrompt.isEmpty else { return nil }
        let item = BuddyAutomation(title: cleanTitle, enabled: true, schedule: schedule, prompt: cleanPrompt, includeLiveContext: includeLiveContext)
        automations.append(item)
        save()
        return item
    }

    @discardableResult
    func updateAutomation(id: UUID, title: String? = nil, schedule: AutomationSchedule? = nil, prompt: String? = nil, enabled: Bool? = nil, includeLiveContext: Bool? = nil) -> BuddyAutomation? {
        guard let idx = automations.firstIndex(where: { $0.id == id }) else { return nil }
        if let title {
            let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty { automations[idx].title = clean }
        }
        if let schedule { automations[idx].schedule = schedule }
        if let prompt {
            let clean = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty { automations[idx].prompt = clean }
        }
        if let enabled { automations[idx].enabled = enabled }
        if let includeLiveContext { automations[idx].includeLiveContext = includeLiveContext }
        save()
        return automations[idx]
    }

    @discardableResult
    func deleteAutomation(id: UUID) -> BuddyAutomation? {
        guard let idx = automations.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = automations.remove(at: idx)
        save()
        return removed
    }

    func describe(_ automation: BuddyAutomation) -> String {
        let status = automation.enabled ? "enabled" : "paused"
        let singleLine = automation.prompt.replacingOccurrences(of: "\n", with: " ")
        let shortPrompt = singleLine.count > 90 ? String(singleLine.prefix(90)).trimmingCharacters(in: .whitespaces) + "…" : singleLine
        return "\(automation.title) [id: \(automation.id.uuidString)] · \(automation.schedule.displayLabel) · \(status) · live context: \(automation.includeLiveContext ? "yes" : "no") · prompt: \"\(shortPrompt)\""
    }

    private static func boolArg(_ raw: String?) -> Bool? {
        guard let raw else { return nil }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true", "yes", "1", "on": return true
        case "false", "no", "0", "off": return false
        default: return nil
        }
    }

    private static func parseTime(hour: String?, minute: String?, time: String?) -> (hour: Int, minute: Int)? {
        if let hour {
            let hClean = hour.trimmingCharacters(in: .whitespacesAndNewlines)
            let mClean = (minute ?? "0").trimmingCharacters(in: .whitespacesAndNewlines)
            if let h = Int(hClean), let m = Int(mClean), (0...23).contains(h), (0...59).contains(m) {
                return (h, m)
            }
            if let colon = hClean.firstIndex(of: ":") {
                let hPart = String(hClean[..<colon])
                let mPart = String(hClean[hClean.index(after: colon)...])
                if let h = Int(hPart), let m = Int(mPart), (0...23).contains(h), (0...59).contains(m) {
                    return (h, m)
                }
            }
        }
        if let time {
            let parts = time.split(separator: ":")
            if parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]), (0...23).contains(h), (0...59).contains(m) {
                return (h, m)
            }
        }
        return nil
    }

    private func parseSchedule(from args: [String: String], fallback: AutomationSchedule? = nil, requireExplicit: Bool = true) -> AutomationSchedule? {
        let kind = (args["schedule_type"] ?? args["schedule"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let time = Self.parseTime(hour: args["hour"], minute: args["minute"], time: args["time"])
        let hasIntervalKey = args["interval_minutes"] != nil || args["minutes"] != nil
        if kind == "interval" || (kind.isEmpty && hasIntervalKey && time == nil) {
            guard let raw = args["interval_minutes"] ?? args["minutes"], let parsed = Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)), parsed > 0 else { return nil }
            return .interval(minutes: max(5, parsed))
        }
        if kind == "daily" || time != nil || args["weekdays_only"] != nil {
            let base: (hour: Int, minute: Int, weekdays: Bool)
            if case .daily(let h, let m, let wd) = fallback ?? .daily(hour: 9, minute: 0, weekdaysOnly: false) {
                base = (h, m, wd)
            } else {
                base = (9, 0, false)
            }
            let hour = time?.hour ?? base.hour
            let minute = time?.minute ?? base.minute
            let weekdays = Self.boolArg(args["weekdays_only"]) ?? base.weekdays
            return .daily(hour: hour, minute: minute, weekdaysOnly: weekdays)
        }
        if !requireExplicit, let fallback { return fallback }
        return nil
    }

    /// Tool handler used by Buddy's `manage_automations` skill from any chat provider.
    func handleTool(arguments args: [String: String]) -> ToolExecutionResult {
        let action = (args["action"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        func failure(_ message: String) -> ToolExecutionResult {
            ToolExecutionResult(output: "Automation error: \(message)", event: ToolEvent(toolName: "manage_automations", summary: message, succeeded: false))
        }
        switch action {
        case "list":
            if automations.isEmpty {
                return ToolExecutionResult(
                    output: "No automations yet. Create one with action=create, title, prompt, and time (HH:MM) or interval_minutes.",
                    event: ToolEvent(toolName: "manage_automations", summary: "Listed automations (0)", succeeded: true)
                )
            }
            let lines = automations.map { "- " + describe($0) }.joined(separator: "\n")
            return ToolExecutionResult(
                output: "Automations (\(automations.count)):\n\(lines)",
                event: ToolEvent(toolName: "manage_automations", summary: "Listed automations (\(automations.count))", succeeded: true)
            )
        case "create", "add":
            let title = (args["title"] ?? args["name"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let prompt = (args["prompt"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return failure("Title is required.") }
            guard !prompt.isEmpty else { return failure("Prompt is required.") }
            guard let schedule = parseSchedule(from: args) else {
                return failure("Schedule is required: use schedule_type=daily with time (HH:MM), or schedule_type=interval with interval_minutes.")
            }
            let live = Self.boolArg(args["include_live_context"]) ?? true
            guard let item = createAutomation(title: title, schedule: schedule, prompt: prompt, includeLiveContext: live) else {
                return failure("Could not create automation.")
            }
            return ToolExecutionResult(
                output: "Created automation '\(item.title)' — \(item.schedule.displayLabel), live context \(item.includeLiveContext ? "on" : "off"), prompt: \"\(item.prompt)\". It runs automatically on schedule while NotchBuddy is open (with wake catch-up).",
                event: ToolEvent(toolName: "manage_automations", summary: "Created automation \"\(item.title)\" · \(item.schedule.displayLabel)", succeeded: true)
            )
        case "update", "edit":
            let query = args["id"] ?? args["match"] ?? args["current_title"] ?? args["automation"] ?? args["title"] ?? ""
            guard let existing = automation(matching: query) else {
                return failure("No automation matches '\(query)'. Use action=list to see titles and ids.")
            }
            let newTitle = args["new_title"] ?? args["new_name"] ?? (args["id"] != nil ? args["title"] : nil)
            var newSchedule: AutomationSchedule? = nil
            if args["schedule_type"] != nil || args["schedule"] != nil || args["interval_minutes"] != nil || args["minutes"] != nil || args["hour"] != nil || args["minute"] != nil || args["time"] != nil || args["weekdays_only"] != nil {
                guard let parsed = parseSchedule(from: args, fallback: existing.schedule) else {
                    return failure("Could not understand the new schedule.")
                }
                newSchedule = parsed
            }
            guard let updated = updateAutomation(
                id: existing.id,
                title: newTitle,
                schedule: newSchedule,
                prompt: args["prompt"],
                enabled: Self.boolArg(args["enabled"]),
                includeLiveContext: Self.boolArg(args["include_live_context"])
            ) else { return failure("Could not update automation.") }
            return ToolExecutionResult(
                output: "Updated automation '\(updated.title)' — \(updated.schedule.displayLabel), enabled: \(updated.enabled ? "yes" : "no"), live context: \(updated.includeLiveContext ? "yes" : "no"), prompt: \"\(updated.prompt)\".",
                event: ToolEvent(toolName: "manage_automations", summary: "Updated automation \"\(updated.title)\" · \(updated.schedule.displayLabel)", succeeded: true)
            )
        case "delete", "remove":
            let query = args["id"] ?? args["title"] ?? args["match"] ?? args["automation"] ?? ""
            guard let existing = automation(matching: query) else { return failure("No automation matches '\(query)'.") }
            _ = deleteAutomation(id: existing.id)
            return ToolExecutionResult(
                output: "Deleted automation '\(existing.title)'.",
                event: ToolEvent(toolName: "manage_automations", summary: "Deleted automation \"\(existing.title)\"", succeeded: true)
            )
        case "enable", "disable", "pause", "resume":
            let query = args["id"] ?? args["title"] ?? args["match"] ?? args["automation"] ?? ""
            guard let existing = automation(matching: query) else { return failure("No automation matches '\(query)'.") }
            let enabled = action == "enable" || action == "resume"
            guard let updated = updateAutomation(id: existing.id, enabled: enabled) else { return failure("Could not change automation.") }
            return ToolExecutionResult(
                output: "\(updated.enabled ? "Enabled" : "Paused") automation '\(updated.title)'.",
                event: ToolEvent(toolName: "manage_automations", summary: "\(updated.enabled ? "Enabled" : "Paused") automation \"\(updated.title)\"", succeeded: true)
            )
        default:
            return failure("Unknown action '\(action)'. Use list, create, update, delete, enable, or disable.")
        }
    }

    // MARK: - Scheduler Loop (20s tick + Mac wake catch-up)

    private func startScheduler() {
        tickTimer = Timer.scheduledTimer(withTimeInterval: 20.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.evaluateSchedules() }
        }
        if let tickTimer { RunLoop.main.add(tickTimer, forMode: .common) }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // Wait 10s after wake so Wi-Fi, Calendar, Gmail, and GitHub reconnect cleanly
            DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) { [weak self] in
                self?.evaluateSchedules()
            }
        }
    }

    func evaluateSchedules(now: Date = Date()) {
        let cal = Calendar.current
        let weekday = cal.component(.weekday, from: now) // 1 = Sun, 7 = Sat
        let isWeekday = (2...6).contains(weekday)

        for idx in automations.indices {
            let item = automations[idx]
            guard item.enabled, runningAutomationID != item.id else { continue }

            switch item.schedule {
            case .daily(let hour, let minute, let weekdaysOnly):
                if weekdaysOnly && !isWeekday { continue }
                if let last = item.lastRunAt, cal.isDate(last, inSameDayAs: now) { continue }
                var comps = cal.dateComponents([.year, .month, .day], from: now)
                comps.hour = hour
                comps.minute = minute
                guard let scheduledToday = cal.date(from: comps) else { continue }
                let delta = now.timeIntervalSince(scheduledToday)
                // Fire on time OR catch up within 3 hours if Mac was asleep at 7:30 AM!
                if delta >= 0 && delta <= 3 * 3600 {
                    automations[idx].lastRunAt = now
                    save()
                    runNow(automations[idx])
                    return
                }

            case .interval(let minutes):
                let intervalSec = TimeInterval(max(5, minutes) * 60)
                if let last = item.lastRunAt, now.timeIntervalSince(last) < intervalSec {
                    continue
                }
                if item.lastRunAt == nil {
                    // Don't blast immediately on first app launch; schedule first interval from now
                    automations[idx].lastRunAt = now
                    save()
                    continue
                }
                automations[idx].lastRunAt = now
                save()
                runNow(automations[idx])
                return
            }
        }
    }

    /// Builds a grounded live context block from all connected services for Morning Brief / scheduled runs.
    static func buildLiveContextSnapshot(state: BuddyState, weather: String? = nil) -> String {
        var sections: [String] = []
        let calSummary = state.calendar.summaryForBrief()
        if !calSummary.isEmpty { sections.append(calSummary) }
        let remSummary = state.reminders.summaryForBrief()
        if !remSummary.isEmpty { sections.append(remSummary) }
        let gmailSummary = state.connections.gmailSummaryForBrief()
        if !gmailSummary.isEmpty { sections.append(gmailSummary) }
        let ghSummary = state.connections.githubSummaryForBrief()
        if !ghSummary.isEmpty { sections.append(ghSummary) }
        let hasAccountData = !sections.isEmpty
        if let weather, !weather.isEmpty { sections.append(weather) }
        if !hasAccountData {
            let note = "Connected services snapshot: No external accounts (Calendar, Reminders, Gmail, GitHub) are connected yet. Mention briefly that connecting them in Customize → Connections will enrich future Morning Briefs."
            return sections.isEmpty ? note : note + "\n\n" + sections.joined(separator: "\n\n")
        }
        return "Live connected data for today:\n\n" + sections.joined(separator: "\n\n")
    }
}
