import AppKit
import Foundation
import Observation

enum AgentPersona: String, CaseIterable, Identifiable {
    case assistant = "Assistant"
    case coder = "Coder"
    case concise = "Concise"

    var id: String { rawValue }

    var systemPrompt: String {
        switch self {
        case .assistant:
            return "You are NotchBuddy, a helpful, concise AI assistant living in the user's MacBook notch."
        case .coder:
            return "You are NotchBuddy in Coder mode. Give direct, accurate code answers and shell commands with minimal fluff."
        case .concise:
            return "Answer in 1-3 short sentences or tight bullet points. Be maximally concise."
        }
    }
}

struct ChatAttachment: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let imagePNG: Data?
    let textContent: String?
}

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let role: Role
    var text: String
    let attachmentName: String?
    let timestamp: Date

    enum Role: String {
        case user
        case assistant
        case error
    }
}

@MainActor
@Observable
final class AIChatController {
    var messages: [ChatMessage] = []
    var draft: String = ""
    var pendingAttachment: ChatAttachment?
    var persona: AgentPersona = .assistant
    var isSending: Bool = false

    func clear() {
        messages.removeAll()
        pendingAttachment = nil
    }

    func copy(_ message: ChatMessage) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(message.text, forType: .string)
    }

    func attachFromCacheOrClipboard(cache: FileCacheStore, clipboard: ClipboardMonitor) {
        if let firstCache = cache.items.first {
            if let img = NSImage(data: firstCache.data),
               let tiff = img.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                pendingAttachment = ChatAttachment(name: firstCache.name, imagePNG: png, textContent: nil)
                return
            } else if let str = String(data: firstCache.data, encoding: .utf8) {
                pendingAttachment = ChatAttachment(name: firstCache.name, imagePNG: nil, textContent: String(str.prefix(6000)))
                return
            }
        }
        if let imgData = clipboard.latestImagePNG {
            pendingAttachment = ChatAttachment(name: "Clipboard Image", imagePNG: imgData, textContent: nil)
        } else if let text = clipboard.latestText {
            pendingAttachment = ChatAttachment(name: "Clipboard Text", imagePNG: nil, textContent: String(text.prefix(4000)))
        }
    }

    func send(using prefs: BuddyPreferences) {
        let prompt = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!prompt.isEmpty || pendingAttachment != nil), !isSending else { return }

        let attachment = pendingAttachment
        pendingAttachment = nil
        draft = ""

        let userDisplay = prompt.isEmpty ? "Analyze attached \(attachment?.name ?? "file")" : prompt
        messages.append(ChatMessage(role: .user, text: userDisplay, attachmentName: attachment?.name, timestamp: Date()))

        let assistantPlaceholder = ChatMessage(role: .assistant, text: "", attachmentName: nil, timestamp: Date())
        messages.append(assistantPlaceholder)
        let targetID = assistantPlaceholder.id
        isSending = true

        let history = messages.filter { $0.role != .error && $0.id != targetID }
        let provider = prefs.aiProvider
        let endpoint = prefs.aiEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = prefs.aiModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = prefs.aiApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let systemPrompt = persona.systemPrompt

        Task {
            do {
                try await Self.streamCompletion(
                    provider: provider,
                    endpoint: endpoint,
                    model: model,
                    apiKey: apiKey,
                    systemPrompt: systemPrompt,
                    history: history,
                    latestAttachment: attachment
                ) { delta in
                    await MainActor.run {
                        if let idx = self.messages.firstIndex(where: { $0.id == targetID }) {
                            self.messages[idx].text += delta
                        }
                    }
                }
                await MainActor.run {
                    if let idx = self.messages.firstIndex(where: { $0.id == targetID }),
                       self.messages[idx].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        self.messages[idx].text = "(No response received)"
                    }
                    self.isSending = false
                }
            } catch {
                await MainActor.run {
                    self.messages.removeAll { $0.id == targetID && $0.text.isEmpty }
                    self.messages.append(ChatMessage(role: .error, text: error.localizedDescription, attachmentName: nil, timestamp: Date()))
                    self.isSending = false
                }
            }
        }
    }

    nonisolated private static func streamCompletion(
        provider: AIProviderKind,
        endpoint: String,
        model: String,
        apiKey: String,
        systemPrompt: String,
        history: [ChatMessage],
        latestAttachment: ChatAttachment?,
        onDelta: @escaping @Sendable (String) async -> Void
    ) async throws {
        switch provider {
        case .openAICompatible:
            guard let url = URL(string: endpoint.isEmpty ? provider.defaultEndpoint : endpoint) else {
                throw URLError(.badURL)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 60
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if !apiKey.isEmpty {
                req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            }

            var apiMessages: [[String: Any]] = [["role": "system", "content": systemPrompt]]
            let slice = Array(history.suffix(12))
            for (idx, msg) in slice.enumerated() {
                let isLast = (idx == slice.count - 1)
                let role = msg.role == .user ? "user" : "assistant"
                if isLast, let att = latestAttachment {
                    if let png = att.imagePNG {
                        let b64 = png.base64EncodedString()
                        apiMessages.append([
                            "role": role,
                            "content": [
                                ["type": "text", "text": msg.text],
                                ["type": "image_url", "image_url": ["url": "data:image/png;base64,\(b64)"]]
                            ]
                        ])
                    } else if let txt = att.textContent {
                        apiMessages.append(["role": role, "content": "\(msg.text)\n\n[\(att.name)]:\n\(txt)"])
                    } else {
                        apiMessages.append(["role": role, "content": msg.text])
                    }
                } else {
                    apiMessages.append(["role": role, "content": msg.text])
                }
            }

            let body: [String: Any] = [
                "model": model.isEmpty ? provider.defaultModel : model,
                "messages": apiMessages,
                "stream": true
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (bytes, resp) = try await URLSession.shared.bytes(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw NSError(domain: "NotchBuddyAI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode) from \(url.host ?? "endpoint")"])
            }

            var receivedSSE = false
            var rawFallback = ""
            for try await line in bytes.lines {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.hasPrefix("data:") {
                    receivedSSE = true
                    let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                    if payload == "[DONE]" { break }
                    if let data = payload.data(using: .utf8),
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let choices = json["choices"] as? [[String: Any]],
                       let delta = choices.first?["delta"] as? [String: Any],
                       let content = delta["content"] as? String {
                        await onDelta(content)
                    }
                } else if !trimmed.isEmpty {
                    rawFallback += trimmed
                }
            }
            if !receivedSSE, let data = rawFallback.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let choices = json["choices"] as? [[String: Any]],
               let msg = choices.first?["message"] as? [String: Any],
               let content = msg["content"] as? String {
                await onDelta(content)
            }

        case .anthropic:
            guard !apiKey.isEmpty else {
                throw NSError(domain: "NotchBuddyAI", code: 401, userInfo: [NSLocalizedDescriptionKey: "Add your Anthropic API key in Customize."])
            }
            guard let url = URL(string: endpoint.isEmpty ? provider.defaultEndpoint : endpoint) else {
                throw URLError(.badURL)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 60
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

            let slice = Array(history.suffix(12))
            let apiMessages: [[String: Any]] = slice.enumerated().map { idx, msg in
                let role = msg.role == .user ? "user" : "assistant"
                if idx == slice.count - 1, let att = latestAttachment {
                    if let png = att.imagePNG {
                        return [
                            "role": role,
                            "content": [
                                [
                                    "type": "image",
                                    "source": ["type": "base64", "media_type": "image/png", "data": png.base64EncodedString()]
                                ],
                                ["type": "text", "text": msg.text]
                            ]
                        ]
                    } else if let txt = att.textContent {
                        return ["role": role, "content": "\(msg.text)\n\n[\(att.name)]:\n\(txt)"]
                    }
                }
                return ["role": role, "content": msg.text]
            }

            let body: [String: Any] = [
                "model": model.isEmpty ? provider.defaultModel : model,
                "max_tokens": 1024,
                "system": systemPrompt,
                "messages": apiMessages,
                "stream": true
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (bytes, resp) = try await URLSession.shared.bytes(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw NSError(domain: "NotchBuddyAI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Anthropic HTTP \(http.statusCode)"])
            }

            for try await line in bytes.lines {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard trimmed.hasPrefix("data:") else { continue }
                let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if let data = payload.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   (json["type"] as? String) == "content_block_delta",
                   let delta = json["delta"] as? [String: Any],
                   let text = delta["text"] as? String {
                    await onDelta(text)
                }
            }

        case .gemini:
            guard !apiKey.isEmpty else {
                throw NSError(domain: "NotchBuddyAI", code: 401, userInfo: [NSLocalizedDescriptionKey: "Add your Gemini API key in Customize."])
            }
            let base = endpoint.isEmpty ? provider.defaultEndpoint : endpoint
            let mdl = model.isEmpty ? provider.defaultModel : model
            let urlString = "\(base)/\(mdl):streamGenerateContent?alt=sse&key=\(apiKey)"
            guard let url = URL(string: urlString) else { throw URLError(.badURL) }

            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 60
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")

            let slice = Array(history.suffix(12))
            let contents: [[String: Any]] = slice.enumerated().map { idx, msg in
                var parts: [[String: Any]] = [["text": msg.text]]
                if idx == slice.count - 1, let att = latestAttachment {
                    if let png = att.imagePNG {
                        parts.append(["inlineData": ["mimeType": "image/png", "data": png.base64EncodedString()]])
                    } else if let txt = att.textContent {
                        parts = [["text": "\(msg.text)\n\n[\(att.name)]:\n\(txt)"]]
                    }
                }
                return ["role": msg.role == .user ? "user" : "model", "parts": parts]
            }

            let body: [String: Any] = [
                "systemInstruction": ["parts": [["text": systemPrompt]]],
                "contents": contents
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (bytes, resp) = try await URLSession.shared.bytes(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw NSError(domain: "NotchBuddyAI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Gemini HTTP \(http.statusCode)"])
            }

            for try await line in bytes.lines {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard trimmed.hasPrefix("data:") else { continue }
                let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if let data = payload.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let candidates = json["candidates"] as? [[String: Any]],
                   let content = candidates.first?["content"] as? [String: Any],
                   let parts = content["parts"] as? [[String: Any]],
                   let text = parts.first?["text"] as? String {
                    await onDelta(text)
                }
            }
        }
    }
}
