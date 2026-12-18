import AppKit
import Foundation
import Observation

struct DiscoveredModel: Identifiable, Equatable, Codable, Sendable {
    var id: String { filePath ?? "\(source)|\(chatEndpoint)|\(name)" }
    let name: String
    let source: String
    let chatEndpoint: String
    let sizeLabel: String?
    var filePath: String? = nil
    var readiness: String? = nil
    var seniority: String? = nil
}

struct RecommendedModel: Identifiable, Equatable, Sendable {
    var id: String { tag }
    let tag: String
    let note: String
    let sizeGB: String
}

struct LocalRuntimeStatus: Sendable {
    var ollamaInstalled = false
    var ollamaRunning = false
    var llamaCppInstalled = false
    var llamaServerRunning = false
    var lmStudioInstalled = false
    var lmStudioRunning = false
    var customEndpointReachable = false
    var customHostLabel = ""
}

struct ModelInventory: Sendable {
    var models: [DiscoveredModel] = []
    var servers: [String] = []
    var inaccessibleFolders = 0

    // Inspect filenames and model metadata only. Never read weights or execute discovered scripts.
    static func scan(roots: [URL], skipHiddenDirectories: Bool = false) -> ModelInventory {
        var result = ModelInventory()
        let fm = FileManager.default
        let skipped: Set<String> = [
            ".git", "node_modules", ".Trash", ".venv", "venv", "Pods", ".e2e", ".lapis-mac",
            "Mail", "Messages", "Photos Library.photoslibrary",
            // Keep launch-time scans fast: ~/Library alone is ~90 GB on a dev Mac and
            // cannot contain model stores beyond the known paths already scanned first.
            "Library", "Applications", "Pictures", "Music", "Movies", "Public",
            "Caches", "Containers", "Group Containers", "Developer", "DerivedData",
            ".build", ".swiftpm", ".gradle", ".m2", ".rustup", ".cargo", "go",
            ".npm", ".cache", ".local", ".gemini", ".opencode", ".codex", ".docker",
            ".nvm", ".pyenv", ".rbenv", ".sdkman", ".bun", ".deno", ".volta", ".yarn",
            ".pnpm-store", ".cocoapods", ".ollama", ".bundle"
        ]
        var seen = Set<String>()
        for root in roots {
            guard let iterator = fm.enumerator(at: root, includingPropertiesForKeys: [], options: [], errorHandler: { _, _ in
                result.inaccessibleFolders += 1
                return true
            }) else { continue }
            while autoreleasepool(invoking: { () -> Bool in
                guard let url = iterator.nextObject() as? URL else { return false }
                let name = url.lastPathComponent
                if (skipHiddenDirectories && name.hasPrefix(".")) || skipped.contains(name) || ["framework", "sdk", "xctoolchain", "xcassets"].contains(url.pathExtension) { iterator.skipDescendants(); return true }
                if name == "llama-server", fm.isExecutableFile(atPath: url.path) {
                    let path = url.resolvingSymlinksInPath().path
                    if !result.servers.contains(path) { result.servers.append(path) }
                }
                let ext = url.pathExtension.lowercased()
                guard ext == "gguf" || name == "config.json" else { return true }
                if ext == "gguf" {
                    if name.lowercased().contains("mmproj") || name.lowercased().contains("embed") || name.lowercased().hasPrefix("ggml-vocab") || name.lowercased().contains("-lora-") { return true }
                    if name.contains("-of-"), !name.contains("-00001-of-") { return true }
                    let resolved = url.resolvingSymlinksInPath()
                    guard seen.insert(resolved.path).inserted, fm.isReadableFile(atPath: resolved.path) else { return true }
                    let bytes = (try? resolved.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    guard bytes > 1_000_000 else { return true }
                    result.models.append(DiscoveredModel(name: url.deletingPathExtension().lastPathComponent, source: "GGUF", chatEndpoint: "http://127.0.0.1:0/v1/chat/completions", sizeLabel: ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file), filePath: resolved.path))
                } else {
                    let folder = url.deletingLastPathComponent()
                    guard let files = try? fm.contentsOfDirectory(atPath: folder.path), files.contains(where: { $0.hasSuffix(".safetensors") }),
                          let data = try? Data(contentsOf: url), data.count < 1_000_000,
                          let config = try? JSONSerialization.jsonObject(with: data) as? [String: Any], config["model_type"] != nil,
                          seen.insert(folder.resolvingSymlinksInPath().path).inserted else { return true }
                    let label = folder.lastPathComponent == "snapshots" || folder.path.contains("/snapshots/") ? folder.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent.replacingOccurrences(of: "models--", with: "").replacingOccurrences(of: "--", with: "/") : folder.lastPathComponent
                    result.models.append(DiscoveredModel(name: label, source: config["quantization"] != nil || config["quantization_config"] != nil ? "MLX / Safetensors" : "Safetensors", chatEndpoint: "", sizeLabel: "On disk · requires compatible server", filePath: folder.path))
                }
                return true
            }) {}
        }
        result.models.sort { a, b in
            let aPreferred = a.name.lowercased().contains("ornith")
            let bPreferred = b.name.lowercased().contains("ornith")
            return aPreferred != bPreferred ? aPreferred : a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        return result
    }
}

@MainActor @Observable
final class LocalModelScanner {
    var isScanning = false
    var scanMessage = ""
    var status = LocalRuntimeStatus()
    var discoveredModels: [DiscoveredModel] = []
    var serverBinaries: [String] = []
    var lastScanDate: Date?
    var onDiscovery: (() -> Void)?
    let systemRAMGB = Int(ProcessInfo.processInfo.physicalMemory / 1_073_741_824)
    #if arch(arm64)
    let isAppleSilicon = true
    #else
    let isAppleSilicon = false
    #endif
    var recommendedModels: [RecommendedModel] {
        [RecommendedModel(tag: systemRAMGB >= 16 ? "ornith-ai/Ornith-1.5-9B-GGUF" : "qwen2.5:3b", note: AIProviderKind.recommendedModelNote, sizeGB: systemRAMGB >= 16 ? "~5.5 GB" : "1.9 GB")]
    }
    var hasAnyLocalRuntime: Bool { status.ollamaInstalled || status.llamaCppInstalled || status.lmStudioInstalled }
    var hardwareSummary: String { "\(isAppleSilicon ? "Apple Silicon" : "Intel Mac") · \(systemRAMGB) GB RAM" }

