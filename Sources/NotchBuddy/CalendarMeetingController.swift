import AppKit
import EventKit
import Foundation
import Observation
import SwiftUI

struct UpcomingMeeting: Identifiable, Equatable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let calendarColorHex: String
    let joinURL: URL?
    let location: String?
    var notes: String? = nil
    var isAllDay: Bool = false
    var calendarName: String? = nil

    var calendarColor: Color {
        Self.parseHexColor(calendarColorHex) ?? .cyan
    }

    private static func parseHexColor(_ hex: String) -> Color? {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard clean.count == 6, let val = UInt64(clean, radix: 16) else { return nil }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }

    func minutesUntilStart(now: Date = Date()) -> Int {
        Int(ceil(startDate.timeIntervalSince(now) / 60.0))
    }

    func isHappeningNow(now: Date = Date()) -> Bool {
        now >= startDate && now < endDate
    }

    func wingCountdown(now: Date = Date()) -> String {
        if isHappeningNow(now: now) { return "Now" }
        let mins = max(0, minutesUntilStart(now: now))
        if mins == 0 { return "Now" }
        if mins < 60 { return "\(mins)m" }
        return "\(mins / 60)h"
    }

    var shortTitle: String {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.count <= 14 { return clean }
        return String(clean.prefix(13)).trimmingCharacters(in: .whitespaces) + "…"
    }

    var joinButtonTitle: String {
        guard let host = joinURL?.host?.lowercased() else { return "Join" }
        if host.contains("zoom.us") { return "Join Zoom" }
        if host.contains("meet.google.com") { return "Join Meet" }
        if host.contains("teams.microsoft") || host.contains("teams.live") { return "Join Teams" }
        if host.contains("webex.com") { return "Join Webex" }
        if host.contains("facetime.apple.com") { return "FaceTime" }
        if host.contains("discord") { return "Discord" }
        return "Join Call"
    }

    func formattedTimeRange() -> String {
        if isAllDay {
            let df = DateFormatter()
            df.dateFormat = "MMM d"
            return "All day · \(df.string(from: startDate))"
        }
        let df = DateFormatter()
        df.dateFormat = UserDefaults.standard.bool(forKey: "nb.calendarUse24Hour") ? "H:mm" : "h:mm a"
        return "\(df.string(from: startDate)) – \(df.string(from: endDate))"
    }
}

/// Local macOS EventKit calendar controller with a persistent built-in fallback.
/// Apple Calendar is used when connected; the built-in calendar is used otherwise.
/// Never prompts for permission at launch — users connect explicitly from Settings.
@MainActor
@Observable
final class CalendarMeetingController {
    var isAuthorized: Bool = false
    var statusMessage: String = "Connect Apple Calendar to show upcoming meetings in your notch wing."
    var imminentMeeting: UpcomingMeeting?
    var nextTodayMeeting: UpcomingMeeting?
    var todayEvents: [UpcomingMeeting] = []
    var showPreflightPill: Bool = false

    var onPreflightChanged: (() -> Void)?
    var usingBuiltIn: Bool { forcedBuiltIn || !isAuthorized }

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private let forcedBuiltIn: Bool
    @ObservationIgnored private let builtInFileURL: URL
    @ObservationIgnored private let persistBuiltIn: Bool
    @ObservationIgnored private var builtInEvents: [BuiltInCalendarEvent] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var storeObserver: NSObjectProtocol?

