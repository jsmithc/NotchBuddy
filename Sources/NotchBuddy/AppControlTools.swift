import AppKit
import Foundation

/// Buddy harness tool: open, close, or list Mac apps.
@MainActor
enum AppControlTools {
    struct AppTarget: Equatable {
        let name: String
        let bundleID: String
    }

    static let knownApps: [String: AppTarget] = {
        var map: [String: AppTarget] = [:]
        func add(_ keys: [String], name: String, bundleID: String) {
            let target = AppTarget(name: name, bundleID: bundleID)
            for key in keys { map[key.lowercased()] = target }
        }
        add(["Safari"], name: "Safari", bundleID: "com.apple.Safari")
        add(["Calendar"], name: "Calendar", bundleID: "com.apple.iCal")
        add(["Reminders"], name: "Reminders", bundleID: "com.apple.reminders")
        add(["Notes"], name: "Notes", bundleID: "com.apple.Notes")
        add(["Mail"], name: "Mail", bundleID: "com.apple.mail")
        add(["Messages", "iMessage"], name: "Messages", bundleID: "com.apple.MobileSMS")
        add(["Music"], name: "Music", bundleID: "com.apple.Music")
        add(["Finder"], name: "Finder", bundleID: "com.apple.finder")
        add(["System Settings", "System Preferences", "Settings"], name: "System Settings", bundleID: "com.apple.systempreferences")
        add(["Terminal"], name: "Terminal", bundleID: "com.apple.Terminal")
        add(["Calculator", "Calc"], name: "Calculator", bundleID: "com.apple.calculator")
        add(["Preview"], name: "Preview", bundleID: "com.apple.Preview")
        add(["Photos"], name: "Photos", bundleID: "com.apple.Photos")
        add(["Maps"], name: "Maps", bundleID: "com.apple.Maps")
        add(["FaceTime"], name: "FaceTime", bundleID: "com.apple.FaceTime")
        add(["Activity Monitor"], name: "Activity Monitor", bundleID: "com.apple.ActivityMonitor")
        add(["TextEdit"], name: "TextEdit", bundleID: "com.apple.TextEdit")
        add(["App Store"], name: "App Store", bundleID: "com.apple.AppStore")
        add(["Freeform"], name: "Freeform", bundleID: "com.apple.freeform")
        add(["Keynote"], name: "Keynote", bundleID: "com.apple.iWork.Keynote")
        add(["Pages"], name: "Pages", bundleID: "com.apple.iWork.Pages")
        add(["Numbers"], name: "Numbers", bundleID: "com.apple.iWork.Numbers")
        add(["Xcode"], name: "Xcode", bundleID: "com.apple.dt.Xcode")
        add(["Visual Studio Code", "VS Code", "VSCode", "Code"], name: "Visual Studio Code", bundleID: "com.microsoft.VSCode")
        add(["Cursor"], name: "Cursor", bundleID: "com.todesktop.230313mzl4w4u92")
        add(["Google Chrome", "Chrome"], name: "Google Chrome", bundleID: "com.google.Chrome")
        add(["Firefox"], name: "Firefox", bundleID: "org.mozilla.firefox")
        add(["Slack"], name: "Slack", bundleID: "com.tinyspeck.slackmacgap")
        add(["Discord"], name: "Discord", bundleID: "com.hnc.Discord")
        add(["Spotify"], name: "Spotify", bundleID: "com.spotify.client")
        add(["Notion"], name: "Notion", bundleID: "notion.id")
        add(["Obsidian"], name: "Obsidian", bundleID: "md.obsidian")
        add(["Zoom"], name: "zoom.us", bundleID: "us.zoom.xos")
        add(["1Password"], name: "1Password", bundleID: "com.1password.1password")
        add(["Figma"], name: "Figma", bundleID: "com.figma.Desktop")
        add(["Telegram"], name: "Telegram", bundleID: "ru.keepcoder.Telegram")
        add(["WhatsApp"], name: "WhatsApp", bundleID: "net.whatsapp.WhatsApp")
        add(["NotchBuddy"], name: "NotchBuddy", bundleID: Bundle.main.bundleIdentifier ?? "local.notchbuddy.app")
        return map
    }()

    static func normalizedQuery(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.hasSuffix(".app") { s = String(s.dropLast(4)) }
        if s.hasPrefix("~/") || s.hasPrefix("/") {
            s = URL(fileURLWithPath: (raw as NSString).expandingTildeInPath).deletingPathExtension().lastPathComponent.lowercased()
        }
        return s
    }

