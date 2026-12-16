import AppKit
import EventKit
import Foundation
import Observation
import SwiftUI

struct ReminderItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let dueDate: Date?
    let listName: String
    let listColorHex: String
    let priority: Int
    let isCompleted: Bool

    var isOverdue: Bool {
        guard let dueDate, !isCompleted else { return false }
        return dueDate < Date()
    }

    var isDueToday: Bool {
        guard let dueDate, !isCompleted else { return false }
        return Calendar.current.isDateInToday(dueDate)
    }

    var dueBadge: String? {
        guard let dueDate else { return nil }
        let cal = Calendar.current
        let df = DateFormatter()
        if cal.isDateInToday(dueDate) {
            df.dateFormat = "h:mm a"
            return df.string(from: dueDate)
        }
        if cal.isDateInTomorrow(dueDate) {
            return "Tomorrow"
        }
        df.dateFormat = "MMM d"
        return df.string(from: dueDate)
    }
}

/// Local macOS EventKit Reminders controller powering the live Home Reminders tile widget,
/// Morning Brief context, and Buddy's reminder tools. Never prompts at launch.
@MainActor
@Observable
final class RemindersController {
    var isAuthorized: Bool = false
    var statusMessage: String = "Connect Apple Reminders for live Home tile tasks, quick check-off, and Morning Brief."
    var reminders: [ReminderItem] = []

    var incompleteCount: Int { reminders.count }
    var dueTodayCount: Int { reminders.filter { $0.isDueToday || $0.isOverdue }.count }
    var nextReminder: ReminderItem? { reminders.first }

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var storeObserver: NSObjectProtocol?

    init() {
        checkAuthorizationStatus()
        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return }
        if isAuthorized {
            startMonitoring()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let storeObserver {
            NotificationCenter.default.removeObserver(storeObserver)
            self.storeObserver = nil
        }
    }

    func checkAuthorizationStatus() {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        switch status {
        case .fullAccess, .authorized:
            isAuthorized = true
            statusMessage = "Apple Reminders connected · live sync active."
        case .denied, .restricted:
            isAuthorized = false
            statusMessage = "Reminders access denied. Enable NotchBuddy in System Settings → Privacy & Security → Reminders."
        case .notDetermined, .writeOnly:
            isAuthorized = false
            statusMessage = "Connect Apple Reminders for live Home widgets & Morning Brief."
        @unknown default:
            isAuthorized = false
        }
    }

    func requestAccess() {
        store.requestFullAccessToReminders { @Sendable [weak self] granted, error in
            let failure = error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.checkAuthorizationStatus()
                if granted {
                    self.startMonitoring()
                    if !self.isAuthorized { self.scheduleAuthorizationRecheck() }
                } else if let failure {
                    self.statusMessage = "Reminders access unavailable: \(failure)"
                }
            }
        }
    }

    /// macOS can report the old status for a moment right after the user accepts the prompt.
    private func scheduleAuthorizationRecheck() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard let self else { return }
            self.checkAuthorizationStatus()
            if self.isAuthorized { self.startMonitoring() }
        }
    }

    func openRemindersSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
            NSWorkspace.shared.open(url)
        }
    }

    private func startMonitoring() {
        refresh()
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 45.0, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
            if let timer { RunLoop.main.add(timer, forMode: .common) }
        }
        if storeObserver == nil {
            storeObserver = NotificationCenter.default.addObserver(
                forName: .EKEventStoreChanged,
                object: store,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        }
    }

    func refresh() {
        if ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] == "1", isAuthorized, !reminders.isEmpty { return }
        Task { @MainActor [weak self] in
            _ = await self?.fetchOpenReminders()
        }
    }

    /// Fetches incomplete reminders and waits for EventKit to finish, then updates `reminders`.
    @discardableResult
    func fetchOpenReminders() async -> [ReminderItem] {
        checkAuthorizationStatus()
        guard isAuthorized else {
            reminders = []
            return []
        }
        let pred = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        let mapped: [ReminderItem] = await withCheckedContinuation { cont in
            store.fetchReminders(matching: pred) { @Sendable rems in
                cont.resume(returning: Self.makeItems(from: rems))
            }
        }
        let storedLimit = UserDefaults.standard.integer(forKey: "nb.remindersFetchLimit")
        let limit = storedLimit > 0 ? min(max(storedLimit, 1), 100) : 40
        let items = Array(mapped.prefix(limit))
        reminders = items
        return items
    }

    /// EventKit calls the fetch completion on a background queue. Build the value types there
    /// without touching any main-actor state, then hand them to the main actor.
    nonisolated private static func makeItems(from ekReminders: [EKReminder]?) -> [ReminderItem] {
        (ekReminders ?? []).map { rem in
            let due = rem.dueDateComponents.flatMap { Calendar.current.date(from: $0) }
            let hex = hexString(from: rem.calendar.color)
            return ReminderItem(
                id: rem.calendarItemIdentifier,
                title: (rem.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? rem.title! : "Untitled Reminder",
                dueDate: due,
                listName: rem.calendar.title,
                listColorHex: hex,
                priority: rem.priority,
                isCompleted: rem.isCompleted
            )
        }
        .sorted { a, b in
            switch (a.dueDate, b.dueDate) {
            case let (da?, db?): return da < db
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            }
        }
    }

    @discardableResult
    func addReminder(title: String, dueDate: Date? = nil) -> Bool {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isAuthorized, !clean.isEmpty, let cal = store.defaultCalendarForNewReminders() else { return false }
        let rem = EKReminder(eventStore: store)
        rem.title = clean
        rem.calendar = cal
        if let dueDate {
            rem.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: dueDate)
        }
        do {
            try store.save(rem, commit: true)
            refresh()
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    func toggleComplete(id: String) -> Bool {
        guard isAuthorized, let item = store.calendarItem(withIdentifier: id) as? EKReminder else { return false }
        item.isCompleted.toggle()
        do {
            try store.save(item, commit: true)
            refresh()
            return true
        } catch {
            return false
        }
    }

    func summaryForBrief() -> String {
        guard isAuthorized else { return "" }
        if reminders.isEmpty { return "Apple Reminders: no open tasks." }
        let lines = reminders.prefix(10).map { item in
            let due = item.dueBadge.map { " (due \($0))" } ?? ""
            let flag = item.isOverdue ? " [OVERDUE]" : ""
            return "- \(item.title)\(due)\(flag) [\(item.listName)]"
        }
        return "Apple Reminders (\(reminders.count) open, \(dueTodayCount) due today/overdue):\n" + lines.joined(separator: "\n")
    }

    nonisolated private static func hexString(from nsColor: NSColor?) -> String {
        guard let rgb = nsColor?.usingColorSpace(.sRGB) else { return "#FF9F0A" }
        let r = Int((rgb.redComponent * 255).rounded())
        let g = Int((rgb.greenComponent * 255).rounded())
        let b = Int((rgb.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
