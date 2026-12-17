import Foundation

// MARK: - Built-in organizer models (used when Apple Calendar / Reminders are not connected)

struct BuiltInReminder: Codable, Identifiable, Equatable, Sendable {
    let id: String
    var title: String
    var notes: String
    var dueDate: Date?
    var priority: Int
    var isCompleted: Bool
    var listName: String
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        title: String,
        notes: String = "",
        dueDate: Date? = nil,
        priority: Int = 0,
        isCompleted: Bool = false,
        listName: String = "Reminders",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.dueDate = dueDate
        self.priority = priority
        self.isCompleted = isCompleted
        self.listName = listName.isEmpty ? "Reminders" : listName
        self.createdAt = createdAt
    }
}

struct BuiltInCalendarEvent: Codable, Identifiable, Equatable, Sendable {
    let id: String
    var title: String
    var startDate: Date
    var endDate: Date
    var notes: String
    var location: String
    var isAllDay: Bool
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        title: String,
        startDate: Date,
        endDate: Date,
        notes: String = "",
        location: String = "",
        isAllDay: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.notes = notes
        self.location = location
        self.isAllDay = isAllDay
        self.createdAt = createdAt
    }
}

// MARK: - Shared argument + natural date/time helpers

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

enum OrganizerArgs {
    static func bool(_ raw: String?) -> Bool? {
        guard let raw else { return nil }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true", "yes", "1", "on", "y": return true
        case "false", "no", "0", "off", "n": return false
        default: return nil
        }
    }

    static func int(_ raw: String?) -> Int? {
        guard let raw else { return nil }
        return Int(raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// EventKit priority scale: 0 none, 1-4 high, 5 medium, 6-9 low.
    static func priority(_ raw: String?) -> Int? {
        guard let raw else { return nil }
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if clean.isEmpty { return nil }
        switch clean {
        case "none", "no", "normal": return 0
        case "high", "urgent", "important", "top": return 1
        case "medium", "med", "moderate": return 5
        case "low": return 9
        default:
            if let n = Int(clean), (0...9).contains(n) { return n }
            return nil
        }
    }

    static func priorityLabel(_ value: Int) -> String {
        switch value {
        case 0: return "none"
        case 1...4: return "high"
        case 5: return "medium"
        default: return "low"
        }
    }

    static func clean(_ raw: String?) -> String {
        (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum OrganizerDateParser {
    private static let weekdayNames = [
        "sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"
    ]

    static func parseTime(_ raw: String) -> (hour: Int, minute: Int)? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.isEmpty { return nil }
        if s.contains("noon") { return (12, 0) }
        if s.contains("midnight") { return (0, 0) }
        if s.contains("morning") { return (9, 0) }
        if s.contains("afternoon") { return (14, 0) }
        if s.contains("evening") { return (19, 0) }
        if s.contains("night") { return (20, 0) }
        s = s.replacingOccurrences(of: ",", with: " ")
        s = s.replacingOccurrences(of: " at ", with: " ")
        while s.hasPrefix("at ") { s = String(s.dropFirst(3)) }
        while s.hasPrefix("@") { s = String(s.dropFirst()) }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^(\d{1,2})(?::(\d{2}))?\s*(am|pm|a|p)?\.?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let hrRange = Range(match.range(at: 1), in: s) else { return nil }
        guard var hour = Int(s[hrRange]) else { return nil }
        var minute = 0
        if let minRange = Range(match.range(at: 2), in: s), let parsed = Int(s[minRange]) {
            minute = parsed
        }
        var meridiem: String? = nil
        if let meridiemRange = Range(match.range(at: 3), in: s) {
            meridiem = String(s[meridiemRange]).lowercased()
        }
        if let meridiem, !meridiem.isEmpty {
            guard (1...12).contains(hour) else { return nil }
            if meridiem.hasPrefix("p"), hour < 12 { hour += 12 }
            if meridiem.hasPrefix("a"), hour == 12 { hour = 0 }
        }
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return (hour, minute)
    }

    /// Parses a date phrase without a time into the start of that day.
    static func parseDay(_ raw: String, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty else { return nil }
        let startToday = calendar.startOfDay(for: now)
        if s.contains("today") || s.contains("tonight") { return startToday }
        if s.contains("tomorrow") { return calendar.date(byAdding: .day, value: 1, to: startToday) }
        if s.contains("yesterday") { return calendar.date(byAdding: .day, value: -1, to: startToday) }
        if s.contains("next week") { return calendar.date(byAdding: .day, value: 7, to: startToday) }
        if s.contains("next month") { return calendar.date(byAdding: .month, value: 1, to: startToday) }
        if s.contains("next year") { return calendar.date(byAdding: .year, value: 1, to: startToday) }

        let weekday = calendar.component(.weekday, from: now)
        for (index, name) in weekdayNames.enumerated() {
            let short = String(name.prefix(3))
            let hasName = s.range(of: name, options: .regularExpression) != nil
                || s.range(of: "\\b\(short)\\b", options: .regularExpression) != nil
            if hasName {
                let target = index + 1
                var delta = (target - weekday + 7) % 7
                if s.contains("next"), delta == 0 { delta = 7 }
                return calendar.date(byAdding: .day, value: delta, to: startToday)
            }
        }

        if let absolute = parseAbsoluteDate(s, now: now, calendar: calendar) {
            return calendar.startOfDay(for: absolute)
        }
        return nil
    }

    /// Parses a full date/time string, a separate date + time, or natural text like "tomorrow at 9am".
    static func parseDateTime(
        dateRaw: String?,
        timeRaw: String?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> (date: Date, hasTime: Bool)? {
        let dateStr = OrganizerArgs.clean(dateRaw)
        let timeStr = OrganizerArgs.clean(timeRaw)
        if dateStr.isEmpty && timeStr.isEmpty { return nil }

        if dateStr.isEmpty {
            guard let parsedTime = parseTime(timeStr) else { return parseSingle(timeStr, now: now, calendar: calendar) }
            return (date(on: calendar.startOfDay(for: now), hour: parsedTime.hour, minute: parsedTime.minute, calendar: calendar), true)
        }

        if timeStr.isEmpty {
            return parseSingle(dateStr, now: now, calendar: calendar)
        }

        if let day = parseDay(dateStr, now: now, calendar: calendar), let parsedTime = parseTime(timeStr) {
            return (date(on: day, hour: parsedTime.hour, minute: parsedTime.minute, calendar: calendar), true)
        }
        if let full = parseAbsoluteDateTime(dateStr, calendar: calendar), let parsedTime = parseTime(timeStr) {
            let day = calendar.startOfDay(for: full)
            return (date(on: day, hour: parsedTime.hour, minute: parsedTime.minute, calendar: calendar), true)
        }
        return parseSingle(dateStr + " " + timeStr, now: now, calendar: calendar)
    }

    private static func parseSingle(_ raw: String, now: Date, calendar: Calendar) -> (date: Date, hasTime: Bool)? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty else { return nil }
        if s == "now" { return (now, true) }

        // Relative durations: "in 2 hours", "in 30 minutes", "in 3 days".
        if let regex = try? NSRegularExpression(pattern: #"^in\s+(\d+)\s*(minute|min|hour|hr|day|week)s?$"#, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
           let numRange = Range(match.range(at: 1), in: s),
           let unitRange = Range(match.range(at: 2), in: s),
           let amount = Int(s[numRange]) {
            let unit = String(s[unitRange])
            let seconds: TimeInterval
            if unit.hasPrefix("min") { seconds = Double(amount) * 60 }
            else if unit.hasPrefix("h") { seconds = Double(amount) * 3600 }
            else if unit.hasPrefix("day") { seconds = Double(amount) * 86400 }
            else { seconds = Double(amount) * 7 * 86400 }
            return (now.addingTimeInterval(seconds), true)
        }

        if let full = parseAbsoluteDateTime(s, calendar: calendar) {
            return (full, true)
        }

        if let extracted = extractTimeToken(from: s) {
            let remainder = extracted.remainder.trimmingCharacters(in: .whitespacesAndNewlines)
            let day = remainder.isEmpty ? calendar.startOfDay(for: now) : parseDay(remainder, now: now, calendar: calendar)
            if let day {
                return (date(on: day, hour: extracted.time.hour, minute: extracted.time.minute, calendar: calendar), true)
            }
        }

        if let day = parseDay(s, now: now, calendar: calendar) {
            return (day, false)
        }
        return nil
    }

    private static func extractTimeToken(from raw: String) -> (time: (hour: Int, minute: Int), remainder: String)? {
        let patterns = [
            #"(?i)(?:\bat\s+|@\s*)(\d{1,2}(?::\d{2})?\s*(?:am|pm|a|p)?|noon|midnight|morning|afternoon|evening)\b"#,
            #"(?i)\b(\d{1,2}:\d{2}\s*(?:am|pm)?)\b"#,
            #"(?i)\b(\d{1,2}\s*(?:am|pm))\b"#,
            #"(?i)\b(noon|midnight)\b"#
        ]
        let ns = raw as NSString
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: raw, range: NSRange(location: 0, length: ns.length)),
                  let tokenRange = Range(match.range(at: 1), in: raw),
                  let time = parseTime(String(raw[tokenRange])) else { continue }
            let fullRange = Range(match.range, in: raw)!
            var remainder = raw
            remainder.removeSubrange(fullRange)
            remainder = remainder.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (time, remainder)
        }
        return nil
    }

    private static func parseAbsoluteDateTime(_ raw: String, calendar: Calendar) -> Date? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: s) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: s) { return d }
        let formats = [
            "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm",
            "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd h:mm:ss a", "yyyy-MM-dd h:mm a"
        ]
        for format in formats {
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.calendar = calendar
            df.timeZone = calendar.timeZone
            df.dateFormat = format
            if let d = df.date(from: s) { return d }
        }
        return nil
    }

    private static func parseAbsoluteDate(_ raw: String, now: Date, calendar: Calendar) -> Date? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let formatsWithYear = [
            "yyyy-MM-dd", "MM/dd/yyyy", "M/d/yyyy", "M/d/yy",
            "MMMM d, yyyy", "MMM d, yyyy", "MMMM d yyyy", "MMM d yyyy"
        ]
        for format in formatsWithYear {
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.calendar = calendar
            df.timeZone = calendar.timeZone
            df.dateFormat = format
            if let d = df.date(from: s) {
                if !format.contains("yyyy") && !format.contains("yy") { continue }
                return d
            }
        }
        let formatsNoYear = ["MMMM d", "MMM d"]
        for format in formatsNoYear {
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.calendar = calendar
            df.timeZone = calendar.timeZone
            df.dateFormat = format
            if let parsed = df.date(from: s) {
                var comps = calendar.dateComponents([.month, .day], from: parsed)
                comps.year = calendar.component(.year, from: now)
                comps.hour = 12
                if let candidate = calendar.date(from: comps) {
                    let day = calendar.startOfDay(for: candidate)
                    if day < calendar.startOfDay(for: now),
                       let next = calendar.date(byAdding: .year, value: 1, to: day) {
                        return next
                    }
                    return day
                }
            }
        }
        return nil
    }

    private static func date(on day: Date, hour: Int, minute: Int, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    static func format(_ date: Date?, calendar: Calendar = .current) -> String {
        guard let date else { return "no due date" }
        let df = DateFormatter()
        df.calendar = calendar
        df.timeZone = calendar.timeZone
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "MMM d, yyyy 'at' h:mm a"
        return df.string(from: date)
    }

    static func formatRange(start: Date, end: Date, isAllDay: Bool, calendar: Calendar = .current) -> String {
        if isAllDay {
            let df = DateFormatter()
            df.calendar = calendar
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "MMM d, yyyy"
            return "All day \(df.string(from: start))"
        }
        let dayDf = DateFormatter()
        dayDf.calendar = calendar
        dayDf.locale = Locale(identifier: "en_US_POSIX")
        dayDf.dateFormat = "MMM d"
        let timeDf = DateFormatter()
        timeDf.calendar = calendar
        timeDf.locale = Locale(identifier: "en_US_POSIX")
        timeDf.dateFormat = UserDefaults.standard.bool(forKey: "nb.calendarUse24Hour") ? "H:mm" : "h:mm a"
        let sameDay = calendar.isDate(start, inSameDayAs: end)
        if sameDay {
            return "\(dayDf.string(from: start)), \(timeDf.string(from: start)) – \(timeDf.string(from: end))"
        }
        return "\(dayDf.string(from: start)) \(timeDf.string(from: start)) – \(dayDf.string(from: end)) \(timeDf.string(from: end))"
    }
}