    static func canonicalTarget(for raw: String) -> AppTarget? {
        let q = normalizedQuery(raw)
        guard !q.isEmpty else { return nil }
        if let known = knownApps[q] { return known }
        if raw.contains("."), !raw.contains("/") {
            return AppTarget(name: raw, bundleID: raw)
        }
        return nil
    }

    static func isSelfTarget(_ raw: String) -> Bool {
        let q = normalizedQuery(raw)
        let ownName = (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "NotchBuddy").lowercased()
        let ownBundle = (Bundle.main.bundleIdentifier ?? "local.notchbuddy.app").lowercased()
        if q == ownName || q == "notchbuddy" || q == ownBundle { return true }
        if let target = canonicalTarget(for: raw), target.bundleID.lowercased() == ownBundle { return true }
        return false
    }

    static func isSelf(_ app: NSRunningApplication) -> Bool {
        if app.processIdentifier == ProcessInfo.processInfo.processIdentifier { return true }
        let ownBundle = (Bundle.main.bundleIdentifier ?? "local.notchbuddy.app").lowercased()
        if (app.bundleIdentifier ?? "").lowercased() == ownBundle { return true }
        let ownName = (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "NotchBuddy").lowercased()
        return (app.localizedName ?? "").lowercased() == ownName && app.processIdentifier != ProcessInfo.processInfo.processIdentifier
    }

    static func matchingRunningApps(for raw: String) -> [NSRunningApplication] {
        let q = normalizedQuery(raw)
        guard !q.isEmpty else { return [] }
        let canonical = canonicalTarget(for: raw)
        return NSWorkspace.shared.runningApplications.filter { app in
            guard !isSelf(app) else { return false }
            let bundle = (app.bundleIdentifier ?? "").lowercased()
            let name = (app.localizedName ?? "").lowercased()
            if let canonical, bundle == canonical.bundleID.lowercased() { return true }
            if bundle == q || name == q { return true }
            if let canonical, name == canonical.name.lowercased() { return true }
            return false
        }
    }

    /// Finds an installed app by name, path, or bundle id. Never launches anything.
    static func resolveAppURL(for raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let expanded = (trimmed as NSString).expandingTildeInPath
        if expanded.hasPrefix("/") {
            let url = URL(fileURLWithPath: expanded)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        if trimmed.contains(".app") {
            let name = trimmed.hasSuffix(".app") ? trimmed : trimmed + ".app"
            if let found = searchInstalledApp(named: name) { return found }
        }
        if let target = canonicalTarget(for: trimmed) {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: target.bundleID) {
                return url
            }
        }
        if let running = NSWorkspace.shared.runningApplications.first(where: {
            !isSelf($0) && (($0.localizedName ?? "").lowercased() == normalizedQuery(trimmed))
        }), let bundleURL = running.bundleURL {
            return bundleURL
        }
        return searchInstalledApp(named: trimmed)
    }

