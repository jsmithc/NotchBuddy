import Foundation

struct SlashCommand: Identifiable, Equatable, Sendable {
    let name: String
    let argsHint: String
    let summary: String
    let icon: String

    var id: String { name }
    var token: String { "/" + name }
    var usage: String { argsHint.isEmpty ? token : "\(token) \(argsHint)" }
}

enum SlashCommands {
    static let all: [SlashCommand] = [
        SlashCommand(name: "help", argsHint: "", summary: "Show all slash commands", icon: "questionmark.circle"),
        SlashCommand(name: "new", argsHint: "", summary: "Start a new conversation", icon: "plus.bubble"),
        SlashCommand(name: "clear", argsHint: "", summary: "Clear this conversation", icon: "trash"),
        SlashCommand(name: "effort", argsHint: "<low|med|high>", summary: "Set Local/Lapis context to 1/4, 1/2, or full", icon: "gauge.with.dots.needle.67percent"),
        SlashCommand(name: "time", argsHint: "", summary: "Show current date and time", icon: "clock"),
        SlashCommand(name: "clipboard", argsHint: "", summary: "Read clipboard text", icon: "doc.on.clipboard"),
        SlashCommand(name: "search", argsHint: "<query>", summary: "Search the web", icon: "globe"),
        SlashCommand(name: "fetch", argsHint: "<url>", summary: "Read a webpage", icon: "link"),
        SlashCommand(name: "screen", argsHint: "", summary: "Look at your screen", icon: "display"),
        SlashCommand(name: "calc", argsHint: "<expression>", summary: "Calculate a math expression", icon: "plus.forwardslash.minus"),
        SlashCommand(name: "timer", argsHint: "<minutes>", summary: "Start a timer", icon: "timer"),
        SlashCommand(name: "mute", argsHint: "", summary: "Mute system audio", icon: "speaker.slash.fill"),
        SlashCommand(name: "unmute", argsHint: "", summary: "Unmute system audio", icon: "speaker.wave.2.fill"),
        SlashCommand(name: "brief", argsHint: "", summary: "Run your Morning Brief now", icon: "sun.horizon.fill"),
        SlashCommand(name: "automations", argsHint: "", summary: "List scheduled automations", icon: "clock.badge.checkmark"),
        SlashCommand(name: "meeting", argsHint: "", summary: "Show your next calendar meeting", icon: "calendar.badge.clock"),
        SlashCommand(name: "remind", argsHint: "<text>", summary: "Add a reminder (Apple or built-in)", icon: "checklist"),
        SlashCommand(name: "snap", argsHint: "<left|right|max>", summary: "Move the front window", icon: "macwindow"),
        SlashCommand(name: "remember", argsHint: "<fact>", summary: "Save a fact to Buddy memory", icon: "brain"),
        SlashCommand(name: "memory", argsHint: "", summary: "List saved Buddy memories", icon: "brain"),
        SlashCommand(name: "skills", argsHint: "", summary: "Show Buddy skills and examples", icon: "sparkles")
    ]

    /// Commands that match the unfinished command token typed at the start of the draft.
    /// Completions stop once the user types a space (arguments begin).
    static func matches(for draft: String) -> [SlashCommand] {
        let leadingTrimmed = draft.drop(while: { $0 == " " || $0 == "\t" })
        guard leadingTrimmed.first == "/" else { return [] }
        let body = String(leadingTrimmed.dropFirst())
        guard !body.contains(where: { $0.isWhitespace }) else { return [] }
        let query = body.lowercased()
        if query.isEmpty { return all }
        let prefixMatches = all.filter { $0.name.hasPrefix(query) }
        let exactMatches = prefixMatches.filter { $0.name == query }
        let rest = prefixMatches.filter { $0.name != query }
        return exactMatches + rest
    }

    static func completedText(for command: SlashCommand) -> String {
        command.token + " "
    }

    static func command(from draft: String) -> (command: SlashCommand, args: String)? {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("/") else { return nil }
        let rest = trimmed.dropFirst()
        let parts = rest.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard let first = parts.first else { return nil }
        let name = String(first).lowercased()
        guard let cmd = all.first(where: { $0.name == name }) else { return nil }
        let args = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
        return (cmd, args)
    }

    static func helpText() -> String {
        let lines = all.map { command in
            let usage = command.argsHint.isEmpty ? command.token : "\(command.token) \(command.argsHint)"
            return "- `\(usage)` — \(command.summary)"
        }
        return "**Slash commands**\n" + lines.joined(separator: "\n") + "\n\nYou can also ask me in normal words — I can use tools for the same actions."
    }
}

/// Pure selection state for slash-command autocomplete. Kept separate from AppKit so it can be verified.
struct SlashCompletionState: Equatable {
    private(set) var options: [SlashCommand] = []
    private(set) var selectedIndex: Int?

    var selectedCommand: SlashCommand? {
        guard let selectedIndex, options.indices.contains(selectedIndex) else { return nil }
        return options[selectedIndex]
    }

    mutating func update(draft: String) {
        let newOptions = SlashCommands.matches(for: draft)
        if newOptions != options {
            options = newOptions
            selectedIndex = nil
        } else if let selectedIndex, !options.indices.contains(selectedIndex) {
            self.selectedIndex = nil
        }
    }

    mutating func moveRight() {
        guard !options.isEmpty else { return }
        if let selectedIndex {
            self.selectedIndex = (selectedIndex + 1) % options.count
        } else {
            selectedIndex = 0
        }
    }

    mutating func moveLeft() {
        guard !options.isEmpty else { return }
        if let selectedIndex {
            self.selectedIndex = (selectedIndex - 1 + options.count) % options.count
        } else {
            selectedIndex = options.count - 1
        }
    }

}

enum SlashCommandOutcome: Equatable {
    case notACommand
    case handled
    case newSession(UUID)
}
