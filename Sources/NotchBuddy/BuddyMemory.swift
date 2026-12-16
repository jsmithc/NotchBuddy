import Foundation
import Observation

/// Small, user-editable long-term memory for Buddy. Facts are stored locally in UserDefaults.
@MainActor
@Observable
final class BuddyMemoryStore {
    private(set) var facts: [String] = []
    @ObservationIgnored private let defaults: UserDefaults
    private let storageKey = "nb.buddyMemoryFacts"
    static let maxFacts = 40
    static let maxLength = 240

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.stringArray(forKey: storageKey) ?? []
        self.facts = saved.map { Self.normalize($0) }.filter { !$0.isEmpty }
    }

    @discardableResult
    func remember(_ raw: String) -> (ok: Bool, message: String) {
        let clean = Self.normalize(raw)
        guard !clean.isEmpty else {
            return (false, "Tell me what to remember. Example: \"remember I prefer short answers\".")
        }
        if facts.contains(where: { $0.lowercased() == clean.lowercased() }) {
            return (true, "I already remember: \(clean)")
        }
        facts.append(clean)
        if facts.count > Self.maxFacts {
            facts.removeFirst(facts.count - Self.maxFacts)
        }
        persist()
        return (true, "Saved to memory: \(clean)")
    }

    @discardableResult
    func forget(_ query: String) -> (ok: Bool, message: String) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else {
            return (false, "Tell me which memory to forget.")
        }
        let before = facts.count
        facts.removeAll { $0.lowercased().contains(q) }
        let removed = before - facts.count
        guard removed > 0 else {
            return (false, "No memory item matched \"\(query)\".")
        }
        persist()
        return (true, removed == 1 ? "Forgot 1 memory item." : "Forgot \(removed) memory items.")
    }

    func remove(at index: Int) {
        guard facts.indices.contains(index) else { return }
        facts.remove(at: index)
        persist()
    }

    func remove(_ fact: String) {
        facts.removeAll { $0 == fact }
        persist()
    }

    func clear() {
        facts.removeAll()
        persist()
    }

    var listText: String {
        guard !facts.isEmpty else {
            return "No saved memories yet. Say \"remember ...\" or use /remember <fact> to add one."
        }
        return "Saved memories:\n" + facts.map { "- \($0)" }.joined(separator: "\n")
    }

    var promptSection: String {
        guard !facts.isEmpty else { return "" }
        return "\n\nLong-term memory (facts the user asked you to remember. Use them naturally. Do not mention the memory list unless the user asks):\n" + facts.map { "- \($0)" }.joined(separator: "\n")
    }

    static func normalize(_ raw: String) -> String {
        let collapsed = raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        if collapsed.count <= maxLength { return collapsed }
        return String(collapsed.prefix(maxLength)).trimmingCharacters(in: .whitespaces) + "…"
    }

    private func persist() {
        defaults.set(facts, forKey: storageKey)
    }
}
