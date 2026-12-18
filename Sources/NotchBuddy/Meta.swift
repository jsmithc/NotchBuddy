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
        BuddySkill(id: "commands", name: "Slash commands", summary: "Run built-in slash commands from Buddy or tools.", example: "\"/help\"", icon: "terminal"),
        BuddySkill(id: "clipboard", name: "Clipboard", summary: "Read the copied text and reuse it in a message.", example: "\"/clipboard\" or \"summarize what I copied\"", icon: "doc.on.clipboard")
    ]

    static func helpText() -> String {
        let lines = all.map { skill in
            "- **\(skill.name)** — \(skill.summary) Example: \(skill.example)"
        }
        return "**Buddy skills**\n" + lines.joined(separator: "\n")
    }
}

enum WhatsNew {
    static let version = "2.4.0"
    static let highlights: [(title: String, detail: String)] = [
        ("Triage Gmail from the notch", "Each unread email in the Gmail tile now has Archive, Mark read, and Draft a reply buttons. Archive works like Gmail's archive and leaves read state alone. Draft a reply opens a Buddy chat with the email without marking it read, and when you say so Buddy saves the reply to Gmail Drafts in the same thread. Nothing is ever sent. Syncing still never changes your mail. Tapping an email opens that exact message in Gmail."),
        ("A better Morning Brief", "The brief now covers today's meetings, reminders due or overdue, mail that matters, and the weather, leading with your top focus. Set a city on the Morning Brief card in Customize → Automations for weather, turn on Read aloud to hear it, and run it any time with /brief."),
        ("Smoother Buddy page", "Opening and closing the Buddy page no longer re-measures the whole page and every chat message on each animation frame. The page is now the same height as the others, the black bar is gone, and the New chat and Expand buttons float over the conversation."),
        ("Pets with more life", "Pip is bigger and redrawn, and follows your cursor, celebrates finished replies, stretches, yawns, and dozes off when things are quiet. Click your pet for different reactions."),
        ("New mascots", "Meet Nightnotch the moon, Ember the drake, and Nox the owl, plus redrawn Mochi, Biscuit, Bloop, and Byte. Ember and Nox replace the Unit-02 and Shinji styles. Nightnotch is the default for new setups."),
        ("Gmail stays unread", "Checking Gmail no longer marks your mail as read. The old sync opened the newest unread emails to show their senders and subjects, and Gmail counted that as reading them, so each refresh marked more of your inbox read. NotchBuddy now opens your inbox read-only and only peeks at headers, so your read and unread state in Gmail never changes."),
        ("Hide the Calendar tab", "Calendar is now a normal tab you can turn off in Customize → Tabs, and hiding it sticks across relaunches. Only Home is always shown."),
        ("Much faster and smoother", "Fixed the lag. The animated Buddy pet was redrawing the whole notch 120 times a second, which pinned a CPU core on the Buddy tab and even while collapsed. Pets now animate from a lightweight renderer, so the Buddy tab uses a small fraction of the CPU and the collapsed notch is close to idle. Long chats also stream faster, music meters no longer redraw everything, and launch no longer scans all of your Library folder."),

        ("Canceled commands stay canceled", "After Cancel on a destructive command card, Buddy stops the command, tells the model not to retry, and acknowledges the cancellation in chat without opening another card. Other tool calls after a cancel are skipped."),
        ("Shell safety for Coder", "Destructive Coder shell actions pause for an in-chat confirmation before running: deleting a project folder, recursive deletes outside build/cache folders, Git reset --hard, clean, restore, force push, sudo, and system file changes. Normal builds and tests run directly."),
        ("Verified receipts for reminders and calendar", "After a reminder or calendar create, rename, or delete, Buddy reads the item back from Apple or built-in storage and shows a verified receipt. Silent save or delete failures now return an error and roll back built-in changes."),
        ("Project folder for Coder chats", "Each Coder chat can pick its own project folder. File tools and shell commands start there instead of the home folder. Casual prompts work without repeating the path."),
        ("Mode-aware context effort", "Assistant uses 8K, 16K, or 32K context for low, med, and high effort. Concise uses 32K, 64K, or 100K. Coder uses 32K, 100K, or 200K. Local and Lapis models use this scale, capped by the model's real context limit and local RAM."),
        ("Reliable multi-step tools", "Buddy chat now replays real assistant tool calls and results in history, keeps the latest trace inside local context, and retries a tool request that returns no call instead of claiming it was done."),
        ("Organizer search", "Calendar list and query actions filter by title, notes, location, or id, so follow-up rename and delete commands find the right Apple or built-in item."),
        ("Assistant everywhere", "The mode picker, sidebar, settings, tool descriptions, and empty states now say Assistant. Old saved default-mode selections open as Assistant."),
        ("Assistant mode", "The default mode is now named Assistant. The name shows what Buddy can do: talk, use tools, and finish everyday tasks."),
        ("Reminders with Apple or built-in storage", "Buddy can list, add, change, complete, reopen, and delete reminders. It uses Apple Reminders when connected and built-in reminders when not."),
        ("Calendar with Apple or built-in storage", "Buddy can list, add, move, rename, and delete events with the same date, time, notes, and location fields."),
        ("Open and close apps", "Buddy can open, close, or list Mac apps. Ask for a close with force if an app is stuck."),
        ("Slash commands everywhere", "Type / in the Home quick conversation or full Buddy conversation. Tab completes the first option, arrows choose, Enter sends what you typed."),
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
