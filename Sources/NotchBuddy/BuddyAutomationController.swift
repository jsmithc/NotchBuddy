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

    static func defaultMorningBrief() -> BuddyAutomation {
        BuddyAutomation(
            title: "Morning Brief",
            enabled: true,
            schedule: .daily(hour: 7, minute: 30, weekdaysOnly: false),
            prompt: "Prepare my concise, energizing Morning Brief for today. Summarize today's calendar events, priority reminders, important unread emails, and GitHub items if connected. Keep it crisp and scannable with short bullets, and call out my #1 focus first.",
            includeLiveContext: true,
            isBuiltInMorningBrief: true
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
            automations = decoded
        }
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
    static func buildLiveContextSnapshot(state: BuddyState) -> String {
        var sections: [String] = []
        let calSummary = state.calendar.summaryForBrief()
        if !calSummary.isEmpty { sections.append(calSummary) }
        let remSummary = state.reminders.summaryForBrief()
        if !remSummary.isEmpty { sections.append(remSummary) }
        let gmailSummary = state.connections.gmailSummaryForBrief()
        if !gmailSummary.isEmpty { sections.append(gmailSummary) }
        let ghSummary = state.connections.githubSummaryForBrief()
        if !ghSummary.isEmpty { sections.append(ghSummary) }
        if sections.isEmpty {
            return "Connected services snapshot: No external accounts (Calendar, Reminders, Gmail, GitHub) are connected yet. Mention briefly that connecting them in Customize → Connections will enrich future Morning Briefs."
        }
        return "Live connected data for today:\n\n" + sections.joined(separator: "\n\n")
    }
}
