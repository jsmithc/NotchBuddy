import AppKit
import Foundation
import Observation

struct DropFolder: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var path: String
    var icon: String
    var isTrash: Bool

    init(id: UUID = UUID(), name: String, path: String, icon: String, isTrash: Bool = false) {
        self.id = id
        self.name = name
        self.path = path
        self.icon = icon
        self.isTrash = isTrash
    }

    var url: URL {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
    }

    static var defaults: [DropFolder] {
        [
            DropFolder(name: "Downloads", path: "~/Downloads", icon: "arrow.down.circle.fill"),
            DropFolder(name: "Documents", path: "~/Documents", icon: "doc.fill"),
            DropFolder(name: "Desktop", path: "~/Desktop", icon: "menubar.dock.rectangle"),
            DropFolder(name: "Trash", path: "~/.Trash", icon: "trash.fill", isTrash: true)
        ]
    }
}

@MainActor
@Observable
final class DropFoldersStore {
    var folders: [DropFolder] {
        didSet { save() }
    }
    var lastActionMessage: String?

    private static let storageKey = "nb.dropFolders.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([DropFolder].self, from: data),
           !decoded.isEmpty {
            self.folders = decoded
        } else {
            self.folders = DropFolder.defaults
        }
    }

    func addCustomFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Add Drop Folder"
        panel.message = "Choose a folder to add to your NotchBuddy Files drop targets."

        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            let path = url.path
            if !folders.contains(where: { $0.url.standardizedFileURL.path == url.standardizedFileURL.path }) {
                let folder = DropFolder(
                    name: url.lastPathComponent,
                    path: path,
                    icon: "folder.fill",
                    isTrash: false
                )
                // Insert before Trash if Trash is last
                if let trashIdx = folders.firstIndex(where: \.isTrash) {
                    folders.insert(folder, at: trashIdx)
                } else {
                    folders.append(folder)
                }
                showFeedback("Added \(folder.name)")
            }
        }
    }

    func remove(_ folder: DropFolder) {
        folders.removeAll { $0.id == folder.id }
    }

    func resetDefaults() {
        folders = DropFolder.defaults
        showFeedback("Restored default folders")
    }

    func open(_ folder: DropFolder) {
        if folder.isTrash {
            NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".Trash"))
        } else {
            NSWorkspace.shared.open(folder.url)
        }
    }

    /// Moves or saves dropped file URLs into the target folder (or Trash).
    /// If the file came from the in-memory Cache temp dir, it is copied cleanly (or removed from Cache if trashed).
    func handleDrop(urls: [URL], into folder: DropFolder, cache: FileCacheStore) {
        let fm = FileManager.default
        var movedCount = 0
        var lastFileName = ""

        for rawURL in urls {
            let src = rawURL.standardizedFileURL
            guard fm.fileExists(atPath: src.path) else { continue }
            let isFromCache = cache.isCacheTempURL(src)
            lastFileName = src.lastPathComponent

            if folder.isTrash {
                if isFromCache {
                    cache.removeByTempURL(src)
                    movedCount += 1
                } else {
                    do {
                        try fm.trashItem(at: src, resultingItemURL: nil)
                        movedCount += 1
                    } catch {
                        showFeedback("Couldn't trash \(src.lastPathComponent)")
                    }
                }
            } else {
                let destDir = folder.url
                guard fm.fileExists(atPath: destDir.path) else {
                    showFeedback("\(folder.name) folder not found")
                    continue
                }
                let dest = uniqueDestination(in: destDir, filename: src.lastPathComponent)
                do {
                    if isFromCache {
                        try fm.copyItem(at: src, to: dest)
                    } else {
                        try fm.moveItem(at: src, to: dest)
                    }
                    movedCount += 1
                } catch {
                    showFeedback("Failed: \(src.lastPathComponent)")
                }
            }
        }

        if movedCount > 0 {
            let verb = folder.isTrash ? "Trashed" : "Moved"
            if movedCount == 1 {
                showFeedback(folder.isTrash ? "Trashed \(lastFileName)" : "\(verb) \(lastFileName) → \(folder.name)")
            } else {
                showFeedback(folder.isTrash ? "Trashed \(movedCount) files" : "\(verb) \(movedCount) files → \(folder.name)")
            }
        }
    }

    private func uniqueDestination(in directory: URL, filename: String) -> URL {
        let fm = FileManager.default
        var candidate = directory.appendingPathComponent(filename)
        if !fm.fileExists(atPath: candidate.path) {
            return candidate
        }
        let base = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension
        var index = 2
        while fm.fileExists(atPath: candidate.path) {
            let nextName = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            candidate = directory.appendingPathComponent(nextName)
            index += 1
        }
        return candidate
    }

    private func showFeedback(_ message: String) {
        lastActionMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
            if self?.lastActionMessage == message {
                self?.lastActionMessage = nil
            }
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(folders) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
