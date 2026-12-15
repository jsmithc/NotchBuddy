import AppKit
import Foundation
import Observation

struct DiscoveredModel: Identifiable, Equatable, Sendable {
    var id: String { "\(source)|\(name)" }
    let name: String
    let source: String         // e.g. "Ollama", "llama.cpp", "LM Studio", "Lapis"
    let chatEndpoint: String   // e.g. "http://localhost:11434/v1/chat/completions"
    let sizeLabel: String?
}

struct RecommendedModel: Identifiable, Equatable, Sendable {
    var id: String { tag }
    let tag: String
    let note: String
    let sizeGB: String
}

struct LocalRuntimeStatus: Sendable {
    var ollamaInstalled: Bool = false
    var ollamaRunning: Bool = false
    var llamaCppInstalled: Bool = false
    var llamaServerRunning: Bool = false
    var lmStudioInstalled: Bool = false
    var lmStudioRunning: Bool = false
    var customEndpointReachable: Bool = false
    var customHostLabel: String = ""
}

@MainActor
@Observable
final class LocalModelScanner {
    var isScanning: Bool = false
    var status = LocalRuntimeStatus()
    var discoveredModels: [DiscoveredModel] = []
    var lastScanDate: Date?

    let systemRAMGB: Int
    let isAppleSilicon: Bool
    let recommendedModels: [RecommendedModel]

    init() {
        let ram = Int((Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0).rounded())
        self.systemRAMGB = max(ram, 8)
        #if arch(arm64)
        self.isAppleSilicon = true
        #else
        self.isAppleSilicon = false
        #endif

        if ram >= 24 {
            self.recommendedModels = [
                RecommendedModel(tag: "qwen2.5:14b", note: "Best all-rounder", sizeGB: "9 GB"),
                RecommendedModel(tag: "deepseek-r1:14b", note: "Reasoning", sizeGB: "9 GB"),
                RecommendedModel(tag: "llama3.1:8b", note: "Ultra-fast", sizeGB: "4.9 GB")
            ]
        } else if ram >= 16 {
            self.recommendedModels = [
                RecommendedModel(tag: "qwen2.5:7b", note: "Best for 16 GB", sizeGB: "4.7 GB"),
                RecommendedModel(tag: "llama3.1:8b", note: "Fast chat", sizeGB: "4.9 GB"),
                RecommendedModel(tag: "gemma3:12b", note: "High quality", sizeGB: "8.1 GB")
            ]
        } else {
            self.recommendedModels = [
                RecommendedModel(tag: "llama3.2:3b", note: "Fast on 8 GB", sizeGB: "2.0 GB"),
                RecommendedModel(tag: "qwen2.5:3b", note: "Compact coder", sizeGB: "1.9 GB")
            ]
        }
    }

    var hasAnyLocalRuntime: Bool {
        status.ollamaInstalled || status.llamaCppInstalled || status.lmStudioInstalled
    }

    var hardwareSummary: String {
        "\(isAppleSilicon ? "Apple Silicon" : "Intel Mac") · \(systemRAMGB) GB RAM"
    }

    func scan(customEndpoint: String, provider: AIProviderKind) {
        guard !isScanning else { return }
        isScanning = true

        Task.detached(priority: .userInitiated) {
            var nextStatus = LocalRuntimeStatus()
            var models: [DiscoveredModel] = []

            let fm = FileManager.default
            nextStatus.ollamaInstalled = fm.fileExists(atPath: "/usr/local/bin/ollama")
                || fm.fileExists(atPath: "/opt/homebrew/bin/ollama")
                || fm.fileExists(atPath: "/Applications/Ollama.app")
            nextStatus.llamaCppInstalled = fm.fileExists(atPath: "/opt/homebrew/bin/llama-server")
                || fm.fileExists(atPath: "/usr/local/bin/llama-server")
                || fm.fileExists(atPath: "/opt/homebrew/bin/llama-cli")
                || fm.fileExists(atPath: "/usr/local/bin/llama-cli")
            nextStatus.lmStudioInstalled = fm.fileExists(atPath: "/Applications/LM Studio.app")

            // 1. Probe Ollama API (localhost:11434)
            if let ollamaModels = await Self.probeOllamaAPI() {
                nextStatus.ollamaRunning = true
                nextStatus.ollamaInstalled = true
                models.append(contentsOf: ollamaModels)
            } else if nextStatus.ollamaInstalled {
                // Fallback to `ollama list` CLI if app is installed but server isn't running yet
                let cliModels = Self.probeOllamaCLI()
                models.append(contentsOf: cliModels)
            }

            // 2. Probe llama.cpp server (localhost:8080)
            if let llamaModels = await Self.probeOpenAIModels(
                baseURL: "http://localhost:8080",
                source: "llama.cpp"
            ) {
                nextStatus.llamaServerRunning = true
                nextStatus.llamaCppInstalled = true
                models.append(contentsOf: llamaModels)
            }

            // 3. Probe LM Studio (localhost:1234)
            if let lmModels = await Self.probeOpenAIModels(
                baseURL: "http://localhost:1234",
                source: "LM Studio"
            ) {
                nextStatus.lmStudioRunning = true
                nextStatus.lmStudioInstalled = true
                models.append(contentsOf: lmModels)
            }

            // 4. Probe configured Lapis / Custom OpenAI-compatible endpoint
            if let base = Self.extractBaseURL(from: customEndpoint),
               !base.contains("localhost:11434"),
               !base.contains("localhost:8080"),
               !base.contains("localhost:1234"),
               !base.contains("api.openai.com"),
               !base.contains("api.anthropic.com"),
               !base.contains("generativelanguage.googleapis.com") {
                let sourceLabel = (provider == .lapis) ? "Lapis" : "Custom"
                if let remoteModels = await Self.probeOpenAIModels(baseURL: base, source: sourceLabel) {
                    nextStatus.customEndpointReachable = true
                    nextStatus.customHostLabel = URL(string: base)?.host ?? base
                    models.insert(contentsOf: remoteModels, at: 0)
                }
            }

            // Deduplicate preserving order
            var seen = Set<String>()
            let unique = models.filter { seen.insert($0.id).inserted }

            await MainActor.run { [nextStatus, unique] in
                self.status = nextStatus
                self.discoveredModels = unique
                self.lastScanDate = Date()
                self.isScanning = false
            }
        }
    }

