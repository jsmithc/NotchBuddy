import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

/// File stored directly in memory cache (`Data`) so it persists even if moved/deleted on disk,
/// and materializes on demand when dragged out, dropped into a folder, opened, or AirDropped.
struct CacheFileItem: Identifiable {
    let id = UUID()
    let name: String
    let data: Data
    let utType: UTType
    let icon: NSImage
    let addedAt: Date

    var sizeBytes: Int { data.count }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(sizeBytes), countStyle: .memory)
    }
}

@MainActor
@Observable
final class FileCacheStore {
    var items: [CacheFileItem] = []
    var statusMessage: String?

    let maxTotalBytes: Int = 256 * 1024 * 1024 // 256 MB cache cap

    let tempDir: URL = {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NotchBuddyFileCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    var totalBytes: Int {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    var formattedTotalCache: String {
        ByteCountFormatter.string(fromByteCount: Int64(totalBytes), countStyle: .memory)
    }

    func isCacheTempURL(_ url: URL) -> Bool {
        url.standardizedFileURL.path.hasPrefix(tempDir.standardizedFileURL.path)
    }

    func removeByTempURL(_ url: URL) {
        let parentID = url.deletingLastPathComponent().lastPathComponent
        if let match = items.first(where: { $0.id.uuidString == parentID }) {
            remove(match)
        }
    }

    func ingestFiles(_ urls: [URL]) {
        for url in urls {
            let standardized = url.standardizedFileURL
            if isCacheTempURL(standardized) { continue }
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: standardized.path, isDirectory: &isDir),
                  !isDir.boolValue else {
                showStatus("Drop files here (or drop onto folders on the left)")
                continue
            }

            guard let data = try? Data(contentsOf: standardized, options: .mappedIfSafe) else {
                showStatus("Could not read \(standardized.lastPathComponent)")
                continue
            }

            let copy = Data(data)
            if totalBytes + copy.count > maxTotalBytes {
                showStatus("Cache limit (256 MB) reached")
                continue
            }

            let ext = standardized.pathExtension
            let type = UTType(filenameExtension: ext) ?? .data
            let icon = NSWorkspace.shared.icon(forFile: standardized.path)
            let item = CacheFileItem(
                name: standardized.lastPathComponent,
                data: copy,
                utType: type,
                icon: icon,
                addedAt: Date()
            )
            items.insert(item, at: 0)
        }
    }

    func ingestData(_ data: Data, filename: String, utType: UTType) {
        if totalBytes + data.count > maxTotalBytes {
            showStatus("Cache limit (256 MB) reached")
            return
        }
        let icon = NSWorkspace.shared.icon(for: utType)
        let item = CacheFileItem(
            name: filename,
            data: data,
            utType: utType,
            icon: icon,
            addedAt: Date()
        )
        items.insert(item, at: 0)
    }

    func materialize(_ item: CacheFileItem) -> URL? {
        let subDir = tempDir.appendingPathComponent(item.id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)
        let dest = subDir.appendingPathComponent(item.name)
        do {
            try item.data.write(to: dest, options: .atomic)
            return dest
        } catch {
            return nil
        }
    }

    func itemProvider(for item: CacheFileItem) -> NSItemProvider {
        if let url = materialize(item) {
            return NSItemProvider(object: url as NSURL)
        }
        return NSItemProvider(item: item.data as NSData, typeIdentifier: item.utType.identifier)
    }

    func open(_ item: CacheFileItem) {
        guard let url = materialize(item) else { return }
        NSWorkspace.shared.open(url)
    }

    func copyToClipboard(_ item: CacheFileItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        if let image = NSImage(data: item.data) {
            pb.writeObjects([image])
            showStatus("Image copied to clipboard")
        } else if let text = String(data: item.data, encoding: .utf8), item.data.count < 512_000 {
            pb.setString(text, forType: .string)
            showStatus("Text copied to clipboard")
        } else if let url = materialize(item) {
            pb.writeObjects([url as NSURL])
            showStatus("File copied to clipboard")
        }
    }

    func shareViaAirDrop(_ targets: [CacheFileItem]) {
        let urls = targets.compactMap { materialize($0) }
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else { return }
        if service.canPerform(withItems: urls) {
            service.perform(withItems: urls)
        }
    }

    func remove(_ item: CacheFileItem) {
        items.removeAll { $0.id == item.id }
        let subDir = tempDir.appendingPathComponent(item.id.uuidString, isDirectory: true)
        try? FileManager.default.removeItem(at: subDir)
    }

    func clear() {
        items.removeAll()
        try? FileManager.default.removeItem(at: tempDir)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    private func showStatus(_ msg: String) {
        statusMessage = msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            if self?.statusMessage == msg {
                self?.statusMessage = nil
            }
        }
    }
}
