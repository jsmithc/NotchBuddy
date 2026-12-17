import Foundation

/// Per-session context effort for Local and Lapis API models.
/// This controls the context window, not a provider-specific hidden-thinking mode.
enum AgentEffort: String, Codable, CaseIterable, Identifiable, Sendable {
    case low
    case med
    case high

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .low: return "Low"
        case .med: return "Med"
        case .high: return "High"
        }
    }

    var numerator: Int {
        switch self {
        case .low: return 1
        case .med: return 1
        case .high: return 1
        }
    }

    var denominator: Int {
        switch self {
        case .low: return 4
        case .med: return 2
        case .high: return 1
        }
    }

    static func parse(_ raw: String) -> AgentEffort? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "low", "l", "1/4", "quarter": return .low
        case "med", "medium", "m", "1/2", "half": return .med
        case "high", "h", "full", "max": return .high
        default: return nil
        }
    }
}

enum AgentContextBudget {
    static let minimumTokens = 4096

    /// Mode defaults: Coder uses the full configured window, Concise half, and Assistant a quarter.
    static func defaultEffort(for persona: AgentPersona) -> AgentEffort {
        switch persona {
        case .assistant: return .low
        case .concise: return .med
        case .coder: return .high
        }
    }

    static func effort(for persona: AgentPersona, override: AgentEffort?) -> AgentEffort {
        override ?? defaultEffort(for: persona)
    }

    static func tokens(maximum: Int, persona: AgentPersona, override: AgentEffort?) -> Int {
        let available = max(minimumTokens, maximum)
        let selected = effort(for: persona, override: override)
        let scaled = available * selected.numerator / selected.denominator
        return max(minimumTokens, min(available, scaled))
    }

    static func label(tokens: Int) -> String {
        if tokens % 1024 == 0 { return "\(tokens / 1024)K" }
        return String(format: "%.1fK", Double(tokens) / 1024.0)
    }

    static func summary(maximum: Int, persona: AgentPersona, override: AgentEffort?) -> String {
        let selected = effort(for: persona, override: override)
        let count = tokens(maximum: maximum, persona: persona, override: override)
        return "\(selected.displayName) · \(label(tokens: count)) of \(label(tokens: max(minimumTokens, maximum)))"
    }
}