    // MARK: - 1-Click Install & Model Pull Helpers

    func installOllama() {
        if hasHomebrew() {
            runInTerminal("brew install --cask ollama && open -a Ollama")
        } else {
            NSWorkspace.shared.open(URL(string: "https://ollama.com/download")!)
        }
    }

    func installLlamaCpp() {
        if hasHomebrew() {
            runInTerminal("brew install llama.cpp")
        } else {
            NSWorkspace.shared.open(URL(string: "https://github.com/ggml-org/llama.cpp")!)
        }
    }

    func launchOllamaApp() {
        if FileManager.default.fileExists(atPath: "/Applications/Ollama.app") {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Ollama.app"))
        } else {
            runInTerminal("ollama serve")
        }
    }

    func pullOllamaModel(_ tag: String) {
        if FileManager.default.fileExists(atPath: "/Applications/Ollama.app") {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Ollama.app"))
        }
        runInTerminal("ollama pull \(tag)")
    }

    private func hasHomebrew() -> Bool {
        FileManager.default.fileExists(atPath: "/opt/homebrew/bin/brew")
            || FileManager.default.fileExists(atPath: "/usr/local/bin/brew")
    }

    private func runInTerminal(_ command: String) {
        let escaped = command.replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Terminal"
            activate
            do script "\(escaped)"
        end tell
        """
        DispatchQueue.global(qos: .userInitiated).async {
            var err: NSDictionary?
            NSAppleScript(source: script)?.executeAndReturnError(&err)
        }
    }

    // MARK: - Probes

    nonisolated private static func extractBaseURL(from endpoint: String) -> String? {
        let trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme, let host = url.host else { return nil }
        if let port = url.port {
            return "\(scheme)://\(host):\(port)"
        }
        return "\(scheme)://\(host)"
    }

    nonisolated private static func probeOllamaAPI() async -> [DiscoveredModel]? {
        guard let url = URL(string: "http://localhost:11434/api/tags") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 1.8
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["models"] as? [[String: Any]] else {
            return nil
        }

        return list.compactMap { entry in
            guard let name = entry["name"] as? String, !name.isEmpty else { return nil }
            var sizeStr: String?
            if let bytes = (entry["size"] as? NSNumber)?.int64Value, bytes > 0 {
                sizeStr = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            }
            return DiscoveredModel(
                name: name,
                source: "Ollama",
                chatEndpoint: "http://localhost:11434/v1/chat/completions",
                sizeLabel: sizeStr
            )
        }
    }

    nonisolated private static func probeOllamaCLI() -> [DiscoveredModel] {
        let bin = FileManager.default.fileExists(atPath: "/opt/homebrew/bin/ollama")
            ? "/opt/homebrew/bin/ollama"
            : "/usr/local/bin/ollama"
        guard FileManager.default.fileExists(atPath: bin) else { return [] }

        let proc = Process()
        let pipe = Pipe()
        proc.executableURL = URL(fileURLWithPath: bin)
        proc.arguments = ["list"]
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
        } catch {
            return []
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8) else { return [] }
        let lines = text.split(separator: "\n").dropFirst()
        return lines.compactMap { line in
            let cols = line.split(whereSeparator: \.isWhitespace)
            guard let first = cols.first else { return nil }
            return DiscoveredModel(
                name: String(first),
                source: "Ollama",
                chatEndpoint: "http://localhost:11434/v1/chat/completions",
                sizeLabel: nil
            )
        }
    }

    nonisolated private static func probeOpenAIModels(baseURL: String, source: String) async -> [DiscoveredModel]? {
        guard let url = URL(string: "\(baseURL)/v1/models") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 2.5
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["data"] as? [[String: Any]] else {
            return nil
        }

        return list.compactMap { entry in
            guard let id = entry["id"] as? String, !id.isEmpty else { return nil }
            return DiscoveredModel(
                name: id,
                source: source,
                chatEndpoint: "\(baseURL)/v1/chat/completions",
                sizeLabel: nil
            )
        }
    }
}
