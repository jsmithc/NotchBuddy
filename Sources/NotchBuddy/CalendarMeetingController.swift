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
        let df = DateFormatter()
        df.dateFormat = UserDefaults.standard.bool(forKey: "nb.calendarUse24Hour") ? "H:mm" : "h:mm a"
        return "\(df.string(from: startDate)) – \(df.string(from: endDate))"
    }
}

/// Local macOS EventKit calendar monitor for the "Next Up" meeting wing and pre-flight Join/Mic/Mirror bar.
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
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess, .authorized:
            isAuthorized = true
            statusMessage = "Calendar connected · upcoming meetings appear 10 min before start."
        case .denied, .restricted:
            isAuthorized = false
            statusMessage = "Calendar access denied. Enable NotchBuddy in System Settings → Privacy & Security → Calendars."
        case .notDetermined, .writeOnly:
            isAuthorized = false
            statusMessage = "Connect Apple Calendar for Next-Up meeting countdowns & 1-click Join."
        @unknown default:
            isAuthorized = false
        }
    }

    func requestAccess() {
        store.requestFullAccessToEvents { @Sendable [weak self] granted, error in
            let failure = error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.checkAuthorizationStatus()
                if granted {
                    self.startMonitoring()
                    if !self.isAuthorized { self.scheduleAuthorizationRecheck() }
                } else if let failure {
                    self.statusMessage = "Calendar access unavailable: \(failure)"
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
        if ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] == "1", isAuthorized, !todayEvents.isEmpty { return }
        checkAuthorizationStatus()
        guard isAuthorized else {
            imminentMeeting = nil
            nextTodayMeeting = nil
            todayEvents = []
            return
        }

        let now = Date()
        let lookback = now.addingTimeInterval(-45 * 60)
        let storedLookAhead = UserDefaults.standard.integer(forKey: "nb.calendarLookAheadHours")
        let lookAheadHours = storedLookAhead > 0 ? min(max(storedLookAhead, 1), 24) : 14
        let includeOngoing = UserDefaults.standard.object(forKey: "nb.calendarIncludeOngoing") as? Bool ?? true
        let endOfDay = Calendar.current.date(byAdding: .hour, value: lookAheadHours, to: now) ?? now.addingTimeInterval(Double(lookAheadHours) * 3600)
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
                location: ev.location
            )
        }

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
