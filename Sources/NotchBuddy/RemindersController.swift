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

/// Local macOS EventKit Reminders controller with a persistent built-in fallback.
/// Apple Reminders are used when connected; built-in reminders are used otherwise.
/// Never prompts for permission at launch.
@MainActor
@Observable
final class RemindersController {
    var isAuthorized: Bool = false
    var statusMessage: String = "Connect Apple Reminders for live Home tile tasks, quick check-off, and Morning Brief."
    var reminders: [ReminderItem] = []

    var incompleteCount: Int { reminders.count }
    var dueTodayCount: Int { reminders.filter { $0.isDueToday || $0.isOverdue }.count }
    var nextReminder: ReminderItem? { reminders.first }
    var usingBuiltIn: Bool { forcedBuiltIn || !isAuthorized }

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private let forcedBuiltIn: Bool
    @ObservationIgnored private let builtInFileURL: URL
    @ObservationIgnored private let persistBuiltIn: Bool
    @ObservationIgnored private var builtInReminders: [BuiltInReminder] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var storeObserver: NSObjectProtocol?

    init(useBuiltInOnly: Bool = false, builtInFileURL: URL? = nil) {
        self.forcedBuiltIn = useBuiltInOnly
        let verify = ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] == "1"
        self.builtInFileURL = builtInFileURL ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/NotchBuddy/built-in-reminders.json")
        self.persistBuiltIn = builtInFileURL != nil || !verify
        if persistBuiltIn { loadBuiltInReminders() }
        if forcedBuiltIn {
            isAuthorized = false
            statusMessage = "Using built-in reminders. Connect Apple Reminders anytime to sync."
            syncBuiltInDisplay()
        } else {
            checkAuthorizationStatus()
        }
        guard !verify else { return }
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
        if forcedBuiltIn {
            isAuthorized = false
            statusMessage = "Using built-in reminders. Connect Apple Reminders anytime to sync."
            syncBuiltInDisplay()
            return
        }
        let status = EKEventStore.authorizationStatus(for: .reminder)
        switch status {
        case .fullAccess, .authorized:
            isAuthorized = true
            statusMessage = "Apple Reminders connected · live sync active."
        case .denied, .restricted:
            isAuthorized = false
            statusMessage = "Apple Reminders access denied. Using built-in reminders. Enable NotchBuddy in System Settings → Privacy & Security → Reminders to sync."
        case .notDetermined, .writeOnly:
            isAuthorized = false
            statusMessage = "Using built-in reminders. Connect Apple Reminders for live Home widgets & Morning Brief."
        @unknown default:
            isAuthorized = false
        }
        if !isAuthorized { syncBuiltInDisplay() }
    }

    func requestAccess() {
        guard !forcedBuiltIn else { return }
        store.requestFullAccessToReminders { @Sendable [weak self] granted, error in
            let failure = error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.checkAuthorizationStatus()
                if granted {
                    self.startMonitoring()
                    if !self.isAuthorized { self.scheduleAuthorizationRecheck() }
                } else if let failure {
                    self.statusMessage = "Reminders access unavailable: \(failure). Using built-in reminders."
                    self.syncBuiltInDisplay()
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
        if forcedBuiltIn {
            syncBuiltInDisplay()
            return
        }
        checkAuthorizationStatus()
        guard isAuthorized else {
            syncBuiltInDisplay()
            return
        }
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
            syncBuiltInDisplay()
            return reminders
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
    func addReminder(title: String, dueDate: Date? = nil, notes: String = "", priority: Int = 0, listName: String? = nil) -> Bool {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return false }
        if usingBuiltIn {
            let list = OrganizerArgs.clean(listName)
            let item = BuiltInReminder(
                title: clean,
                notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                dueDate: dueDate,
                priority: min(max(priority, 0), 9),
                listName: list.isEmpty ? "Reminders" : list
            )
            builtInReminders.append(item)
            saveBuiltInReminders()
            syncBuiltInDisplay()
            return true
        }
        let calendar: EKCalendar?
        if let listName = OrganizerArgs.clean(listName).nilIfEmpty {
            guard let matched = reminderCalendar(named: listName) else { return false }
            calendar = matched
        } else {
            calendar = store.defaultCalendarForNewReminders()
        }
        guard let cal = calendar else { return false }
        let rem = EKReminder(eventStore: store)
        rem.title = clean
        rem.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        rem.priority = min(max(priority, 0), 9)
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
        if usingBuiltIn {
            guard let idx = builtInReminders.firstIndex(where: { $0.id == id }) else { return false }
            builtInReminders[idx].isCompleted.toggle()
            saveBuiltInReminders()
            syncBuiltInDisplay()
            return true
        }
        guard let item = store.calendarItem(withIdentifier: id) as? EKReminder else { return false }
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

    // MARK: - Built-in reminder persistence

    private func loadBuiltInReminders() {
        guard let data = try? Data(contentsOf: builtInFileURL),
              let decoded = try? JSONDecoder().decode([BuiltInReminder].self, from: data) else { return }
        builtInReminders = decoded
    }

    private func saveBuiltInReminders() {
        guard persistBuiltIn else { return }
        let dir = builtInFileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if let data = try? JSONEncoder().encode(builtInReminders) {
            try? data.write(to: builtInFileURL, options: .atomic)
        }
    }

    private func syncBuiltInDisplay() {
        guard forcedBuiltIn || !isAuthorized else { return }
        let open = builtInReminders.filter { !$0.isCompleted }
        let mapped = open.map { item in
            ReminderItem(
                id: item.id,
                title: item.title,
                dueDate: item.dueDate,
                listName: item.listName,
                listColorHex: "#FF9F0A",
                priority: item.priority,
                isCompleted: item.isCompleted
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
        reminders = mapped
    }

    // MARK: - Buddy harness tool: manage_reminders

    private func builtInMatch(_ query: String, includeCompleted: Bool = true) -> BuiltInReminder? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return nil }
        let pool = includeCompleted ? builtInReminders : builtInReminders.filter { !$0.isCompleted }
        if let exactID = pool.first(where: { $0.id.lowercased() == q }) { return exactID }
        if let exact = pool.first(where: { $0.title.lowercased() == q }) { return exact }
        return pool.first(where: { $0.title.lowercased().contains(q) })
    }

    private func appleReminder(matching query: String, includeCompleted: Bool = false) async -> EKReminder? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return nil }
        if let byID = store.calendarItem(withIdentifier: q) as? EKReminder { return byID }
        if !includeCompleted {
            _ = await fetchOpenReminders()
            let lower = q.lowercased()
            if let match = reminders.first(where: { $0.title.lowercased() == lower })
                ?? reminders.first(where: { $0.title.lowercased().contains(lower) }),
               let item = store.calendarItem(withIdentifier: match.id) as? EKReminder {
                return item
            }
        }
        let pred = store.predicateForReminders(in: nil)
        let all: [ReminderItem] = await withCheckedContinuation { cont in
            store.fetchReminders(matching: pred) { @Sendable rems in
                cont.resume(returning: Self.makeItems(from: rems))
            }
        }
        let lower = q.lowercased()
        let matched = all.first(where: { $0.title.lowercased() == lower })
            ?? all.first(where: { $0.title.lowercased().contains(lower) })
        guard let matched else { return nil }
        return store.calendarItem(withIdentifier: matched.id) as? EKReminder
    }

    private func reminderCalendar(named name: String) -> EKCalendar? {
        let calendars = store.calendars(for: .reminder)
        return calendars.first { $0.title.caseInsensitiveCompare(name) == .orderedSame }
            ?? calendars.first { $0.calendarIdentifier == name }
    }

    private func reminderListText(_ items: [ReminderItem], source: String, emptyMessage: String) -> String {
        if items.isEmpty { return emptyMessage }
        let lines = items.map { item -> String in
            var parts: [String] = []
            if item.listName.caseInsensitiveCompare("Reminders") != .orderedSame && !item.listName.isEmpty {
                parts.append("list: \(item.listName)")
            }
            if let due = item.dueDate {
                parts.append("due: \(OrganizerDateParser.format(due))")
            } else {
                parts.append("no due date")
            }
            if item.priority > 0 {
                parts.append("priority: \(OrganizerArgs.priorityLabel(item.priority))")
            }
            return "- [id: \(item.id)] \(item.title) — \(parts.joined(separator: " · "))"
        }
        return "\(source) — \(items.count) open reminder\(items.count == 1 ? "" : "s"):\n" + lines.joined(separator: "\n")
    }

    /// Unified `manage_reminders` handler. Uses Apple Reminders when connected, else built-in reminders.
    func handleTool(arguments args: [String: String], now: Date = Date()) async -> ToolExecutionResult {
        checkAuthorizationStatus()
        let useApple = !forcedBuiltIn && isAuthorized
        let source = useApple ? "Apple Reminders" : "Built-in reminders"
        let action = OrganizerArgs.clean(args["action"]).lowercased()
        let cleanID = OrganizerArgs.clean(args["id"])
        let titleArg = OrganizerArgs.clean(args["title"]).nilIfEmpty
            ?? OrganizerArgs.clean(args["name"]).nilIfEmpty
            ?? OrganizerArgs.clean(args["reminder"]).nilIfEmpty
        let explicitTarget = OrganizerArgs.clean(args["match"]).nilIfEmpty
            ?? OrganizerArgs.clean(args["query"]).nilIfEmpty
            ?? OrganizerArgs.clean(args["current_title"]).nilIfEmpty
        let newTitleArg = OrganizerArgs.clean(args["new_title"]).nilIfEmpty
        let targetQuery = cleanID.isEmpty ? (explicitTarget ?? titleArg ?? "") : cleanID

        func failure(_ message: String) -> ToolExecutionResult {
            ToolExecutionResult(
                output: "Reminder error: \(message)",
                event: ToolEvent(toolName: "manage_reminders", summary: message, succeeded: false)
            )
        }
        func success(_ output: String, _ summary: String) -> ToolExecutionResult {
            ToolExecutionResult(output: output, event: ToolEvent(toolName: "manage_reminders", summary: summary, succeeded: true))
        }

        switch action {
        case "list", "open", "query":
            if useApple {
                let items = await fetchOpenReminders()
                return success(reminderListText(items, source: source, emptyMessage: "Apple Reminders has no open reminders."), "Listed reminders (\(items.count))")
            }
            syncBuiltInDisplay()
            return success(reminderListText(reminders, source: source, emptyMessage: "No built-in reminders. Ask me to add one."), "Listed built-in reminders (\(reminders.count))")

        case "create", "add", "set", "new":
            guard let title = titleArg else { return failure("Title is required.") }
            let dateRaw = args["due_date"] ?? args["date"] ?? args["due"] ?? args["when"]
            let timeRaw = args["due_time"] ?? args["time"]
            let hasDateInput = !OrganizerArgs.clean(dateRaw).isEmpty || !OrganizerArgs.clean(timeRaw).isEmpty
            let parsedDue = hasDateInput ? OrganizerDateParser.parseDateTime(dateRaw: dateRaw, timeRaw: timeRaw, now: now) : nil
            if hasDateInput && parsedDue == nil {
                return failure("Could not understand due date/time '\(dateRaw ?? "") \(timeRaw ?? "")'. Use date=YYYY-MM-DD or today/tomorrow/weekday and time=HH:MM or 9:30 AM.")
            }
            let dueDate = parsedDue?.date
            let priority: Int
            if let rawPriority = args["priority"], !OrganizerArgs.clean(rawPriority).isEmpty {
                guard let parsed = OrganizerArgs.priority(rawPriority) else { return failure("Unknown priority '\(rawPriority)'. Use high, medium, low, or none.") }
                priority = parsed
            } else {
                priority = 0
            }
            let notes = OrganizerArgs.clean(args["notes"]).nilIfEmpty ?? OrganizerArgs.clean(args["note"])
            let requestedList = OrganizerArgs.clean(args["list"]).nilIfEmpty
                ?? OrganizerArgs.clean(args["list_name"]).nilIfEmpty

            if useApple {
                let calendar: EKCalendar?
                if let requestedList {
                    guard let matched = reminderCalendar(named: requestedList) else {
                        return failure("No Apple Reminders list named '\(requestedList)'. Use list without this field to use the default list.")
                    }
                    calendar = matched
                } else {
                    calendar = store.defaultCalendarForNewReminders()
                }
                guard let cal = calendar else { return failure("No Apple Reminders list is available to save to.") }
                let rem = EKReminder(eventStore: store)
                rem.title = title
                rem.notes = notes.nilIfEmpty
                rem.priority = priority
                rem.calendar = cal
                if let parsedDue {
                    if parsedDue.hasTime {
                        rem.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: parsedDue.date)
                    } else {
                        rem.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day], from: parsedDue.date)
                    }
                }
                do {
                    try store.save(rem, commit: true)
                    _ = await fetchOpenReminders()
                    let dueText = dueDate.map { OrganizerDateParser.format($0) } ?? "no due date"
                    return success("Added reminder '\(title)' to Apple Reminders (\(cal.title)) — id: \(rem.calendarItemIdentifier), due: \(dueText), priority: \(OrganizerArgs.priorityLabel(priority)).", "Added reminder \"\(title)\"")
                } catch {
                    return failure("Could not save to Apple Reminders: \(error.localizedDescription)")
                }
            }

            let item = BuiltInReminder(
                title: title,
                notes: notes,
                dueDate: dueDate,
                priority: priority,
                listName: requestedList ?? "Reminders",
                createdAt: now
            )
            builtInReminders.append(item)
            saveBuiltInReminders()
            syncBuiltInDisplay()
            let dueText = dueDate.map { OrganizerDateParser.format($0) } ?? "no due date"
            return success("Added reminder '\(title)' to built-in reminders — id: \(item.id), due: \(dueText), priority: \(OrganizerArgs.priorityLabel(priority)).", "Added built-in reminder \"\(title)\"")

        case "update", "edit", "change", "reschedule", "rename", "set_due", "move":
            guard !targetQuery.isEmpty else { return failure("Give a reminder id, title, match, or query to update.") }
            let titleCandidate: String? = {
                if let newTitleArg { return newTitleArg }
                if !cleanID.isEmpty || explicitTarget != nil { return titleArg }
                return nil
            }()
            let dateRaw = args["due_date"] ?? args["date"] ?? args["due"] ?? args["when"]
            let timeRaw = args["due_time"] ?? args["time"]
            let hasDateInput = !OrganizerArgs.clean(dateRaw).isEmpty || !OrganizerArgs.clean(timeRaw).isEmpty
            let parsedDue = hasDateInput ? OrganizerDateParser.parseDateTime(dateRaw: dateRaw, timeRaw: timeRaw, now: now) : nil
            if hasDateInput && parsedDue == nil {
                return failure("Could not understand due date/time '\(dateRaw ?? "") \(timeRaw ?? "")'.")
            }
            let clearDue = OrganizerArgs.bool(args["clear_due"]) == true
            let priority: Int?
            if let rawPriority = args["priority"], !OrganizerArgs.clean(rawPriority).isEmpty {
                guard let parsed = OrganizerArgs.priority(rawPriority) else { return failure("Unknown priority '\(rawPriority)'. Use high, medium, low, or none.") }
                priority = parsed
            } else {
                priority = nil
            }
            let notes = args["notes"] ?? args["note"]
            let requestedList = OrganizerArgs.clean(args["list"]).nilIfEmpty
                ?? OrganizerArgs.clean(args["list_name"]).nilIfEmpty
            let completed = OrganizerArgs.bool(args["completed"])
            let hasChange = titleCandidate != nil || parsedDue != nil || clearDue || priority != nil || notes != nil || requestedList != nil || completed != nil
            guard hasChange else { return failure("No changes supplied. Add title/new_title, date, time, notes, priority, list, completed, or clear_due.") }

            if useApple {
                guard let rem = await appleReminder(matching: targetQuery, includeCompleted: true) else {
                    return failure("No Apple Reminder matches '\(targetQuery)'. Use action=list to see open reminders and ids.")
                }
                if let list = requestedList {
                    guard let cal = reminderCalendar(named: list) else { return failure("No Apple Reminders list named '\(list)'.") }
                    rem.calendar = cal
                }
                if let titleCandidate { rem.title = titleCandidate }
                if let notes { rem.notes = notes.nilIfEmpty }
                if let priority { rem.priority = priority }
                if let completed { rem.isCompleted = completed }
                if clearDue {
                    rem.dueDateComponents = nil
                } else if let parsedDue {
                    if parsedDue.hasTime {
                        rem.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: parsedDue.date)
                    } else {
                        rem.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day], from: parsedDue.date)
                    }
                }
                do {
                    try store.save(rem, commit: true)
                    _ = await fetchOpenReminders()
                    let finalTitle = rem.title ?? titleCandidate ?? targetQuery
                    let dueText = rem.dueDateComponents.flatMap { Calendar.current.date(from: $0) }.map { OrganizerDateParser.format($0) } ?? "no due date"
                    return success("Updated reminder '\(finalTitle)' in Apple Reminders — id: \(rem.calendarItemIdentifier), due: \(dueText), priority: \(OrganizerArgs.priorityLabel(rem.priority)), completed: \(rem.isCompleted ? "yes" : "no").", "Updated reminder \"\(finalTitle)\"")
                } catch {
                    return failure("Could not update Apple Reminders: \(error.localizedDescription)")
                }
            }

            guard let idx = builtInReminders.firstIndex(where: { item in
                let q = targetQuery.lowercased()
                return item.id.lowercased() == q || item.title.lowercased() == q || item.title.lowercased().contains(q)
            }) else {
                return failure("No built-in reminder matches '\(targetQuery)'. Use action=list to see open reminders and ids.")
            }
            if let titleCandidate { builtInReminders[idx].title = titleCandidate }
            if let notes { builtInReminders[idx].notes = notes }
            if let priority { builtInReminders[idx].priority = priority }
            if let requestedList { builtInReminders[idx].listName = requestedList }
            if let completed { builtInReminders[idx].isCompleted = completed }
            if clearDue {
                builtInReminders[idx].dueDate = nil
            } else if let parsedDue {
                builtInReminders[idx].dueDate = parsedDue.date
            }
            let updated = builtInReminders[idx]
            saveBuiltInReminders()
            syncBuiltInDisplay()
            let dueText = updated.dueDate.map { OrganizerDateParser.format($0) } ?? "no due date"
            return success("Updated built-in reminder '\(updated.title)' — id: \(updated.id), due: \(dueText), priority: \(OrganizerArgs.priorityLabel(updated.priority)), completed: \(updated.isCompleted ? "yes" : "no").", "Updated reminder \"\(updated.title)\"")

        case "complete", "done", "check", "finish":
            guard !targetQuery.isEmpty else { return failure("Give a reminder id, title, match, or query to complete.") }
            if useApple {
                guard let rem = await appleReminder(matching: targetQuery, includeCompleted: true) else {
                    return failure("No Apple Reminder matches '\(targetQuery)'.")
                }
                rem.isCompleted = true
                do {
                    try store.save(rem, commit: true)
                    _ = await fetchOpenReminders()
                    return success("Marked reminder '\(rem.title ?? targetQuery)' complete in Apple Reminders.", "Completed reminder \"\(rem.title ?? targetQuery)\"")
                } catch {
                    return failure("Could not complete Apple Reminder: \(error.localizedDescription)")
                }
            }
            guard let idx = builtInReminders.firstIndex(where: { item in
                let q = targetQuery.lowercased()
                return item.id.lowercased() == q || item.title.lowercased() == q || item.title.lowercased().contains(q)
            }) else { return failure("No built-in reminder matches '\(targetQuery)'.") }
            builtInReminders[idx].isCompleted = true
            let title = builtInReminders[idx].title
            saveBuiltInReminders()
            syncBuiltInDisplay()
            return success("Marked built-in reminder '\(title)' complete.", "Completed reminder \"\(title)\"")

        case "uncomplete", "reopen", "undo":
            guard !targetQuery.isEmpty else { return failure("Give a reminder id, title, match, or query to reopen.") }
            if useApple {
                guard let rem = await appleReminder(matching: targetQuery, includeCompleted: true) else {
                    return failure("No Apple Reminder matches '\(targetQuery)'.")
                }
                rem.isCompleted = false
                do {
                    try store.save(rem, commit: true)
                    _ = await fetchOpenReminders()
                    return success("Reopened reminder '\(rem.title ?? targetQuery)' in Apple Reminders.", "Reopened reminder \"\(rem.title ?? targetQuery)\"")
                } catch {
                    return failure("Could not reopen Apple Reminder: \(error.localizedDescription)")
                }
            }
            guard let idx = builtInReminders.firstIndex(where: { item in
                let q = targetQuery.lowercased()
                return item.id.lowercased() == q || item.title.lowercased() == q || item.title.lowercased().contains(q)
            }) else { return failure("No built-in reminder matches '\(targetQuery)'.") }
            builtInReminders[idx].isCompleted = false
            let title = builtInReminders[idx].title
            saveBuiltInReminders()
            syncBuiltInDisplay()
            return success("Reopened built-in reminder '\(title)'.", "Reopened reminder \"\(title)\"")

        case "delete", "remove":
            guard !targetQuery.isEmpty else { return failure("Give a reminder id, title, match, or query to delete.") }
            if useApple {
                guard let rem = await appleReminder(matching: targetQuery, includeCompleted: true) else {
                    return failure("No Apple Reminder matches '\(targetQuery)'.")
                }
                let title = rem.title ?? targetQuery
                do {
                    try store.remove(rem, commit: true)
                    _ = await fetchOpenReminders()
                    return success("Deleted reminder '\(title)' from Apple Reminders.", "Deleted reminder \"\(title)\"")
                } catch {
                    return failure("Could not delete Apple Reminder: \(error.localizedDescription)")
                }
            }
            guard let idx = builtInReminders.firstIndex(where: { item in
                let q = targetQuery.lowercased()
                return item.id.lowercased() == q || item.title.lowercased() == q || item.title.lowercased().contains(q)
            }) else { return failure("No built-in reminder matches '\(targetQuery)'.") }
            let title = builtInReminders.remove(at: idx).title
            saveBuiltInReminders()
            syncBuiltInDisplay()
            return success("Deleted built-in reminder '\(title)'.", "Deleted reminder \"\(title)\"")

        default:
            return failure("Unknown action '\(action)'. Use list, create, update, complete, uncomplete, or delete.")
        }
    }

    nonisolated private static func hexString(from nsColor: NSColor?) -> String {
        guard let rgb = nsColor?.usingColorSpace(.sRGB) else { return "#FF9F0A" }
        let r = Int((rgb.redComponent * 255).rounded())
        let g = Int((rgb.greenComponent * 255).rounded())
        let b = Int((rgb.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