    init(useBuiltInOnly: Bool = false, builtInFileURL: URL? = nil) {
        self.forcedBuiltIn = useBuiltInOnly
        let verify = ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] == "1"
        self.builtInFileURL = builtInFileURL ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/NotchBuddy/built-in-calendar.json")
        self.persistBuiltIn = builtInFileURL != nil || !verify
        if persistBuiltIn { loadBuiltInEvents() }
        if forcedBuiltIn {
            isAuthorized = false
            statusMessage = "Using built-in calendar. Connect Apple Calendar anytime to sync events."
        } else {
            checkAuthorizationStatus()
        }
        if forcedBuiltIn || !isAuthorized {
            refresh()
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
            statusMessage = "Using built-in calendar. Connect Apple Calendar anytime to sync events."
            return
        }
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess, .authorized:
            isAuthorized = true
            statusMessage = "Calendar connected · upcoming meetings appear 10 min before start."
        case .denied, .restricted:
            isAuthorized = false
            statusMessage = "Apple Calendar access denied. Using built-in calendar. Enable NotchBuddy in System Settings → Privacy & Security → Calendars to sync."
        case .notDetermined, .writeOnly:
            isAuthorized = false
            statusMessage = "Using built-in calendar. Connect Apple Calendar for Next-Up meeting countdowns & 1-click Join."
        @unknown default:
            isAuthorized = false
        }
    }

    func requestAccess() {
        guard !forcedBuiltIn else { return }
        store.requestFullAccessToEvents { @Sendable [weak self] granted, error in
            let failure = error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.checkAuthorizationStatus()
                if granted {
                    self.startMonitoring()
                    if !self.isAuthorized { self.scheduleAuthorizationRecheck() }
                } else if let failure {
                    self.statusMessage = "Calendar access unavailable: \(failure). Using built-in calendar."
                    self.refresh()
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

    func openCalendarSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    func togglePreflightPill() {
        guard imminentMeeting != nil || nextTodayMeeting != nil else { return }
        showPreflightPill.toggle()
        onPreflightChanged?()
    }

    func dismissPreflightPill() {
        if showPreflightPill {
            showPreflightPill = false
            onPreflightChanged?()
        }
    }

    func join(_ meeting: UpcomingMeeting) {
        if let url = meeting.joinURL {
            NSWorkspace.shared.open(url)
            dismissPreflightPill()
        }
    }

    private func startMonitoring() {
        refresh()
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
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
            isAuthorized = false
        } else {
            checkAuthorizationStatus()
        }
        if ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] == "1", isAuthorized, !todayEvents.isEmpty { return }

        let now = Date()
        let storedLookAhead = UserDefaults.standard.integer(forKey: "nb.calendarLookAheadHours")
        let lookAheadHours = storedLookAhead > 0 ? min(max(storedLookAhead, 1), 24) : 14
        let endOfDay = Calendar.current.date(byAdding: .hour, value: lookAheadHours, to: now) ?? now.addingTimeInterval(Double(lookAheadHours) * 3600)

        if usingBuiltIn {
            let mapped = builtInEvents
                .filter { $0.endDate > now && $0.startDate < endOfDay }
                .sorted { $0.startDate < $1.startDate }
                .map { ev in
                    let join = Self.extractMeetingURL(url: nil, location: ev.location, notes: ev.notes)
                    return UpcomingMeeting(
                        id: ev.id,
                        title: ev.title,
                        startDate: ev.startDate,
                        endDate: ev.endDate,
                        calendarColorHex: "#FF453A",
                        joinURL: join,
                        location: ev.location.isEmpty ? nil : ev.location,
                        notes: ev.notes.isEmpty ? nil : ev.notes,
                        isAllDay: ev.isAllDay,
                        calendarName: "Built-in"
                    )
                }
            apply(mapped, now: now)
            return
        }

        let lookback = now.addingTimeInterval(-45 * 60)
        let includeOngoing = UserDefaults.standard.object(forKey: "nb.calendarIncludeOngoing") as? Bool ?? true
        let predicate = store.predicateForEvents(withStart: lookback, end: endOfDay, calendars: nil)
        let events = store.events(matching: predicate)
            .filter { $0.endDate > now && $0.startDate < endOfDay && (includeOngoing || $0.startDate >= now) }
            .sorted { $0.startDate < $1.startDate }

        let mapped: [UpcomingMeeting] = events.map { ev in
            let hex = Self.hexString(from: ev.calendar.color)
            let join = Self.extractMeetingURL(url: ev.url, location: ev.location, notes: ev.notes)
            return UpcomingMeeting(
                id: ev.eventIdentifier ?? "\(ev.title ?? "evt")-\(ev.startDate.timeIntervalSince1970)",
                title: ev.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? ev.title! : "Untitled Event",
                startDate: ev.startDate,
                endDate: ev.endDate,
                calendarColorHex: hex,
                joinURL: join,
                location: ev.location,
                notes: ev.notes,
                isAllDay: ev.isAllDay,
                calendarName: ev.calendar.title
            )
        }
        apply(mapped, now: now)
    }

    private func apply(_ mapped: [UpcomingMeeting], now: Date) {
        todayEvents = mapped
        nextTodayMeeting = mapped.first

        // Surface in wing when starting within 10 minutes or currently happening
        let imminent = mapped.first { meeting in
            let mins = meeting.startDate.timeIntervalSince(now) / 60.0
            return mins <= 10.0 && meeting.endDate > now
        }
        imminentMeeting = imminent
        if imminent == nil && showPreflightPill {
            showPreflightPill = false
            onPreflightChanged?()
        }
    }

    func summaryForBrief() -> String {
        guard isAuthorized else { return "" }
        if todayEvents.isEmpty { return "Apple Calendar: No upcoming events today." }
        let lines = todayEvents.prefix(8).map { ev in
            let join = ev.joinURL != nil ? " [has meeting link]" : ""
            return "- \(ev.formattedTimeRange()): \(ev.title)\(join)"
        }
        return "Apple Calendar (\(todayEvents.count) upcoming today):\n" + lines.joined(separator: "\n")
    }

    // MARK: - Built-in calendar persistence

    private func loadBuiltInEvents() {
        guard let data = try? Data(contentsOf: builtInFileURL),
              let decoded = try? JSONDecoder().decode([BuiltInCalendarEvent].self, from: data) else { return }
        builtInEvents = decoded
    }

    @discardableResult
    private func saveBuiltInEvents() -> Bool {
        guard persistBuiltIn else { return true }
        let dir = builtInFileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let data = try JSONEncoder().encode(builtInEvents)
            try data.write(to: builtInFileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private func readStoredBuiltInEvents() -> [BuiltInCalendarEvent]? {
        guard persistBuiltIn else { return builtInEvents }
        guard let data = try? Data(contentsOf: builtInFileURL),
              let decoded = try? JSONDecoder().decode([BuiltInCalendarEvent].self, from: data) else { return nil }
        return decoded
    }

    private func calendarReceipt(
        id: String, title: String, start: Date, end: Date, isAllDay: Bool,
        location: String, notes: String, source: String
    ) -> String {
        let range = OrganizerDateParser.formatRange(start: start, end: end, isAllDay: isAllDay)
        var parts = ["id: \(id)", range, "location: \(location.isEmpty ? "none" : location)"]
        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanNotes.isEmpty { parts.append("notes: \(cleanNotes)") }
        return "Verified receipt (read back from \(source)): '\(title)' — " + parts.joined(separator: ", ") + "."
    }

    private func calendarFieldIssues(
        actualTitle: String, actualStart: Date, actualEnd: Date, actualAllDay: Bool,
        actualLocation: String, actualNotes: String, actualCalendarName: String? = nil,
        expectedTitle: String? = nil, expectedStart: Date? = nil, expectedEnd: Date? = nil,
        expectedAllDay: Bool? = nil, expectedLocation: String? = nil, expectedNotes: String? = nil,
        expectedCalendarName: String? = nil
    ) -> [String] {
        var issues: [String] = []
        if let expectedTitle, actualTitle != expectedTitle {
            issues.append("title is '\(actualTitle)', expected '\(expectedTitle)'")
        }
        if let expectedStart, abs(actualStart.timeIntervalSince(expectedStart)) > 2 {
            issues.append("start time did not match")
        }
        if let expectedEnd, abs(actualEnd.timeIntervalSince(expectedEnd)) > 2 {
            issues.append("end time did not match")
        }
        if let expectedAllDay, actualAllDay != expectedAllDay {
            issues.append("all-day is \(actualAllDay ? "yes" : "no")")
        }
        if let expectedLocation, actualLocation.trimmingCharacters(in: .whitespacesAndNewlines) != expectedLocation.trimmingCharacters(in: .whitespacesAndNewlines) {
            issues.append("location did not match")
        }
        if let expectedNotes, actualNotes.trimmingCharacters(in: .whitespacesAndNewlines) != expectedNotes.trimmingCharacters(in: .whitespacesAndNewlines) {
            issues.append("notes did not match")
        }
        if let expectedCalendarName, (actualCalendarName ?? "").caseInsensitiveCompare(expectedCalendarName) != .orderedSame {
            issues.append("calendar is '\(actualCalendarName ?? "none")', expected '\(expectedCalendarName)'")
        }
        return issues
    }

    private func readBackAppleEvent(id: String, start: Date, end: Date) -> EKEvent? {
        guard !id.isEmpty else { return nil }
        store.reset()
        let windowStart = start.addingTimeInterval(-2 * 86400)
        let windowEnd = max(start, end).addingTimeInterval(2 * 86400)
        let events = store.events(matching: store.predicateForEvents(withStart: windowStart, end: windowEnd, calendars: nil))
        return events.first { $0.eventIdentifier == id }
    }

    // MARK: - Buddy harness tool: manage_calendar

    private func appleEvent(matching query: String, id: String, now: Date) -> EKEvent? {
        if !id.isEmpty, let byID = store.event(withIdentifier: id) { return byID }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return nil }
        let start = now.addingTimeInterval(-2 * 86400)
        let end = now.addingTimeInterval(120 * 86400)
        let events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .sorted { abs($0.startDate.timeIntervalSince(now)) < abs($1.startDate.timeIntervalSince(now)) }
        let lower = q.lowercased()
        return events.first { ($0.title ?? "").lowercased() == lower }
            ?? events.first { ($0.title ?? "").lowercased().contains(lower) }
    }

    private func builtInEvent(matching query: String, id: String, now: Date) -> BuiltInCalendarEvent? {
        if !id.isEmpty, let byID = builtInEvents.first(where: { $0.id.lowercased() == id.lowercased() }) { return byID }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return nil }
        let sorted = builtInEvents.sorted { abs($0.startDate.timeIntervalSince(now)) < abs($1.startDate.timeIntervalSince(now)) }
        return sorted.first(where: { $0.title.lowercased() == q })
            ?? sorted.first(where: { $0.title.lowercased().contains(q) })
    }

    private func appleCalendar(named name: String) -> EKCalendar? {
        let calendars = store.calendars(for: .event)
        return calendars.first { $0.title.caseInsensitiveCompare(name) == .orderedSame }
            ?? calendars.first { $0.calendarIdentifier == name }
    }

    private func combine(day: Date, time: (hour: Int, minute: Int)) -> Date {
        let cal = Calendar.current
        return cal.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day) ?? day
    }

    private func eventListLine(id: String, title: String, start: Date, end: Date, isAllDay: Bool, location: String?, notes: String?, source: String) -> String {
        var parts: [String] = [OrganizerDateParser.formatRange(start: start, end: end, isAllDay: isAllDay)]
        if let location, !location.isEmpty { parts.append("location: \(location)") }
        if let notes, !notes.isEmpty { parts.append("notes: \(String(notes.prefix(120)))") }
        if !source.isEmpty { parts.append(source) }
        return "- [id: \(id)] \(title) — \(parts.joined(separator: " · "))"
    }

    /// Unified `manage_calendar` handler. Uses Apple Calendar when connected, else the built-in calendar.
    func handleTool(arguments args: [String: String], now: Date = Date()) -> ToolExecutionResult {
        checkAuthorizationStatus()
        let useApple = !forcedBuiltIn && isAuthorized
        let action = OrganizerArgs.clean(args["action"]).lowercased()
        let cleanID = OrganizerArgs.clean(args["id"])
        let titleArg = OrganizerArgs.clean(args["title"]).nilIfEmpty
            ?? OrganizerArgs.clean(args["name"]).nilIfEmpty
            ?? OrganizerArgs.clean(args["event"]).nilIfEmpty
        let explicitTarget = OrganizerArgs.clean(args["match"]).nilIfEmpty
            ?? OrganizerArgs.clean(args["query"]).nilIfEmpty
            ?? OrganizerArgs.clean(args["current_title"]).nilIfEmpty
        let newTitleArg = OrganizerArgs.clean(args["new_title"]).nilIfEmpty
        let targetQuery = cleanID.isEmpty ? (explicitTarget ?? titleArg ?? "") : cleanID

        func failure(_ message: String) -> ToolExecutionResult {
            ToolExecutionResult(
                output: "Calendar error: \(message)",
                event: ToolEvent(toolName: "manage_calendar", summary: message, succeeded: false)
            )
        }
        func success(_ output: String, _ summary: String) -> ToolExecutionResult {
            ToolExecutionResult(output: output, event: ToolEvent(toolName: "manage_calendar", summary: summary, succeeded: true))
        }

        switch action {
        case "list", "open", "query":
            let start = now.addingTimeInterval(-86400)
            let end = now.addingTimeInterval(30 * 86400)
            let listQuery = targetQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if useApple {
                let allEvents = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
                    .filter { $0.endDate > start && $0.startDate < end }
                    .sorted { $0.startDate < $1.startDate }
                let filtered = listQuery.isEmpty ? allEvents : allEvents.filter { ev in
                    let hay = [ev.title ?? "", ev.location ?? "", ev.notes ?? "", ev.calendar.title, ev.eventIdentifier ?? ""].joined(separator: " ").lowercased()
                    return hay.contains(listQuery)
                }
                let events = Array(filtered.prefix(30))
                if events.isEmpty { return success(listQuery.isEmpty ? "Apple Calendar has no events in the next 30 days." : "Apple Calendar has no events matching '\(targetQuery)' in the next 30 days.", "Listed calendar events (0)") }
                let lines = events.map { ev in
                    eventListLine(
                        id: ev.eventIdentifier ?? "",
                        title: ev.title ?? "Untitled Event",
                        start: ev.startDate,
                        end: ev.endDate,
                        isAllDay: ev.isAllDay,
                        location: ev.location,
                        notes: ev.notes,
                        source: ev.calendar.title
                    )
                }
                return success("Apple Calendar — \(events.count) event\(events.count == 1 ? "" : "s") in the next 30 days:\n" + lines.joined(separator: "\n"), "Listed calendar events (\(events.count))")
            }
            let allBuiltIn = builtInEvents
                .filter { $0.endDate > start && $0.startDate < end }
                .sorted { $0.startDate < $1.startDate }
            let filteredBuiltIn = listQuery.isEmpty ? allBuiltIn : allBuiltIn.filter { ev in
                [ev.title, ev.location ?? "", ev.notes ?? "", ev.id].joined(separator: " ").lowercased().contains(listQuery)
            }
            let events = Array(filteredBuiltIn.prefix(30))
            if events.isEmpty { return success(listQuery.isEmpty ? "The built-in calendar has no events in the next 30 days. Ask me to add one." : "The built-in calendar has no events matching '\(targetQuery)' in the next 30 days.", "Listed calendar events (0)") }
            let lines = events.map { ev in
                eventListLine(id: ev.id, title: ev.title, start: ev.startDate, end: ev.endDate, isAllDay: ev.isAllDay, location: ev.location, notes: ev.notes, source: "Built-in")
            }
            return success("Built-in calendar — \(events.count) event\(events.count == 1 ? "" : "s") in the next 30 days:\n" + lines.joined(separator: "\n"), "Listed built-in events (\(events.count))")

        case "create", "add", "new":
            guard let title = titleArg else { return failure("Title is required.") }
            let dateRaw = args["start_date"] ?? args["date"] ?? args["start"] ?? args["when"]
            let timeRaw = args["start_time"] ?? args["time"]
            let hasStartInput = !OrganizerArgs.clean(dateRaw).isEmpty || !OrganizerArgs.clean(timeRaw).isEmpty
            guard hasStartInput, let parsedStart = OrganizerDateParser.parseDateTime(dateRaw: dateRaw, timeRaw: timeRaw, now: now) else {
                return failure("Start is required. Use date=YYYY-MM-DD or today/tomorrow/weekday and time=HH:MM or 9:30 AM.")
            }
            let forcedAllDay = OrganizerArgs.bool(args["all_day"]) == true
            let isAllDay = forcedAllDay || !parsedStart.hasTime
            let cal = Calendar.current
            let startDate: Date = isAllDay ? cal.startOfDay(for: parsedStart.date) : parsedStart.date
            let durationMinutes = OrganizerArgs.int(args["duration_minutes"]) ?? OrganizerArgs.int(args["duration"])
            var endDate: Date
            let endRaw = OrganizerArgs.clean(args["end"]).nilIfEmpty
            let endDateRaw = OrganizerArgs.clean(args["end_date"]).nilIfEmpty
            let endTimeRaw = OrganizerArgs.clean(args["end_time"]).nilIfEmpty

            if isAllDay {
                if let endDateRaw, let parsedEndDay = OrganizerDateParser.parseDay(endDateRaw, now: now, calendar: cal) {
                    let endDay = cal.startOfDay(for: parsedEndDay)
                    endDate = cal.date(byAdding: .day, value: 1, to: endDay) ?? endDay.addingTimeInterval(86400)
                } else {
                    endDate = cal.date(byAdding: .day, value: 1, to: startDate) ?? startDate.addingTimeInterval(86400)
                }
                if endDate <= startDate { endDate = cal.date(byAdding: .day, value: 1, to: startDate) ?? startDate.addingTimeInterval(86400) }
            } else if let endRaw {
                if let endTimeOnly = OrganizerDateParser.parseTime(endRaw),
                   OrganizerDateParser.parseDay(partialDatePrefix(endRaw), now: now, calendar: cal) == nil {
                    endDate = combine(day: startDate, time: endTimeOnly)
                } else {
                    guard let parsedEnd = OrganizerDateParser.parseDateTime(dateRaw: endRaw, timeRaw: nil, now: now, calendar: cal) else {
                        return failure("Could not understand end '\(endRaw)'. Use end_time=HH:MM, end_date=YYYY-MM-DD, or duration_minutes.")
                    }
                    endDate = parsedEnd.date
                    if !parsedEnd.hasTime {
                        // Date-only end: keep the same start time as the event.
                        let startComps = cal.dateComponents([.hour, .minute], from: startDate)
                        endDate = combine(day: parsedEnd.date, time: (startComps.hour ?? 9, startComps.minute ?? 0))
                    }
                }
                if endDate <= startDate {
                    endDate = cal.date(byAdding: .day, value: 1, to: endDate) ?? endDate.addingTimeInterval(86400)
                }
            } else if let endDateRaw, let endDay = OrganizerDateParser.parseDay(endDateRaw, now: now, calendar: cal) {
                if let endTimeRaw, let t = OrganizerDateParser.parseTime(endTimeRaw) {
                    endDate = combine(day: endDay, time: t)
                } else {
                    let startComps = cal.dateComponents([.hour, .minute], from: startDate)
                    endDate = combine(day: endDay, time: (startComps.hour ?? 9, startComps.minute ?? 0))
                }
                if endDate <= startDate { endDate = cal.date(byAdding: .day, value: 1, to: endDate) ?? endDate.addingTimeInterval(86400) }
            } else if let endTimeRaw, let t = OrganizerDateParser.parseTime(endTimeRaw) {
                endDate = combine(day: startDate, time: t)
                if endDate <= startDate { endDate = cal.date(byAdding: .day, value: 1, to: endDate) ?? endDate.addingTimeInterval(86400) }
            } else {
                let minutes = max(1, min(durationMinutes ?? 60, 7 * 24 * 60))
                endDate = startDate.addingTimeInterval(Double(minutes) * 60)
            }
            guard endDate > startDate else { return failure("End time must be after the start time.") }
            let notes = OrganizerArgs.clean(args["notes"]).nilIfEmpty ?? OrganizerArgs.clean(args["note"])
            let location = OrganizerArgs.clean(args["location"]).nilIfEmpty ?? OrganizerArgs.clean(args["where"])
            let requestedCalendar = OrganizerArgs.clean(args["calendar"]).nilIfEmpty ?? OrganizerArgs.clean(args["calendar_name"]).nilIfEmpty

            if useApple {
                let calendar: EKCalendar?
                if let requestedCalendar {
                    guard let matched = appleCalendar(named: requestedCalendar) else {
                        return failure("No Apple Calendar named '\(requestedCalendar)'. Omit calendar to use the default calendar.")
                    }
                    calendar = matched
                } else {
                    calendar = store.defaultCalendarForNewEvents
                }
                guard let targetCalendar = calendar else { return failure("No Apple Calendar is available to save to.") }
                let ev = EKEvent(eventStore: store)
                ev.title = title
                ev.startDate = startDate
                ev.endDate = endDate
                ev.isAllDay = isAllDay
                ev.notes = notes.nilIfEmpty
                ev.location = location.nilIfEmpty
                ev.calendar = targetCalendar
                do {
                    try store.save(ev, span: .thisEvent, commit: true)
                    let identifier = ev.eventIdentifier ?? ""
                    guard let stored = readBackAppleEvent(id: identifier, start: startDate, end: endDate) else {
                        return failure("Apple Calendar did not return the new event '\(title)' after save. The save may have failed silently.")
                    }
                    let issues = calendarFieldIssues(
                        actualTitle: stored.title ?? "", actualStart: stored.startDate ?? .distantPast,
                        actualEnd: stored.endDate ?? .distantPast, actualAllDay: stored.isAllDay,
                        actualLocation: stored.location ?? "", actualNotes: stored.notes ?? "",
                        actualCalendarName: stored.calendar?.title,
                        expectedTitle: title, expectedStart: startDate, expectedEnd: endDate,
                        expectedAllDay: isAllDay, expectedLocation: location, expectedNotes: notes,
                        expectedCalendarName: targetCalendar.title
                    )
                    guard issues.isEmpty else {
                        return failure("Apple Calendar read-back did not match the new event: \(issues.joined(separator: "; ")).")
                    }
                    refresh()
                    let receipt = calendarReceipt(
                        id: stored.eventIdentifier ?? identifier, title: stored.title ?? "",
                        start: stored.startDate ?? startDate, end: stored.endDate ?? endDate,
                        isAllDay: stored.isAllDay, location: stored.location ?? "", notes: stored.notes ?? "",
                        source: "Apple Calendar"
                    )
                    return success("Added event '\(title)' to Apple Calendar (\(targetCalendar.title)).\n\(receipt)", "Added event \"\(title)\" — verified")
                } catch {
                    return failure("Could not save to Apple Calendar: \(error.localizedDescription)")
                }
            }

            let previousBuiltIn = builtInEvents
            let event = BuiltInCalendarEvent(
                title: title,
                startDate: startDate,
                endDate: endDate,
                notes: notes,
                location: location,
                isAllDay: isAllDay,
                createdAt: now
            )
            builtInEvents.append(event)
            guard saveBuiltInEvents() else {
                builtInEvents = previousBuiltIn
                refresh()
                return failure("Could not write the new event to built-in calendar storage.")
            }
            guard let storedList = readStoredBuiltInEvents() else {
                builtInEvents = previousBuiltIn
                refresh()
                return failure("Could not read built-in calendar storage to verify the new event.")
            }
            guard let stored = storedList.first(where: { $0.id == event.id }) else {
                builtInEvents = previousBuiltIn
                refresh()
                return failure("The new event '\(title)' was not found in built-in calendar storage after save.")
            }
            let issues = calendarFieldIssues(
                actualTitle: stored.title, actualStart: stored.startDate, actualEnd: stored.endDate,
                actualAllDay: stored.isAllDay, actualLocation: stored.location, actualNotes: stored.notes,
                expectedTitle: title, expectedStart: startDate, expectedEnd: endDate,
                expectedAllDay: isAllDay, expectedLocation: location, expectedNotes: notes
            )
            guard issues.isEmpty else {
                builtInEvents = previousBuiltIn
                refresh()
                return failure("Built-in calendar storage read-back did not match the new event: \(issues.joined(separator: "; ")).")
            }
            refresh()
            let receipt = calendarReceipt(
                id: stored.id, title: stored.title, start: stored.startDate, end: stored.endDate,
                isAllDay: stored.isAllDay, location: stored.location, notes: stored.notes,
                source: "built-in calendar storage"
            )
            return success("Added event '\(title)' to the built-in calendar.\n\(receipt)", "Added built-in event \"\(title)\" — verified")

        case "update", "edit", "change", "move", "reschedule", "rename":
            guard !targetQuery.isEmpty else { return failure("Give an event id, title, match, or query to update.") }
            let titleCandidate: String? = {
                if let newTitleArg { return newTitleArg }
                if !cleanID.isEmpty || explicitTarget != nil { return titleArg }
                return nil
            }()
            let cal = Calendar.current
            let hasStartDate = !OrganizerArgs.clean(args["start_date"] ?? args["date"] ?? args["start"] ?? args["when"]).isEmpty
            let hasStartTime = !OrganizerArgs.clean(args["start_time"] ?? args["time"]).isEmpty
            let hasEndInput = !OrganizerArgs.clean(args["end"] ?? args["end_date"] ?? args["end_time"]).isEmpty
            let hasDuration = OrganizerArgs.int(args["duration_minutes"] ?? args["duration"]) != nil
            let hasNotes = args["notes"] != nil || args["note"] != nil
            let hasLocation = args["location"] != nil || args["where"] != nil
            let hasAllDay = OrganizerArgs.bool(args["all_day"]) != nil
            let requestedCalendar = OrganizerArgs.clean(args["calendar"]).nilIfEmpty ?? OrganizerArgs.clean(args["calendar_name"]).nilIfEmpty
            guard titleCandidate != nil || hasStartDate || hasStartTime || hasEndInput || hasDuration || hasNotes || hasLocation || hasAllDay || requestedCalendar != nil else {
                return failure("No changes supplied. Add title/new_title, date, time, end_time, duration_minutes, notes, location, calendar, or all_day.")
            }

            if useApple {
                guard let ev = appleEvent(matching: targetQuery, id: cleanID, now: now) else {
                    return failure("No Apple Calendar event matches '\(targetQuery)'. Use action=list to see upcoming events and ids.")
                }
                let oldStart = ev.startDate ?? now
                let oldEnd = ev.endDate ?? oldStart.addingTimeInterval(3600)
                let oldDuration = max(60, oldEnd.timeIntervalSince(oldStart))
                if let requestedCalendar {
                    guard let matched = appleCalendar(named: requestedCalendar) else { return failure("No Apple Calendar named '\(requestedCalendar)'.") }
                    ev.calendar = matched
                }
                if let titleCandidate { ev.title = titleCandidate }
                if let notes = args["notes"] ?? args["note"] { ev.notes = notes.nilIfEmpty }
                if let location = args["location"] ?? args["where"] { ev.location = location.nilIfEmpty }
                if let allDay = OrganizerArgs.bool(args["all_day"]) { ev.isAllDay = allDay }
                var newStart = oldStart
                var newEnd = oldEnd
                if !hasStartDate && !hasStartTime && !hasEndInput && !hasDuration {
                    if let allDay = OrganizerArgs.bool(args["all_day"]), allDay {
                        newStart = cal.startOfDay(for: oldStart)
                        newEnd = cal.date(byAdding: .day, value: 1, to: newStart) ?? newStart.addingTimeInterval(86400)
                        ev.isAllDay = true
                    } else if let allDay = OrganizerArgs.bool(args["all_day"]), !allDay {
                        ev.isAllDay = false
                        newStart = cal.date(byAdding: .hour, value: 9, to: cal.startOfDay(for: oldStart)) ?? oldStart
                        newEnd = newStart.addingTimeInterval(max(oldDuration, 3600))
                    }
                } else {
                    let startRaw = args["start_date"] ?? args["date"] ?? args["start"] ?? args["when"]
                    let timeRaw = args["start_time"] ?? args["time"]
                    let explicitAllDay = OrganizerArgs.bool(args["all_day"])
                    if let startRaw = OrganizerArgs.clean(startRaw).nilIfEmpty {
                        if let timeOnly = OrganizerDateParser.parseTime(startRaw), OrganizerDateParser.parseDay(partialDatePrefix(startRaw), now: now, calendar: cal) == nil {
                            newStart = combine(day: oldStart, time: timeOnly)
                        } else if let parsed = OrganizerDateParser.parseDateTime(dateRaw: startRaw, timeRaw: timeRaw, now: now, calendar: cal) {
                            if parsed.hasTime {
                                newStart = parsed.date
                            } else {
                                let comps = cal.dateComponents([.hour, .minute], from: oldStart)
                                newStart = combine(day: parsed.date, time: (comps.hour ?? 9, comps.minute ?? 0))
                            }
                        } else {
                            return failure("Could not understand start date/time '\(startRaw) \(timeRaw ?? "")'.")
                        }
                    } else if let timeRaw = OrganizerArgs.clean(timeRaw).nilIfEmpty {
                        guard let t = OrganizerDateParser.parseTime(timeRaw) else { return failure("Could not understand start time '\(timeRaw)'.") }
                        newStart = combine(day: oldStart, time: t)
                    }
                    if let explicitAllDay {
                        ev.isAllDay = explicitAllDay
                        if explicitAllDay {
                            newStart = cal.startOfDay(for: newStart)
                            newEnd = cal.date(byAdding: .day, value: 1, to: newStart) ?? newStart.addingTimeInterval(86400)
                        }
                    }
                    if !(ev.isAllDay) {
                        let computed = computedEnd(start: newStart, oldStart: oldStart, oldEnd: oldEnd, args: args, now: now, calendar: cal)
                        if let computed {
                            newEnd = computed
                        } else if let error = endParseError(args: args, start: newStart, now: now, calendar: cal) {
                            return failure(error)
                        } else {
                            newEnd = newStart.addingTimeInterval(oldDuration)
                        }
                    }
                }
                if newEnd <= newStart { newEnd = newStart.addingTimeInterval(max(60, oldDuration)) }
                ev.startDate = newStart
                ev.endDate = newEnd
                let identifier = ev.eventIdentifier ?? ""
                let finalTitle = ev.title ?? titleCandidate ?? targetQuery
                let finalAllDay = ev.isAllDay
                let finalLocation = ev.location ?? ""
                let finalNotes = ev.notes ?? ""
                let finalCalendarName = ev.calendar?.title
                do {
                    try store.save(ev, span: .thisEvent, commit: true)
                    guard let stored = readBackAppleEvent(id: identifier, start: newStart, end: newEnd) else {
                        return failure("Apple Calendar did not return the updated event '\(finalTitle)' after save. The update may have failed silently.")
                    }
                    let issues = calendarFieldIssues(
                        actualTitle: stored.title ?? "", actualStart: stored.startDate ?? .distantPast,
                        actualEnd: stored.endDate ?? .distantPast, actualAllDay: stored.isAllDay,
                        actualLocation: stored.location ?? "", actualNotes: stored.notes ?? "",
                        actualCalendarName: stored.calendar?.title,
                        expectedTitle: finalTitle, expectedStart: newStart, expectedEnd: newEnd,
                        expectedAllDay: finalAllDay, expectedLocation: finalLocation, expectedNotes: finalNotes,
                        expectedCalendarName: finalCalendarName
                    )
                    guard issues.isEmpty else {
                        return failure("Apple Calendar read-back did not match the update: \(issues.joined(separator: "; ")).")
                    }
                    refresh()
                    let receipt = calendarReceipt(
                        id: stored.eventIdentifier ?? identifier, title: stored.title ?? finalTitle,
                        start: stored.startDate ?? newStart, end: stored.endDate ?? newEnd,
                        isAllDay: stored.isAllDay, location: stored.location ?? "", notes: stored.notes ?? "",
                        source: "Apple Calendar"
                    )
                    return success("Updated event '\(stored.title ?? finalTitle)' in Apple Calendar (id: \(stored.eventIdentifier ?? identifier)).\n\(receipt)", "Updated event \"\(stored.title ?? finalTitle)\" — verified")
                } catch {
                    return failure("Could not update Apple Calendar event: \(error.localizedDescription)")
                }
            }

            guard let idx = builtInEvents.firstIndex(where: { event in
                let q = targetQuery.lowercased()
                return event.id.lowercased() == q || event.title.lowercased() == q || event.title.lowercased().contains(q)
            }) else {
                return failure("No built-in calendar event matches '\(targetQuery)'. Use action=list to see upcoming events and ids.")
            }
            var ev = builtInEvents[idx]
            if let titleCandidate { ev.title = titleCandidate }
            if let notes = args["notes"] ?? args["note"] { ev.notes = notes }
            if let location = args["location"] ?? args["where"] { ev.location = location }
            let oldStart = ev.startDate
            let oldEnd = ev.endDate
            let oldDuration = max(60, oldEnd.timeIntervalSince(oldStart))
            let startRaw = args["start_date"] ?? args["date"] ?? args["start"] ?? args["when"]
            let timeRaw = args["start_time"] ?? args["time"]
            if let startRaw = OrganizerArgs.clean(startRaw).nilIfEmpty {
                if let timeOnly = OrganizerDateParser.parseTime(startRaw), OrganizerDateParser.parseDay(partialDatePrefix(startRaw), now: now, calendar: cal) == nil {
                    ev.startDate = combine(day: oldStart, time: timeOnly)
                    ev.isAllDay = false
                } else if let parsed = OrganizerDateParser.parseDateTime(dateRaw: startRaw, timeRaw: timeRaw, now: now, calendar: cal) {
                    if parsed.hasTime {
                        ev.startDate = parsed.date
                        ev.isAllDay = false
                    } else {
                        let comps = cal.dateComponents([.hour, .minute], from: oldStart)
                        ev.startDate = combine(day: parsed.date, time: (comps.hour ?? 9, comps.minute ?? 0))
                    }
                } else {
                    return failure("Could not understand start date/time '\(startRaw) \(timeRaw ?? "")'.")
                }
            } else if let timeRaw = OrganizerArgs.clean(timeRaw).nilIfEmpty {
                guard let t = OrganizerDateParser.parseTime(timeRaw) else { return failure("Could not understand start time '\(timeRaw)'.") }
                ev.startDate = combine(day: oldStart, time: t)
                ev.isAllDay = false
            }
            if let allDay = OrganizerArgs.bool(args["all_day"]) {
                ev.isAllDay = allDay
                if allDay {
                    ev.startDate = cal.startOfDay(for: ev.startDate)
                    ev.endDate = cal.date(byAdding: .day, value: 1, to: ev.startDate) ?? ev.startDate.addingTimeInterval(86400)
                }
            }
            if !ev.isAllDay {
                if let computed = computedEnd(start: ev.startDate, oldStart: oldStart, oldEnd: oldEnd, args: args, now: now, calendar: cal) {
                    ev.endDate = computed
                } else if let error = endParseError(args: args, start: ev.startDate, now: now, calendar: cal) {
                    return failure(error)
                } else {
                    ev.endDate = ev.startDate.addingTimeInterval(oldDuration)
                }
            }
            if ev.endDate <= ev.startDate { ev.endDate = ev.startDate.addingTimeInterval(max(3600, oldDuration)) }
            let previousBuiltIn = builtInEvents
            let updatedID = ev.id
            builtInEvents[idx] = ev
            guard saveBuiltInEvents() else {
                builtInEvents = previousBuiltIn
                refresh()
                return failure("Could not write the event update to built-in calendar storage.")
            }
            guard let storedList = readStoredBuiltInEvents() else {
                builtInEvents = previousBuiltIn
                refresh()
                return failure("Could not read built-in calendar storage to verify the update.")
            }
            guard let updated = storedList.first(where: { $0.id == updatedID }) else {
                builtInEvents = previousBuiltIn
                refresh()
                return failure("The updated event was not found in built-in calendar storage after save.")
            }
            let issues = calendarFieldIssues(
                actualTitle: updated.title, actualStart: updated.startDate, actualEnd: updated.endDate,
                actualAllDay: updated.isAllDay, actualLocation: updated.location, actualNotes: updated.notes,
                expectedTitle: ev.title, expectedStart: ev.startDate, expectedEnd: ev.endDate,
                expectedAllDay: ev.isAllDay, expectedLocation: ev.location, expectedNotes: ev.notes
            )
            guard issues.isEmpty else {
                builtInEvents = previousBuiltIn
                refresh()
                return failure("Built-in calendar storage read-back did not match the update: \(issues.joined(separator: "; ")).")
            }
            refresh()
            let receipt = calendarReceipt(
                id: updated.id, title: updated.title, start: updated.startDate, end: updated.endDate,
                isAllDay: updated.isAllDay, location: updated.location, notes: updated.notes,
                source: "built-in calendar storage"
            )
            return success("Updated built-in event '\(updated.title)'.\n\(receipt)", "Updated event \"\(updated.title)\" — verified")

        case "delete", "remove":
            guard !targetQuery.isEmpty else { return failure("Give an event id, title, match, or query to delete.") }
            if useApple {
                guard let ev = appleEvent(matching: targetQuery, id: cleanID, now: now) else {
                    return failure("No Apple Calendar event matches '\(targetQuery)'.")
                }
                let title = ev.title ?? targetQuery
                let eventID = ev.eventIdentifier ?? ""
                let oldStart = ev.startDate ?? now
                let oldEnd = ev.endDate ?? oldStart.addingTimeInterval(3600)
                do {
                    try store.remove(ev, span: .thisEvent, commit: true)
                    if readBackAppleEvent(id: eventID, start: oldStart, end: oldEnd) != nil {
                        return failure("Apple Calendar still contains event '\(title)' after delete. The delete did not take effect.")
                    }
                    refresh()
                    let receipt = "Verified receipt (read back from Apple Calendar): confirmed missing — id: \(eventID), title: '\(title)'."
                    return success("Deleted event '\(title)' from Apple Calendar.\n\(receipt)", "Deleted event \"\(title)\" — verified")
                } catch {
                    return failure("Could not delete Apple Calendar event: \(error.localizedDescription)")
                }
            }
            guard let idx = builtInEvents.firstIndex(where: { event in
                let q = targetQuery.lowercased()
                return event.id.lowercased() == q || event.title.lowercased() == q || event.title.lowercased().contains(q)
            }) else { return failure("No built-in calendar event matches '\(targetQuery)'.") }
            let previousBuiltIn = builtInEvents
            let deleted = builtInEvents.remove(at: idx)
            guard saveBuiltInEvents() else {
                builtInEvents = previousBuiltIn
                refresh()
                return failure("Could not write the event delete to built-in calendar storage.")
            }
            guard let storedList = readStoredBuiltInEvents() else {
                builtInEvents = previousBuiltIn
                refresh()
                return failure("Could not read built-in calendar storage to verify the delete.")
            }
            if storedList.contains(where: { $0.id == deleted.id }) {
                builtInEvents = previousBuiltIn
                refresh()
                return failure("Built-in calendar storage still contains '\(deleted.title)' after delete. The delete did not take effect.")
            }
            refresh()
            let receipt = "Verified receipt (read back from built-in calendar storage): confirmed missing — id: \(deleted.id), title: '\(deleted.title)'."
            return success("Deleted built-in event '\(deleted.title)'.\n\(receipt)", "Deleted event \"\(deleted.title)\" — verified")

        default:
            return failure("Unknown action '\(action)'. Use list, create, update, or delete.")
        }
    }

    private func partialDatePrefix(_ raw: String) -> String {
        // If raw is only a clock time, this returns an empty string so parseDay does not treat it as a date.
        OrganizerDateParser.parseTime(raw) != nil ? "" : raw
    }

    private func computedEnd(start: Date, oldStart: Date, oldEnd: Date, args: [String: String], now: Date, calendar: Calendar) -> Date? {
        let duration = OrganizerArgs.int(args["duration_minutes"] ?? args["duration"])
        let endRaw = OrganizerArgs.clean(args["end"]).nilIfEmpty
        let endDateRaw = OrganizerArgs.clean(args["end_date"]).nilIfEmpty
        let endTimeRaw = OrganizerArgs.clean(args["end_time"]).nilIfEmpty
        if let endRaw {
            if let t = OrganizerDateParser.parseTime(endRaw), endDateRaw == nil, endTimeRaw == nil {
                var d = combine(day: start, time: t)
                if d <= start { d = calendar.date(byAdding: .day, value: 1, to: d) ?? d.addingTimeInterval(86400) }
                return d
            }
            if let parsed = OrganizerDateParser.parseDateTime(dateRaw: endRaw, timeRaw: nil, now: now, calendar: calendar) {
                var d = parsed.date
                if !parsed.hasTime {
                    let comps = calendar.dateComponents([.hour, .minute], from: start)
                    d = combine(day: parsed.date, time: (comps.hour ?? 9, comps.minute ?? 0))
                }
                if d <= start { d = calendar.date(byAdding: .day, value: 1, to: d) ?? d.addingTimeInterval(86400) }
                return d
            }
            return nil
        }
        if endDateRaw != nil || endTimeRaw != nil {
            if let endDateRaw, let endDay = OrganizerDateParser.parseDay(endDateRaw, now: now, calendar: calendar) {
                if let endTimeRaw, let t = OrganizerDateParser.parseTime(endTimeRaw) {
                    var d = combine(day: endDay, time: t)
                    if d <= start { d = calendar.date(byAdding: .day, value: 1, to: d) ?? d.addingTimeInterval(86400) }
                    return d
                }
                let startComps = calendar.dateComponents([.hour, .minute], from: start)
                let time = (startComps.hour ?? 9, startComps.minute ?? 0)
                var d = combine(day: endDay, time: time)
                if d <= start {
                    d = calendar.date(byAdding: .day, value: 1, to: d) ?? d.addingTimeInterval(86400)
                }
                return d
            }
            if let endTimeRaw, let t = OrganizerDateParser.parseTime(endTimeRaw) {
                var d = combine(day: start, time: t)
                if d <= start { d = calendar.date(byAdding: .day, value: 1, to: d) ?? d.addingTimeInterval(86400) }
                return d
            }
        }
        if let duration {
            let minutes = max(1, min(duration, 7 * 24 * 60))
            return start.addingTimeInterval(Double(minutes) * 60)
        }
        return nil
    }

    private func endParseError(args: [String: String], start: Date, now: Date, calendar: Calendar) -> String? {
        let endRaw = OrganizerArgs.clean(args["end"]).nilIfEmpty
        let endDateRaw = OrganizerArgs.clean(args["end_date"]).nilIfEmpty
        let endTimeRaw = OrganizerArgs.clean(args["end_time"]).nilIfEmpty
        if endRaw != nil || endDateRaw != nil || endTimeRaw != nil {
            return "Could not understand the new end time. Use end_time=HH:MM, end_date=YYYY-MM-DD, or duration_minutes."
        }
        return nil
    }

    // MARK: - Meeting Link & Color Extraction

    static func extractMeetingURL(url: URL?, location: String?, notes: String?) -> URL? {
        let meetingHosts = [
            "zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com",
            "webex.com", "facetime.apple.com", "discord.gg", "discord.com/channels",
            "whereby.com", "around.co", "meet.jit.si", "app.slack.com/huddle"
        ]
        if let url, let host = url.host?.lowercased(), meetingHosts.contains(where: { host.contains($0) }) {
            return url
        }
        let haystack = [location, notes].compactMap { $0 }.joined(separator: "\n")
        guard !haystack.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return url
        }
        let matches = detector.matches(in: haystack, options: [], range: NSRange(haystack.startIndex..., in: haystack))
        for match in matches {
            guard let found = match.url, let host = found.host?.lowercased() else { continue }
            if meetingHosts.contains(where: { host.contains($0) }) {
                return found
            }
        }
        return url
    }

    private static func hexString(from nsColor: NSColor?) -> String {
        guard let rgb = nsColor?.usingColorSpace(.sRGB) else { return "#34C7FF" }
        let r = Int((rgb.redComponent * 255).rounded())
        let g = Int((rgb.greenComponent * 255).rounded())
        let b = Int((rgb.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
