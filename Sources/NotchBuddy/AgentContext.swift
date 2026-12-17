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
    static let defaultMaximumTokens = 204800

    /// Mode defaults: Assistant starts light, Concise starts mid, Coder starts wide.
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

    /// Absolute context target for each mode and effort level.
    /// Assistant stays small for quick everyday chat; Coder and Concise open wide for project work.
    static func targetTokens(persona: AgentPersona, effort: AgentEffort) -> Int {
        switch persona {
        case .assistant:
            switch effort {
            case .low: return 8192
            case .med: return 16384
            case .high: return 32768
            }
        case .concise:
            switch effort {
            case .low: return 32768
            case .med: return 65536
            case .high: return 102400
            }
        case .coder:
            switch effort {
            case .low: return 32768
            case .med: return 102400
            case .high: return 204800
            }
        }
    }

    static func tokens(maximum: Int, persona: AgentPersona, override: AgentEffort?, modelLimit: Int? = nil) -> Int {
        let requestedMax = max(minimumTokens, maximum)
        let effectiveMax = modelLimit.map { max(minimumTokens, min(requestedMax, $0)) } ?? requestedMax
        let selected = effort(for: persona, override: override)
        let target = targetTokens(persona: persona, effort: selected)
        return max(minimumTokens, min(effectiveMax, target))
    }

    /// Respect explicit Lapis model name sizes such as `-64k`, `-128k`, or `-1m`.
    static func nameHintLimit(for modelName: String) -> Int? {
        let parts = modelName.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" || $0 == " " || $0 == "/" })
        for part in parts.reversed() {
            if part.hasSuffix("k"), let count = Int(part.dropLast()), (4...2048).contains(count) {
                return count * 1024
            }
            if part.hasSuffix("m"), let count = Int(part.dropLast()), (1...4).contains(count) {
                return count * 1024 * 1024
            }
        }
        return nil
    }

    /// Keep local context inside a safe RAM budget on 16 GB machines while allowing 200K on larger Macs.
    static func localSafeContextLimit(modelSizeBytes: Int64, physicalMemoryBytes: UInt64, trainedLimit: Int?) -> Int {
        let ramGB = Double(physicalMemoryBytes) / 1_073_741_824
        let modelGB = Double(max(0, modelSizeBytes)) / 1_073_741_824
        let headroom = ramGB - modelGB - 5.0 // leave room for macOS and compute buffers
        let memoryCap: Int = headroom >= 6.0 ? 204800 : (headroom >= 2.0 ? 102400 : 32768)
        let metadataCap = trainedLimit.map { max(minimumTokens, $0) } ?? defaultMaximumTokens
        return max(minimumTokens, min(memoryCap, metadataCap))
    }

    /// Real local model limit from GGUF metadata plus a safe RAM cap, or an explicit Lapis model name hint.
    static func modelLimit(provider: AIProviderKind, localModelPath: String, modelName: String) -> Int? {
        switch provider {
        case .local:
            guard !localModelPath.isEmpty, let trained = LocalModelScanner.ggufContextLength(at: localModelPath) else { return nil }
            let size = (try? FileManager.default.attributesOfItem(atPath: localModelPath)[.size] as? NSNumber)?.int64Value ?? 0
            return localSafeContextLimit(modelSizeBytes: size, physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory, trainedLimit: trained)
        case .lapis:
            return nameHintLimit(for: modelName)
        default:
            return nil
        }
    }

    static func label(tokens: Int) -> String {
        if tokens % 1024 == 0 { return "\(tokens / 1024)K" }
        return String(format: "%.1fK", Double(tokens) / 1024.0)
    }

    static func summary(maximum: Int, persona: AgentPersona, override: AgentEffort?, modelLimit: Int? = nil) -> String {
        let selected = effort(for: persona, override: override)
        let rawMax = max(minimumTokens, maximum)
        let effectiveMax = modelLimit.map { max(minimumTokens, min(rawMax, $0)) } ?? rawMax
        let count = tokens(maximum: maximum, persona: persona, override: override, modelLimit: modelLimit)
        return "\(selected.displayName) · \(label(tokens: count)) of \(label(tokens: effectiveMax))"
    }
}
