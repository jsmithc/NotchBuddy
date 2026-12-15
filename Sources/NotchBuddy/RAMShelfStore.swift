import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

/// File stored directly in RAM (`Data`) so it persists even if moved/deleted on disk,
/// and materializes on demand when dragged out, opened, or AirDropped.
struct RAMFileItem: Identifiable {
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
final class RAMShelfStore {
    var items: [RAMFileItem] = []
    var statusMessage: String?

    let maxTotalBytes: Int = 256 * 1024 * 1024 // 256 MB RAM safety cap

    private let tempDir: URL = {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NotchBuddyRAMShelf", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    var totalBytes: Int {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    var formattedTotalRAM: String {
        ByteCountFormatter.string(fromByteCount: Int64(totalBytes), countStyle: .memory)
    }

    func ingestFiles(_ urls: [URL]) {
        for url in urls {
            let standardized = url.standardizedFileURL
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: standardized.path, isDirectory: &isDir),
                  !isDir.boolValue else {
                showStatus("Folders aren't cached in RAM (drop files)")
                continue
            }

            guard let data = try? Data(contentsOf: standardized, options: .mappedIfSafe) else {
                showStatus("Could not read \(standardized.lastPathComponent)")
                continue
            }

            // Copy bytes into heap RAM so it's independent of disk
            let ramCopy = Data(data)
            if totalBytes + ramCopy.count > maxTotalBytes {
                showStatus("RAM shelf limit (256 MB) reached")
                continue
            }

            let ext = standardized.pathExtension
            let type = UTType(filenameExtension: ext) ?? .data
            let icon = NSWorkspace.shared.icon(forFile: standardized.path)
            let item = RAMFileItem(
                name: standardized.lastPathComponent,
                data: ramCopy,
                utType: type,
                icon: icon,
                addedAt: Date()
            )
            items.insert(item, at: 0)
        }
    }

    /// Materializes a RAM item into a clean temporary file for drag-out, open, or AirDrop.
    func materialize(_ item: RAMFileItem) -> URL? {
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

    func itemProvider(for item: RAMFileItem) -> NSItemProvider {
        if let url = materialize(item) {
            return NSItemProvider(object: url as NSURL)
        }
        return NSItemProvider(item: item.data as NSData, typeIdentifier: item.utType.identifier)
    }

    func open(_ item: RAMFileItem) {
        guard let url = materialize(item) else { return }
        NSWorkspace.shared.open(url)
    }

    func copyToClipboard(_ item: RAMFileItem) {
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

    func shareViaAirDrop(_ targets: [RAMFileItem]) {
        let urls = targets.compactMap { materialize($0) }
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else { return }
        if service.canPerform(withItems: urls) {
            service.perform(withItems: urls)
        }
    }

    func remove(_ item: RAMFileItem) {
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
