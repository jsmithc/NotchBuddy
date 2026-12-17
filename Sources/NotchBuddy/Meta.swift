import AppKit
import Foundation

struct BuddySkill: Identifiable, Equatable {
    let id: String
    let name: String
    let summary: String
    let example: String
    let icon: String
}

/// Built-in skills that Buddy can use from chat, with one example prompt each.
enum BuddySkillLibrary {
    static let all: [BuddySkill] = [
        BuddySkill(id: "web", name: "Web search & reading", summary: "Search the live web and read a page.", example: "\"Search for the latest macOS release notes\"", icon: "globe"),
        BuddySkill(id: "screen", name: "Look at your screen", summary: "See the current screen, OCR text, and frontmost app.", example: "\"What is this error on my screen?\"", icon: "display"),
        BuddySkill(id: "math", name: "Calculator & time", summary: "Exact math and the current date and time.", example: "\"/calc 18% of 240\"", icon: "plus.forwardslash.minus"),
        BuddySkill(id: "mac", name: "Mac actions", summary: "Mute audio, start timers, open links, copy text, snap the front window, and open or close apps.", example: "\"/snap left\", \"open Safari\", or \"close Notes\"", icon: "macwindow"),
        BuddySkill(id: "calendar", name: "Calendar & meetings", summary: "Read events, add events, move events, or delete events. Uses Apple Calendar if connected, built-in calendar if not.", example: "\"/meeting\" or \"add lunch tomorrow at noon\"", icon: "calendar"),
        BuddySkill(id: "reminders", name: "Reminders", summary: "List, add, reschedule, rename, complete, or delete reminders. Uses Apple Reminders if connected, built-in reminders if not.", example: "\"/remind call the dentist tomorrow\"", icon: "checklist"),
        BuddySkill(id: "memory", name: "Long-term memory", summary: "Save, list, and forget facts you want Buddy to keep.", example: "\"/remember I prefer short answers\"", icon: "brain"),
        BuddySkill(id: "automations", name: "Scheduled automations", summary: "Create, edit, pause, or delete recurring briefings and prompts.", example: "\"Every weekday at 8:00 send me a morning brief\"", icon: "clock.badge.checkmark"),
        BuddySkill(id: "style", name: "Buddy style design", summary: "Design and equip a new animated companion style.", example: "\"Be a neon cyber fox\"", icon: "paintbrush"),
        BuddySkill(id: "commands", name: "Slash commands", summary: "Run built-in chat actions with / commands from chat or tools.", example: "\"/help\"", icon: "terminal"),
        BuddySkill(id: "clipboard", name: "Clipboard", summary: "Read the copied text and reuse it in chat.", example: "\"/clipboard\" or \"summarize what I copied\"", icon: "doc.on.clipboard")
    ]

    static func helpText() -> String {
        let lines = all.map { skill in
            "- **\(skill.name)** — \(skill.summary) Example: \(skill.example)"
        }
        return "**Buddy skills**\n" + lines.joined(separator: "\n")
    }
}

enum WhatsNew {
    static let version = "2.3.3"
    static let highlights: [(title: String, detail: String)] = [
        ("Assistant mode", "Chat mode is now Assistant mode. The name shows what Buddy can do: talk, use tools, and finish everyday tasks."),
        ("Reminders with Apple or built-in storage", "Buddy can list, add, change, complete, reopen, and delete reminders. It uses Apple Reminders when connected and built-in reminders when not."),
        ("Calendar with Apple or built-in storage", "Buddy can list, add, move, rename, and delete events with the same date, time, notes, and location fields."),
        ("Open and close apps", "Buddy can open, close, or list Mac apps. Ask for a close with force if an app is stuck."),
        ("Clear Buddy chat layout", "The New chat and Expand pill sits above the conversation. Messages never scroll under it."),
        ("Slash commands everywhere", "Type / in home quick chat or full Buddy chat. Tab completes the first option, arrows choose, Enter sends what you typed."),
        ("Buddy memory and automations", "Ask Buddy to remember facts or run recurring briefings. Manage them in Customize."),
        ("General settings & updates", "Customize → General has version, update status, automatic checks, install, and release notes.")
    ]
}

@MainActor
enum StyleShare {
    static func summary(prefs: BuddyPreferences) -> String {
        if let style = prefs.activeCustomStyle {
            return """
            Buddy style: \(style.name)
            Shape: \(style.bodyShape.rawValue)
            Colors: \(style.primaryHex), \(style.accentHex)
            Pattern: \(style.pattern.rawValue) (\(style.patternHex))
            Top feature: \(style.topFeature.rawValue)
            Side feature: \(style.sideFeature.rawValue)
            Muzzle: \(style.muzzle.rawValue)
            Eyes: \(style.eyeStyle.rawValue)
            Motion: \(style.motion.rawValue) · \(style.animSpeed.rawValue)
            Aura: \(style.aura.rawValue)
            """
        }
        return "Buddy style: \(prefs.buddyPetKind.rawValue)\nAccessory: \(prefs.buddyAccessory.rawValue)\nColor: \(prefs.buddyPetColor.rawValue)"
    }

    static func issueURL(prefs: BuddyPreferences) -> URL? {
        let name = prefs.activeCustomStyle?.name ?? prefs.buddyPetKind.rawValue
        var components = URLComponents(string: "https://github.com/jsmithc/NotchBuddy/issues/new")
        components?.queryItems = [
            URLQueryItem(name: "template", value: "style_share.yml"),
            URLQueryItem(name: "title", value: "Style: \(name)"),
            URLQueryItem(name: "body", value: "\(summary(prefs: prefs))\n\nPrompt I used:\n")
        ]
        return components?.url
    }
}
