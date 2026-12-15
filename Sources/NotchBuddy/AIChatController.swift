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

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let role: Role
    let text: String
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
    var persona: AgentPersona = .assistant
    var isSending: Bool = false

    func clear() {
        messages.removeAll()
    }

    func copy(_ message: ChatMessage) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(message.text, forType: .string)
    }

    func send(using prefs: BuddyPreferences) {
        let prompt = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !isSending else { return }

        draft = ""
        messages.append(ChatMessage(role: .user, text: prompt, timestamp: Date()))
        isSending = true

        let history = messages.filter { $0.role != .error }
        let provider = prefs.aiProvider
        let endpoint = prefs.aiEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = prefs.aiModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = prefs.aiApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let systemPrompt = persona.systemPrompt

        Task {
            do {
                let reply = try await Self.requestCompletion(
                    provider: provider,
                    endpoint: endpoint,
                    model: model,
                    apiKey: apiKey,
                    systemPrompt: systemPrompt,
                    history: history
                )
                await MainActor.run {
                    self.messages.append(ChatMessage(role: .assistant, text: reply, timestamp: Date()))
                    self.isSending = false
                }
            } catch {
                await MainActor.run {
                    self.messages.append(ChatMessage(role: .error, text: error.localizedDescription, timestamp: Date()))
                    self.isSending = false
                }
            }
        }
    }

    nonisolated private static func requestCompletion(
        provider: AIProviderKind,
        endpoint: String,
        model: String,
        apiKey: String,
        systemPrompt: String,
        history: [ChatMessage]
    ) async throws -> String {
        switch provider {
        case .openAICompatible:
            guard let url = URL(string: endpoint.isEmpty ? provider.defaultEndpoint : endpoint) else {
                throw URLError(.badURL)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 45
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if !apiKey.isEmpty {
                req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            }

            var apiMessages: [[String: String]] = [["role": "system", "content": systemPrompt]]
            for msg in history.suffix(12) {
                apiMessages.append(["role": msg.role == .user ? "user" : "assistant", "content": msg.text])
            }
            let body: [String: Any] = [
                "model": model.isEmpty ? provider.defaultModel : model,
                "messages": apiMessages,
                "stream": false
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let errText = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
                throw NSError(domain: "NotchBuddyAI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode): \(errText.prefix(160))"])
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let first = choices.first,
                  let message = first["message"] as? [String: Any],
                  let content = message["content"] as? String else {
                throw NSError(domain: "NotchBuddyAI", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unexpected response format from endpoint."])
            }
            return content.trimmingCharacters(in: .whitespacesAndNewlines)

        case .anthropic:
            guard !apiKey.isEmpty else {
                throw NSError(domain: "NotchBuddyAI", code: 401, userInfo: [NSLocalizedDescriptionKey: "Add your Anthropic API key in Customize."])
            }
            guard let url = URL(string: endpoint.isEmpty ? provider.defaultEndpoint : endpoint) else {
                throw URLError(.badURL)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 45
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

            let apiMessages = history.suffix(12).map { msg -> [String: String] in
                ["role": msg.role == .user ? "user" : "assistant", "content": msg.text]
            }
            let body: [String: Any] = [
                "model": model.isEmpty ? provider.defaultModel : model,
                "max_tokens": 1024,
                "system": systemPrompt,
                "messages": apiMessages
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let errText = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
                throw NSError(domain: "NotchBuddyAI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode): \(errText.prefix(160))"])
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let contentArr = json["content"] as? [[String: Any]],
                  let text = contentArr.first?["text"] as? String else {
                throw NSError(domain: "NotchBuddyAI", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unexpected Anthropic response."])
            }
            return text.trimmingCharacters(in: .whitespacesAndNewlines)

        case .gemini:
            guard !apiKey.isEmpty else {
                throw NSError(domain: "NotchBuddyAI", code: 401, userInfo: [NSLocalizedDescriptionKey: "Add your Gemini API key in Customize."])
            }
            let base = endpoint.isEmpty ? provider.defaultEndpoint : endpoint
            let mdl = model.isEmpty ? provider.defaultModel : model
            let urlString = "\(base)/\(mdl):generateContent?key=\(apiKey)"
            guard let url = URL(string: urlString) else {
                throw URLError(.badURL)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 45
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")

            let contents = history.suffix(12).map { msg -> [String: Any] in
                [
                    "role": msg.role == .user ? "user" : "model",
                    "parts": [["text": msg.text]]
                ]
            }
            let body: [String: Any] = [
                "systemInstruction": ["parts": [["text": systemPrompt]]],
                "contents": contents
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let errText = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
                throw NSError(domain: "NotchBuddyAI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode): \(errText.prefix(160))"])
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let candidates = json["candidates"] as? [[String: Any]],
                  let content = candidates.first?["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]],
                  let text = parts.first?["text"] as? String else {
                throw NSError(domain: "NotchBuddyAI", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unexpected Gemini response."])
            }
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}
