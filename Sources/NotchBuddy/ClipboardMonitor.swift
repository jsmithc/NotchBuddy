import AppKit
import Foundation
import Observation

struct ClipboardEntry: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let timestamp: Date
    var isPinned: Bool = false

    var preview: String {
        text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isURL: Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")
    }
}

@MainActor
@Observable
final class ClipboardMonitor {
    var entries: [ClipboardEntry] = []
    var lastCopiedID: UUID?

    private let maxEntries = 40
    private var lastChangeCount: Int
    private var timer: Timer?

    init() {
        self.lastChangeCount = NSPasteboard.general.changeCount
        captureCurrentIfAvailable()

        timer = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.poll()
            }
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount
        captureCurrentIfAvailable()
    }

    private func captureCurrentIfAvailable() {
        let pb = NSPasteboard.general
        guard let raw = pb.string(forType: .string) else { return }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Avoid duplicating an existing entry; move it to the top (preserving pin state)
        var wasPinned = false
        if let idx = entries.firstIndex(where: { $0.text == raw }) {
            wasPinned = entries[idx].isPinned
            entries.remove(at: idx)
        }

        let entry = ClipboardEntry(text: raw, timestamp: Date(), isPinned: wasPinned)
        entries.insert(entry, at: 0)
        trimUnpinned()
    }

    func copy(_ entry: ClipboardEntry) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(entry.text, forType: .string)
        lastChangeCount = pb.changeCount
        lastCopiedID = entry.id

        let id = entry.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if self?.lastCopiedID == id {
                self?.lastCopiedID = nil
            }
        }
    }

    func togglePin(_ entry: ClipboardEntry) {
        guard let idx = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[idx].isPinned.toggle()
    }

    func remove(_ entry: ClipboardEntry) {
        entries.removeAll { $0.id == entry.id }
    }

    func clearUnpinned() {
        entries.removeAll { !$0.isPinned }
    }

    func filtered(by query: String) -> [ClipboardEntry] {
        let sorted = entries.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            return a.timestamp > b.timestamp
        }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return sorted }
        return sorted.filter { $0.text.localizedCaseInsensitiveContains(q) }
    }

    private func trimUnpinned() {
        let pinnedCount = entries.filter(\.isPinned).count
        let limit = max(maxEntries, pinnedCount + 10)
        while entries.count > limit {
            if let lastUnpinned = entries.lastIndex(where: { !$0.isPinned }) {
                entries.remove(at: lastUnpinned)
            } else {
                break
            }
        }
    }
}