    init() {
        if let data = UserDefaults.standard.data(forKey: "nb.cachedModels"), let models = try? JSONDecoder().decode([DiscoveredModel].self, from: data) {
            discoveredModels = models.filter { $0.filePath.map { FileManager.default.fileExists(atPath: $0) } ?? false }
        }
        serverBinaries = (UserDefaults.standard.stringArray(forKey: "nb.cachedServers") ?? []).filter { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func scan(customEndpoint: String, provider: AIProviderKind, apiKey: String = "", folders: [String] = []) {
        guard !isScanning else { return }
        isScanning = true
        scanMessage = "Checking runtimes, hidden model folders and connected disks…"
        Task {
            // Publish common hidden model stores first so a full disk scan never delays chat setup.
            let quick = await Task.detached(priority: .utility) {
                let home = FileManager.default.homeDirectoryForCurrentUser
                let paths = [
                    ".local/share", ".cache/huggingface", ".cache/lm-studio/models", ".cache/llama.cpp",
                    ".lmstudio/models", ".ollama/models", "models",
                    "Library/Application Support/Lapis Training/tools"
                ] + folders
                return ModelInventory.scan(roots: paths.map { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : home.appendingPathComponent($0) })
            }.value
            var earlySeen = Set<String>()
            discoveredModels = (quick.models + discoveredModels).filter { earlySeen.insert($0.id).inserted }
            serverBinaries = Array(Set(quick.servers + serverBinaries)).sorted()
            scanMessage = "Found \(quick.models.count) model files. Checking the rest of the Mac…"
            onDiscovery?()
            let result = await Task.detached(priority: .utility) {
                let fm = FileManager.default
                var roots = [
                    fm.homeDirectoryForCurrentUser,
                    URL(fileURLWithPath: "/opt/homebrew/bin"),
                    URL(fileURLWithPath: "/usr/local/bin"),
                    URL(fileURLWithPath: "/Users/Shared")
                ]
                roots += folders.map { URL(fileURLWithPath: $0) }
                if let volumes = try? fm.contentsOfDirectory(at: URL(fileURLWithPath: "/Volumes"), includingPropertiesForKeys: nil) {
                    roots += volumes.filter { !$0.resolvingSymlinksInPath().path.hasPrefix("/System") && $0.resolvingSymlinksInPath().path != "/" }
                }
                return ModelInventory.scan(roots: roots, skipHiddenDirectories: true)
            }.value
            serverBinaries = Array(Set(result.servers + ["/opt/homebrew/bin/llama-server", "/usr/local/bin/llama-server"].filter { FileManager.default.isExecutableFile(atPath: $0) })).sorted()
            var next = LocalRuntimeStatus()
            next.llamaCppInstalled = !serverBinaries.isEmpty
            next.ollamaInstalled = FileManager.default.fileExists(atPath: "/Applications/Ollama.app") || FileManager.default.isExecutableFile(atPath: "/opt/homebrew/bin/ollama")
            next.lmStudioInstalled = FileManager.default.fileExists(atPath: "/Applications/LM Studio.app")
            var found = result.models
            let processes = await Task.detached { Self.command("/bin/ps", ["-axo", "pid=,command="]) }.value
            let inferencePIDs = processes.split(separator: "\n").filter { $0.lowercased().contains("llama") || $0.lowercased().contains("mlx") || $0.lowercased().contains("lm studio") }.compactMap { $0.split(whereSeparator: \.isWhitespace).first.map(String.init) }
            var ports: Set<Int> = [11434, 8080, 1234]
            if !inferencePIDs.isEmpty {
                let sockets = await Task.detached { Self.command("/usr/sbin/lsof", ["-nP", "-a", "-p", inferencePIDs.joined(separator: ","), "-iTCP", "-sTCP:LISTEN", "-Fn"]) }.value
                for line in sockets.split(separator: "\n") where line.hasPrefix("n") {
                    if let tail = line.split(separator: ":").last, let port = Int(tail) { ports.insert(port) }
                }
            }
            let endpoints = ports.sorted().map { ("http://127.0.0.1:\($0)/v1/chat/completions", $0 == 11434 ? "Ollama" : $0 == 1234 ? "LM Studio" : "llama.cpp") }
            let live = await withTaskGroup(of: [DiscoveredModel].self, returning: [DiscoveredModel].self) { group in
                for (endpoint, source) in endpoints {
                    group.addTask { (try? await Self.probe(endpoint: endpoint, source: source)) ?? [] }
                }
                var all: [DiscoveredModel] = []
                for await models in group { all += models }
                return all
            }
            found = live + found
            next.ollamaRunning = live.contains { $0.source == "Ollama" }
            next.llamaServerRunning = live.contains { $0.source == "llama.cpp" }
            next.lmStudioRunning = live.contains { $0.source == "LM Studio" }
            next.ollamaInstalled = next.ollamaInstalled || next.ollamaRunning
            if provider != .local && provider != .webBrowser, !customEndpoint.isEmpty {
                if let remote = try? await Self.probe(endpoint: customEndpoint, source: provider.rawValue, apiKey: apiKey) {
                    found += remote
                    next.customEndpointReachable = true
                    next.customHostLabel = URL(string: customEndpoint)?.host ?? ""
                }
            }
            // Preserve account catalogs; a local scan must not remove authenticated models.
            found += discoveredModels.filter { $0.filePath == nil && ($0.source == "Lapis" || $0.source == "Lapis Crew") }
            var seen = Set<String>()
            discoveredModels = found.filter { seen.insert($0.id).inserted }
            status = next
            lastScanDate = Date()
            scanMessage = "Found \(result.models.count) model files, \(serverBinaries.count) llama.cpp runtimes.\(result.inaccessibleFolders > 0 ? " Some folders require access; add them with Choose folder." : "")"
            isScanning = false
            onDiscovery?()
            if let data = try? JSONEncoder().encode(result.models) { UserDefaults.standard.set(data, forKey: "nb.cachedModels") }
            UserDefaults.standard.set(serverBinaries, forKey: "nb.cachedServers")
        }
    }

    nonisolated static func modelsURL(for endpoint: String) -> URL? {
        guard var parts = URLComponents(string: endpoint), parts.scheme != nil, parts.host != nil else { return nil }
        if parts.path.hasSuffix("/api/chat") { parts.path = String(parts.path.dropLast("api/chat".count)) + "v1/models" }
        else if parts.path.hasSuffix("/chat/completions") { parts.path = String(parts.path.dropLast("chat/completions".count)) + "models" }
        else if parts.path.hasSuffix("/messages") { parts.path = String(parts.path.dropLast("messages".count)) + "models" }
        else if !parts.path.hasSuffix("/models") { parts.path = parts.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/v1/models"; if !parts.path.hasPrefix("/") { parts.path = "/" + parts.path } }
        parts.query = nil
        return parts.url
    }

    nonisolated static func probe(endpoint: String, source: String, apiKey: String = "") async throws -> [DiscoveredModel] {
        guard let url = modelsURL(for: endpoint) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("NotchBuddy/1.6.2", forHTTPHeaderField: "User-Agent")
        if !apiKey.isEmpty { req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        if source == "Claude" { req.setValue(apiKey, forHTTPHeaderField: "x-api-key"); req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version") }
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw NSError(domain: "NotchBuddyCatalog", code: status, userInfo: [NSLocalizedDescriptionKey: "Model catalog returned HTTP \(status). \(status == 401 || status == 403 ? "Check account access or reconnect." : "Retry when the service is available.")"])
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any], let list = json["data"] as? [[String: Any]] else { throw URLError(.cannotParseResponse) }
        var resolvedSource = source
        var resolvedEndpoint = endpoint
        if let parts = URLComponents(string: endpoint), ["127.0.0.1", "localhost", "::1"].contains(parts.host ?? "") {
            var versionParts = parts
            versionParts.path = "/api/version"
            var versionRequest = URLRequest(url: versionParts.url!)
            versionRequest.timeoutInterval = 1
            if let (versionData, versionResponse) = try? await URLSession.shared.data(for: versionRequest),
               (versionResponse as? HTTPURLResponse)?.statusCode == 200,
               let version = try? JSONSerialization.jsonObject(with: versionData) as? [String: Any], version["version"] is String {
                resolvedSource = "Ollama"
                versionParts.path = "/api/chat"
                resolvedEndpoint = versionParts.url!.absoluteString
            }
        }
        var parsed: [DiscoveredModel] = list.compactMap { entry in
            guard let id = entry["id"] as? String, entry["available"] as? Bool != false,
                  !["unavailable", "disabled"].contains(entry["readiness"] as? String ?? "") else { return nil }
            if resolvedSource == "Lapis" {
                let lower = id.lowercased()
                if lower.hasPrefix("sd1.") || lower.contains("stable-diffusion") || lower.contains("whisper") || lower.contains("embed") {
                    return nil
                }
            }
            return DiscoveredModel(name: id, source: resolvedSource, chatEndpoint: resolvedEndpoint, sizeLabel: nil, readiness: entry["readiness"] as? String, seniority: entry["seniority"] as? String)
        }
        if resolvedSource == "Lapis" {
            parsed.sort { a, b in
                func rank(_ name: String) -> Int {
                    let l = name.lowercased()
                    if l == "ornith-1.5-9b-64k" { return 0 }
                    if l.contains("ornith-1.5-9b") { return 1 }
                    if l == "gpt-oss-20b" { return 2 }
                    if l.contains("gpt-oss-20b") { return 3 }
                    return 10
                }
                let ra = rank(a.name), rb = rank(b.name)
                return ra != rb ? ra < rb : a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
        }
        return parsed
    }

    /// Read a GGUF model's trained context length from its metadata header.
    nonisolated static func ggufContextLength(at path: String) -> Int? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: 24), header.count == 24,
              String(data: header.prefix(4), encoding: .ascii) == "GGUF" else { return nil }
        func le(_ data: Data, _ offset: Int, _ size: Int) -> UInt64? {
            guard offset >= 0, size > 0, size <= 8, offset + size <= data.count else { return nil }
            var value: UInt64 = 0
            for i in 0..<size { value |= UInt64(data[offset + i]) << (8 * UInt64(i)) }
            return value
        }
        guard let version = le(header, 4, 4), version == 2 || version == 3,
              let kvCount = le(header, 16, 8), kvCount > 0, kvCount < 100_000,
              let payload = try? handle.read(upToCount: 4_000_000) else { return nil }
        var data = header
        data.append(payload)
        var idx = 24
        func read(_ size: Int) -> UInt64? {
            guard size > 0, size <= 8, idx + size <= data.count else { return nil }
            var value: UInt64 = 0
            for i in 0..<size { value |= UInt64(data[idx + i]) << (8 * UInt64(i)) }
            idx += size
            return value
        }
        func readString() -> String? {
            guard let length = read(8), length < 1_000_000, idx + Int(length) <= data.count else { return nil }
            let slice = data[idx..<(idx + Int(length))]
            idx += Int(length)
            return String(data: slice, encoding: .utf8)
        }
        func skip(_ type: UInt32) -> Bool {
            switch type {
            case 0, 1, 7: return read(1) != nil
            case 2, 3: return read(2) != nil
            case 4, 5, 6: return read(4) != nil
            case 8: return readString() != nil
            case 10, 11, 12: return read(8) != nil
            case 9:
                guard let elemType = read(4), let count = read(8), count < 100_000_000 else { return false }
                let element = UInt32(truncatingIfNeeded: elemType)
                if element == 8 {
                    for _ in 0..<Int(count) { if readString() == nil { return false } }
                    return true
                }
                let elementSize: Int
                switch element {
                case 0, 1, 7: elementSize = 1
                case 2, 3: elementSize = 2
                case 4, 5, 6: elementSize = 4
                case 10, 11, 12: elementSize = 8
                default: return false
                }
                let total = count * UInt64(elementSize)
                guard total <= UInt64(data.count), idx + Int(total) <= data.count else { return false }
                idx += Int(total)
                return true
            default: return false
            }
        }
        for _ in 0..<kvCount {
            guard let key = readString(), let rawType = read(4) else { return nil }
            let type = UInt32(truncatingIfNeeded: rawType)
            if key == "context_length" || key.hasSuffix(".context_length") {
                switch type {
                case 2, 3:
                    guard let value = read(2) else { return nil }
                    return Int(value)
                case 4:
                    guard let value = read(4) else { return nil }
                    return Int(UInt32(truncatingIfNeeded: value))
                case 5:
                    guard let value = read(4) else { return nil }
                    return Int(Int32(truncatingIfNeeded: value))
                case 10, 12:
                    guard let value = read(8), value > 0, value <= UInt64(Int.max) else { return nil }
                    return Int(value)
                default:
                    return nil
                }
            }
            guard skip(type) else { return nil }
        }
        return nil
    }

    nonisolated static func command(_ path: String, _ args: [String]) -> String {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: path); p.arguments = args
        p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }
    func installOllama() { NSWorkspace.shared.open(URL(string: "https://ollama.com/download")!) }
    func installLlamaCpp() { NSWorkspace.shared.open(URL(string: "https://github.com/ggml-org/llama.cpp/blob/master/docs/build.md")!) }
    func launchOllamaApp() { NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Ollama.app")) }
    func pullOllamaModel(_ tag: String) {
        NSWorkspace.shared.open(URL(string: tag.contains("/") ? "https://huggingface.co/\(tag)" : "https://ollama.com/library/\(tag.split(separator: ":").first ?? "")")!)
    }
}
