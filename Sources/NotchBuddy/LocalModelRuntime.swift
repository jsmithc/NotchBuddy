import AppKit
import Darwin
import Foundation
import Observation

@MainActor @Observable
final class LocalModelRuntime {
    static let shared = LocalModelRuntime()
    var status = "Local model is unloaded"
    var isLoading = false
    var activeModelPath = ""
    private(set) var activeContext = 0
    private var activeServerPath = ""
    private var process: Process?
    private var endpoint = ""
    private var activeRequests = 0
    private var idleTask: Task<Void, Never>?
    private var logHandle: FileHandle?

    func prepare(path: String, serverPath: String, context: Int) async throws -> String {
        idleTask?.cancel()
        idleTask = nil
        while isLoading {
            try await Task.sleep(for: .milliseconds(150))
        }
        let modelContextLimit = AgentContextBudget.modelLimit(provider: .local, localModelPath: path, modelName: "")
        let requestedContext = max(AgentContextBudget.minimumTokens, modelContextLimit.map { min(context, max(AgentContextBudget.minimumTokens, $0)) } ?? context)
        if activeModelPath == path, activeServerPath == serverPath, activeContext == requestedContext, process?.isRunning == true {
            activeRequests += 1
            status = "Resuming local model · \(AgentContextBudget.label(tokens: requestedContext)) context"
            return endpoint
        }
        guard activeRequests == 0 else {
            if activeModelPath == path, activeContext != requestedContext {
                throw Self.failure("Another local conversation is using \(AgentContextBudget.label(tokens: activeContext)) context. Wait for it to finish before changing context size.")
            }
            throw Self.failure("Wait for the other local conversation to finish before switching models.")
        }
        unload()
        let handle = try? FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        let magic = try? handle?.read(upToCount: 4)
        try? handle?.close()
        guard magic == Data("GGUF".utf8) else {
            throw Self.failure("This Safetensors model needs an MLX or Transformers server. Start its runtime and scan again, or choose a GGUF model for automatic startup.")
        }
        guard FileManager.default.isExecutableFile(atPath: serverPath) else { throw Self.failure("Choose a llama-server runtime in Settings → Buddy, then try again.") }
        isLoading = true
        status = "Loading \(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent)…"
        defer { isLoading = false }
        let help = await Task.detached { LocalModelScanner.command(serverPath, ["--help"]) }.value
        let port = try Self.availablePort()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: serverPath)
        var args = ["--model", path, "--host", "127.0.0.1", "--port", String(port), "--ctx-size", String(requestedContext), "--parallel", "1", "--n-gpu-layers", "99", "--threads", String(max(2, min(6, ProcessInfo.processInfo.activeProcessorCount - 2)))]
        if help.contains("--cache-reuse") { args += ["--cache-reuse", "256"] }
        if help.contains("--sleep-idle-seconds") { args += ["--sleep-idle-seconds", "60"] }
        p.arguments = args
        let logs = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/NotchBuddy", isDirectory: true)
        try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        let logURL = logs.appendingPathComponent("local-model.log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil, attributes: [.posixPermissions: 0o600])
        logHandle = try FileHandle(forWritingTo: logURL)
        p.standardOutput = logHandle; p.standardError = logHandle
        try p.run()
        process = p
        activeModelPath = path
        activeServerPath = serverPath
        activeContext = requestedContext
        endpoint = "http://127.0.0.1:\(port)/v1/chat/completions"
        do {
            for _ in 0..<1200 {
                try Task.checkCancellation()
                guard p.isRunning else { throw Self.failure("The local model could not start. See ~/Library/Logs/NotchBuddy/local-model.log or choose a different llama.cpp runtime.") }
                var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/health")!)
                request.timeoutInterval = 1
                if let (_, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 {
                    activeRequests += 1
                    status = "Local model ready · \(AgentContextBudget.label(tokens: requestedContext)) context"
                    return endpoint
                }
                try await Task.sleep(for: .milliseconds(250))
            }
            throw Self.failure("Model loading timed out. Choose a smaller model or check the local model log.")
        } catch {
            unload()
            throw error
        }
    }

    func finish(idleSeconds: Double) {
        activeRequests = max(0, activeRequests - 1)
        guard activeRequests == 0, process?.isRunning == true else { return }
        status = "Ready to resume · unloads after \(Int(idleSeconds))s idle"
        idleTask?.cancel()
        idleTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(30, idleSeconds))) } catch { return }
            self?.unload()
        }
    }

    func shutdown() { activeRequests = 0; unload() }

    func unload() {
        guard activeRequests == 0 else { return }
        idleTask?.cancel(); idleTask = nil
        if let process, process.isRunning { process.terminate() }
        process = nil
        try? logHandle?.close(); logHandle = nil
        activeModelPath = ""; activeServerPath = ""; activeContext = 0; endpoint = ""
        status = "Local model is unloaded"
    }

    private static func failure(_ message: String) -> NSError {
        NSError(domain: "NotchBuddyLocal", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
    private static func availablePort() throws -> UInt16 {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw URLError(.cannotConnectToHost) }
        defer { close(fd) }
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        guard bound == 0 else { throw URLError(.cannotConnectToHost) }
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &size) } }
        return UInt16(bigEndian: addr.sin_port)
    }
}
