import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

enum ClipboardPayload: Equatable {
    case text(String)
    case image(pngData: Data, width: Int, height: Int)
}

struct ClipboardEntry: Identifiable, Equatable {
    let id = UUID()
    let payload: ClipboardPayload
    let timestamp: Date
    var isPinned: Bool = false

    var textValue: String? {
        if case .text(let str) = payload { return str }
        return nil
    }

    var imageData: Data? {
        if case .image(let data, _, _) = payload { return data }
        return nil
    }

    var preview: String {
        switch payload {
        case .text(let str):
            return str
                .replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "\t", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        case .image(_, let w, let h):
            return "Image · \(w)×\(h)"
        }
    }

    var isURL: Bool {
        guard let text = textValue?.trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
        return text.hasPrefix("http://") || text.hasPrefix("https://")
    }

    var isCodeLike: Bool {
        guard let text = textValue else { return false }
        return text.contains("{") && text.contains("}") || text.contains("func ") || text.contains("def ") || text.contains("const ")
    }

    var badgeTitle: String {
        switch payload {
        case .image(_, let w, let h): return "\(w)×\(h)"
        case .text(let s):
            if isURL { return "Link" }
            if isCodeLike { return "Code" }
            return "\(s.count)c"
        }
    }
}

@MainActor
@Observable
final class ClipboardMonitor {
    var entries: [ClipboardEntry] = []
    var lastCopiedID: UUID?

    private var maxEntries: Int {
        let stored = UserDefaults.standard.integer(forKey: "nb.clipboardMaxEntries")
        return stored > 0 ? min(max(stored, 4), 200) : 36
    }
    var isCaptureEnabled: Bool {
        didSet { UserDefaults.standard.set(isCaptureEnabled, forKey: "nb.clipboardCaptureEnabled") }
    }
    private var lastChangeCount: Int
    private var timer: Timer?

    private let dragTempDir: URL = {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NotchBuddyClipDrag", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    init() {
        self.isCaptureEnabled = UserDefaults.standard.object(forKey: "nb.clipboardCaptureEnabled") as? Bool ?? true
        self.lastChangeCount = NSPasteboard.general.changeCount
        captureCurrentIfAvailable()

        timer = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func captureCurrentNow() {
        lastChangeCount = NSPasteboard.general.changeCount
        captureCurrentIfAvailable(force: true)
    }

    func setCaptureEnabled(_ enabled: Bool) {
        isCaptureEnabled = enabled
        if enabled {
            lastChangeCount = NSPasteboard.general.changeCount
            captureCurrentIfAvailable()
        }
    }

    func applyPreferences() {
        trimUnpinned()
    }

    var latestImagePNG: Data? {
        entries.first(where: { $0.imageData != nil })?.imageData
    }

    var latestText: String? {
        entries.first(where: { $0.textValue != nil })?.textValue
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard isCaptureEnabled else {
            lastChangeCount = pb.changeCount
            return
        }
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount
        captureCurrentIfAvailable()
    }

    private func captureCurrentIfAvailable(force: Bool = false) {
        guard isCaptureEnabled || force else { return }
        let pb = NSPasteboard.general

        // Check image first if no plain string (e.g. screenshot via Cmd+Shift+4 or Screenshot tile)
        let rawText = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines)
        if (rawText == nil || rawText?.isEmpty == true),
           let image = NSImage(pasteboard: pb),
           let tiff = image.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]),
           png.count <= 12 * 1024 * 1024 {
            let payload = ClipboardPayload.image(pngData: png, width: rep.pixelsWide, height: rep.pixelsHigh)
            insertPayload(payload)
            return
        }

        guard let fullString = pb.string(forType: .string) else { return }
        let trimmed = fullString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        insertPayload(.text(fullString))
    }

    private func insertPayload(_ payload: ClipboardPayload) {
        var wasPinned = false
        if let idx = entries.firstIndex(where: { $0.payload == payload }) {
            wasPinned = entries[idx].isPinned
            entries.remove(at: idx)
        }
        entries.insert(ClipboardEntry(payload: payload, timestamp: Date(), isPinned: wasPinned), at: 0)
        trimUnpinned()
    }

    func copy(_ entry: ClipboardEntry) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch entry.payload {
        case .text(let str):
            pb.setString(str, forType: .string)
        case .image(let pngData, _, _):
            if let img = NSImage(data: pngData) {
                pb.writeObjects([img])
            } else {
                pb.setData(pngData, forType: .png)
            }
        }
        lastChangeCount = pb.changeCount
        lastCopiedID = entry.id

        let id = entry.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if self?.lastCopiedID == id {
                self?.lastCopiedID = nil
            }
        }
    }

    func itemProvider(for entry: ClipboardEntry) -> NSItemProvider {
        switch entry.payload {
        case .text(let str):
            return NSItemProvider(object: str as NSString)
        case .image(let pngData, _, _):
            let fileURL = dragTempDir.appendingPathComponent("clip-\(entry.id.uuidString.prefix(8)).png")
            try? pngData.write(to: fileURL, options: .atomic)
            return NSItemProvider(object: fileURL as NSURL)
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
        return sorted.filter {
            switch $0.payload {
            case .text(let str): return str.localizedCaseInsensitiveContains(q)
            case .image: return "image screenshot png".localizedCaseInsensitiveContains(q)
            }
        }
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