    private static func searchInstalledApp(named raw: String) -> URL? {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.lowercased().hasSuffix(".app") { name += ".app" }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let roots: [URL] = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/Applications/Utilities", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications/Utilities", isDirectory: true),
            URL(fileURLWithPath: "/System/Library/CoreServices", isDirectory: true),
            home.appendingPathComponent("Applications", isDirectory: true)
        ]
        for root in roots {
            if let direct = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                if let hit = direct.first(where: { $0.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame }) {
                    return hit
                }
            }
        }
        return nil
    }

    // MARK: - Tool handler

    private static func failure(_ message: String) -> ToolExecutionResult {
        ToolExecutionResult(output: "App error: \(message)", event: ToolEvent(toolName: "manage_app", summary: message, succeeded: false))
    }

    private static func success(_ output: String, _ summary: String) -> ToolExecutionResult {
        ToolExecutionResult(output: output, event: ToolEvent(toolName: "manage_app", summary: summary, succeeded: true))
    }

    /// Waits briefly while still pumping the current run loop, so app lifecycle events arrive.
    private static func pause(_ seconds: TimeInterval) {
        CFRunLoopRunInMode(.defaultMode, seconds, false)
    }

    static func handle(arguments args: [String: String]) async -> ToolExecutionResult {
        let action = OrganizerArgs.clean(args["action"]).lowercased()
        let query = OrganizerArgs.clean(args["app"]).nilIfEmpty
            ?? OrganizerArgs.clean(args["name"]).nilIfEmpty
            ?? OrganizerArgs.clean(args["bundle_id"]).nilIfEmpty
            ?? OrganizerArgs.clean(args["application"]).nilIfEmpty
            ?? ""
        let force = OrganizerArgs.bool(args["force"]) == true

        switch action {
        case "list", "running", "apps":
            let apps = NSWorkspace.shared.runningApplications
                .filter { !isSelf($0) && $0.activationPolicy != .prohibited }
                .sorted { ($0.localizedName ?? "").localizedCaseInsensitiveCompare($1.localizedName ?? "") == .orderedAscending }
            guard !apps.isEmpty else { return success("No other apps are running.", "Listed running apps (0)") }
            let unique = apps.prefix(40).map { app in
                let active = app.isActive ? " · active" : ""
                return "- \(app.localizedName ?? "Unknown") [\(app.bundleIdentifier ?? "no bundle id")]\(active)"
            }
            return success("Running apps (\(unique.count)):\n" + unique.joined(separator: "\n"), "Listed running apps (\(unique.count))")

        case "open", "launch", "start":
            guard !query.isEmpty else { return failure("Give an app name or bundle id, for example app='Safari'.") }
            if isSelfTarget(query) {
                NSApp.activate(ignoringOtherApps: true)
                return success("Brought NotchBuddy to the front.", "Focused NotchBuddy")
            }
            if let running = matchingRunningApps(for: query).first {
                running.activate(options: [.activateAllWindows])
                return success("\(running.localizedName ?? query) is already running. Brought it to the front.", "Focused \(running.localizedName ?? query)")
            }
            guard let url = resolveAppURL(for: query) else {
                return failure("Could not find an app named '\(query)'.")
            }
            // Ask LaunchServices to open the app. Do not wait on its completion handler:
            // macOS can omit that callback for simple or non-Cocoa bundles.
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in }
            var openedApp: NSRunningApplication?
            for _ in 0..<20 {
                openedApp = matchingRunningApps(for: url.path).first ?? matchingRunningApps(for: query).first
                if openedApp != nil { break }
                pause(0.1)
            }
            let openedName = openedApp?.localizedName
                ?? canonicalTarget(for: query)?.name
                ?? url.deletingPathExtension().lastPathComponent
            if openedApp != nil {
                return success("Opened \(openedName).", "Opened \(openedName)")
            }
            return success("Opening \(openedName).", "Opening \(openedName)")

        case "close", "quit", "exit":
            guard !query.isEmpty else { return failure("Give an app name or bundle id, for example app='Safari'.") }
            if isSelfTarget(query) {
                return failure("I won't close NotchBuddy while I'm running inside it.")
            }
            let matches = matchingRunningApps(for: query)
            guard !matches.isEmpty else {
                return failure("\(query) is not running.")
            }
            let names = matches.map { $0.localizedName ?? query }
            for app in matches { _ = app.terminate() }
            var allClosed = true
            for _ in 0..<20 {
                if matches.allSatisfy({ $0.isTerminated }) { break }
                pause(0.1)
            }
            var forced: [String] = []
            var stillRunning: [String] = []
            for app in matches where !app.isTerminated {
                if force, app.forceTerminate() {
                    forced.append(app.localizedName ?? query)
                    for _ in 0..<8 {
                        if app.isTerminated { break }
                        pause(0.1)
                    }
                }
                if !app.isTerminated {
                    allClosed = false
                    stillRunning.append(app.localizedName ?? query)
                }
            }
            let closedNames = matches.filter { $0.isTerminated && !forced.contains($0.localizedName ?? query) }.map { $0.localizedName ?? query }
            if allClosed {
                let label = names.joined(separator: ", ")
                let msg = forced.isEmpty ? "Closed \(label)." : "Force closed \(label)."
                return success(msg, forced.isEmpty ? "Closed \(label)" : "Force closed \(label)")
            }
            let remaining = stillRunning.joined(separator: ", ")
            if force {
                return failure("Could not force close \(remaining). It may need attention in its own window.")
            }
            let closedNote = closedNames.isEmpty ? "" : " Closed \(closedNames.joined(separator: ", "))."
            return failure("Asked \(remaining) to close, but it is still running. Use force='true' to force quit.\(closedNote)")

        default:
            return failure("Unknown action '\(action)'. Use open, close, or list.")
        }
    }
}
