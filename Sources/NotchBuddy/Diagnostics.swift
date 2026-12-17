import AppKit
import Foundation

enum DiagnosticsLog {
    static func logDirectory() -> URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/NotchBuddy", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func logFileURL() -> URL {
        logDirectory().appendingPathComponent("notchbuddy.log")
    }

    static func append(_ message: String) {
        let line = "[\(ISO8601DateFormatter().string(from: Date()))] \(message)\n"
        let url = logFileURL()
        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: url.path), let handle = try? FileHandle(forWritingTo: url) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
                try? handle.close()
            } else {
                try? data.write(to: url, options: .atomic)
            }
        }
        trimIfNeeded(url)
    }

    static func tail(maxCharacters: Int = 2500) -> String {
        guard let text = try? String(contentsOf: logFileURL(), encoding: .utf8), !text.isEmpty else {
            return "(no log entries yet)"
        }
        if text.count <= maxCharacters { return text }
        return "…" + String(text.suffix(maxCharacters))
    }

    private static func trimIfNeeded(_ url: URL) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber, size.intValue > 300_000,
              let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        let keep = String(text.suffix(200_000))
        try? keep.write(to: url, atomically: true, encoding: .utf8)
    }
}

@MainActor
enum DiagnosticsReport {
    static func appVersionString() -> String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "dev"
    }

    static func build(state: BuddyState) -> String {
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let df = ISO8601DateFormatter()
        let meeting = state.calendar.nextTodayMeeting?.title ?? state.calendar.imminentMeeting?.title ?? "none"
        let speech = state.voice.speechAuthorized ? "yes" : "no"
        let mic = state.voice.micAuthorized ? "yes" : "no"
        let ax = state.hud.hasAccessibilityPermission ? "yes" : "no"
        let lines: [String] = [
            "NotchBuddy diagnostics",
            "Version: \(appVersionString())",
            "macOS: \(os)",
            "Generated: \(df.string(from: Date()))",
            "",
            "Provider: \(state.prefs.aiProvider.displayName)",
            "Model: \(state.prefs.aiModel.isEmpty ? "(none)" : state.prefs.aiModel)",
            "Automatic routing: \(state.prefs.automaticBuddyRouting ? "on" : "off")",
            "Local runtime: \(state.prefs.localServerPath.isEmpty ? "(not set)" : state.prefs.localServerPath)",
            "",
            "Permissions",
            "Accessibility (HUD/voice key): \(ax)",
            "Calendar: \(state.calendar.isAuthorized ? "yes" : "no")",
            "Reminders: \(state.reminders.isAuthorized ? "yes" : "no")",
            "Microphone: \(mic)",
            "Speech recognition: \(speech)",
            "Clipboard capture: \(state.clipboard.isCaptureEnabled ? "on" : "off")",
            "",
            "State",
            "Next meeting: \(meeting)",
            "Open reminders: \(state.reminders.incompleteCount)",
            "Saved memories: \(state.memory.facts.count)",
            "Conversation sessions: \(state.aiChat.sessions.count)",
            "Proactive alerts: meeting=\(state.prefs.proactiveMeetingAlert ? "on" : "off"), reminders=\(state.prefs.proactiveReminderAlert ? "on" : "off"), battery=\(state.prefs.proactiveBatteryAlert ? "on" : "off")",
            "",
            "Recent log",
            DiagnosticsLog.tail()
        ]
        return lines.joined(separator: "\n")
    }

    @discardableResult
    static func save(_ report: String) -> URL? {
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        let url = DiagnosticsLog.logDirectory().appendingPathComponent("diagnostics-\(df.string(from: Date())).txt")
        do {
            try report.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    static func copy(_ report: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(report, forType: .string)
    }

    static func revealLogsFolder() {
        NSWorkspace.shared.open(DiagnosticsLog.logDirectory())
    }

    static func openIssuePage() {
        if let url = URL(string: "https://github.com/jsmithc/NotchBuddy/issues/new?template=bug_report.yml") {
            NSWorkspace.shared.open(url)
        }
    }
}
