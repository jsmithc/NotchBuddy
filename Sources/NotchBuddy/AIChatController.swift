import AppKit
import Foundation
import Observation

enum AgentPersona: String, CaseIterable, Identifiable {
    case assistant = "Assistant"
    case coder = "Coder"
    case concise = "Concise"

    var id: String { rawValue }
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
    var toolEvents: [ToolEvent] = []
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
    var activeToolStatus: String?
    var recentHappyBurst: Bool = false

    var currentMood: BuddyMood {
        if recentHappyBurst { return .happy }
        if let status = activeToolStatus?.lowercased() {
            if status.contains("search") || status.contains("read") || status.contains("check") || status.contains("calc") || status.contains("run") {
                return .searching
            }
            if status.contains("think") {
                return .thinking
            }
        }
        if isSending {
            if let last = messages.last, last.role == .assistant, !last.text.isEmpty {
                return .speaking
            }
            return .thinking
        }
        if !draft.trimmingCharacters(in: .whitespaces).isEmpty {
            return .listening
        }
        return .idle
    }

    var onStartTimerMinutes: (@MainActor @Sendable (Int) -> Void)?
    var onApplyCustomStyle: (@MainActor @Sendable (CustomBuddyStyle) -> Void)?

    func clear() {
        messages.removeAll()
        pendingAttachment = nil
        activeToolStatus = nil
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

        // Browser (No API Key) mode: send directly into signed-in ChatGPT / Claude / Gemini browser session
        if prefs.aiProvider == .webBrowser {
            let service = prefs.webAgent
            var fullPrompt = userDisplay
            if let txt = attachment?.textContent {
                fullPrompt += "\n\n[\(attachment?.name ?? "Attachment")]:\n\(txt)"
            }
            if service == .gemini {
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(fullPrompt, forType: .string)
            }
            NSWorkspace.shared.open(service.promptURL(for: fullPrompt))
            let note = service == .gemini
                ? "Opened Gemini in your browser & copied your prompt — press ⌘V to send."
                : "Sent directly to \(service.rawValue) in your signed-in browser."
            messages.append(ChatMessage(role: .assistant, text: note, attachmentName: nil, timestamp: Date()))
            return
        }

        let assistantPlaceholder = ChatMessage(role: .assistant, text: "", attachmentName: nil, timestamp: Date())
        messages.append(assistantPlaceholder)
        let targetID = assistantPlaceholder.id
        isSending = true
        activeToolStatus = nil

        let history = messages.filter { $0.role != .error && $0.id != targetID }
        let provider = prefs.aiProvider
        let endpoint = prefs.aiEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = prefs.aiModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = prefs.aiApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let currentPersona = persona
        let buddyName = prefs.buddyName
        let timerCallback = onStartTimerMinutes
        let styleCallback = onApplyCustomStyle

        Task {
            do {
                try await Self.runAgentLoop(
                    provider: provider,
                    endpoint: endpoint,
                    model: model,
                    apiKey: apiKey,
                    persona: currentPersona,
                    buddyName: buddyName,
                    history: history,
                    latestAttachment: attachment,
                    onMacAction: { action in
                        await MainActor.run {
                            if action.lowercased().hasPrefix("start_timer:") {
                                let minsStr = String(action.dropFirst("start_timer:".count)).trimmingCharacters(in: .whitespaces)
                                let mins = max(1, Int(minsStr) ?? 15)
                                timerCallback?(mins)
                                return "Started \(mins)-minute timer in NotchBuddy."
                            }
                            return AgentTools.defaultMacAction(action)
                        }
                    },
                    onDesignStyle: { style in
                        await MainActor.run {
                            styleCallback?(style)
                        }
                        return "Saved and equipped custom animated style '\(style.name)' (\(style.bodyShape.rawValue), \(style.primaryHex)/\(style.accentHex), top=\(style.topFeature.rawValue), sides=\(style.sideFeature.rawValue), eyes=\(style.eyeStyle.rawValue), motion=\(style.motion.rawValue), speed=\(style.animSpeed.rawValue), aura=\(style.aura.rawValue))."
                    },
                    onToolStatus: { status in
                        await MainActor.run { self.activeToolStatus = status }
                    },
                    onToolEvent: { event in
                        await MainActor.run {
                            if let idx = self.messages.firstIndex(where: { $0.id == targetID }) {
                                self.messages[idx].toolEvents.append(event)
                            }
                        }
                    },
                    onResetAnswerText: {
                        await MainActor.run {
                            if let idx = self.messages.firstIndex(where: { $0.id == targetID }) {
                                self.messages[idx].text = ""
                            }
                        }
                    },
                    onTextUpdate: { fullCleanText in
                        await MainActor.run {
                            if let idx = self.messages.firstIndex(where: { $0.id == targetID }) {
                                self.messages[idx].text = fullCleanText
                            }
                        }
                    }
                )
                await MainActor.run {
                    if let idx = self.messages.firstIndex(where: { $0.id == targetID }),
                       self.messages[idx].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        self.messages[idx].text = "(No response received)"
                    }
                    self.activeToolStatus = nil
                    self.isSending = false
                    self.recentHappyBurst = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                        self?.recentHappyBurst = false
                    }
                }
            } catch {
                await MainActor.run {
                    self.messages.removeAll { $0.id == targetID && $0.text.isEmpty }
                    self.messages.append(ChatMessage(role: .error, text: error.localizedDescription, attachmentName: nil, timestamp: Date()))
                    self.activeToolStatus = nil
                    self.isSending = false
                    self.recentHappyBurst = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                        self?.recentHappyBurst = false
                    }
                }
            }
        }
    }

    // MARK: - Multi-Turn Agentic Loop (Tool Calling + Web Search across ALL API Providers)

    nonisolated static func runAgentLoop(
        provider: AIProviderKind,
        endpoint: String,
        model: String,
        apiKey: String,
        persona: AgentPersona,
        buddyName: String = "Buddy",
        history: [ChatMessage],
        latestAttachment: ChatAttachment?,
        onMacAction: (@Sendable (String) async -> String)? = nil,
        onDesignStyle: (@Sendable (CustomBuddyStyle) async -> String)? = nil,
        onToolStatus: @escaping @Sendable (String?) async -> Void,
        onToolEvent: @escaping @Sendable (ToolEvent) async -> Void,
        onResetAnswerText: @escaping @Sendable () async -> Void,
        onTextUpdate: @escaping @Sendable (String) async -> Void
    ) async throws {
        let resolvedModel = model.isEmpty ? provider.defaultModel : model
        let tier = ModelSizeTier.classify(modelName: resolvedModel, provider: provider)
        let df = DateFormatter()
        df.dateFormat = "EEEE, MMM d, yyyy h:mm a zzz"
        let systemPrompt = PromptBuilder.systemPrompt(
            persona: persona,
            buddyName: buddyName,
            tier: tier,
            isLocalOrCluster: (provider == .local || provider == .lapis),
            currentDateString: df.string(from: Date()),
            useXMLToolFallback: false
        )

        switch provider {
        case .local, .lapis, .openAICompatible:
            try await runOpenAIAgentLoop(
                provider: provider,
                endpoint: endpoint,
                model: resolvedModel,
                apiKey: apiKey,
                persona: persona,
                tier: tier,
                currentDateString: df.string(from: Date()),
                systemPrompt: systemPrompt,
                history: history,
                latestAttachment: latestAttachment,
                onMacAction: onMacAction,
                onDesignStyle: onDesignStyle,
                onToolStatus: onToolStatus,
                onToolEvent: onToolEvent,
                onResetAnswerText: onResetAnswerText,
                onTextUpdate: onTextUpdate
            )
        case .anthropic:
            try await runAnthropicAgentLoop(
                endpoint: endpoint,
                model: resolvedModel,
                apiKey: apiKey,
                systemPrompt: systemPrompt,
                history: history,
                latestAttachment: latestAttachment,
                onMacAction: onMacAction,
                onDesignStyle: onDesignStyle,
                onToolStatus: onToolStatus,
                onToolEvent: onToolEvent,
                onResetAnswerText: onResetAnswerText,
                onTextUpdate: onTextUpdate
            )
        case .gemini:
            try await runGeminiAgentLoop(
                endpoint: endpoint,
                model: resolvedModel,
                apiKey: apiKey,
                systemPrompt: systemPrompt,
                history: history,
                latestAttachment: latestAttachment,
                onMacAction: onMacAction,
                onDesignStyle: onDesignStyle,
                onToolStatus: onToolStatus,
                onToolEvent: onToolEvent,
                onResetAnswerText: onResetAnswerText,
                onTextUpdate: onTextUpdate
            )
        case .webBrowser:
            return
        }
    }

    // MARK: - OpenAI / Ollama / Lapis / llama.cpp Agent Loop

    nonisolated private static func runOpenAIAgentLoop(
        provider: AIProviderKind,
        endpoint: String,
        model: String,
        apiKey: String,
        persona: AgentPersona,
        tier: ModelSizeTier,
        currentDateString: String,
        systemPrompt: String,
        history: [ChatMessage],
        latestAttachment: ChatAttachment?,
        onMacAction: (@Sendable (String) async -> String)?,
        onDesignStyle: (@Sendable (CustomBuddyStyle) async -> String)?,
        onToolStatus: @escaping @Sendable (String?) async -> Void,
        onToolEvent: @escaping @Sendable (ToolEvent) async -> Void,
        onResetAnswerText: @escaping @Sendable () async -> Void,
        onTextUpdate: @escaping @Sendable (String) async -> Void
    ) async throws {
        guard let url = URL(string: endpoint.isEmpty ? provider.defaultEndpoint : endpoint) else {
            throw URLError(.badURL)
        }

        var apiMessages: [[String: Any]] = [["role": "system", "content": systemPrompt]]
        let slice = Array(history.suffix(10))
        for (idx, msg) in slice.enumerated() {
            let isLast = (idx == slice.count - 1)
            let role = msg.role == .user ? "user" : "assistant"
            if isLast, let att = latestAttachment {
                if let png = att.imagePNG {
                    apiMessages.append([
                        "role": role,
                        "content": [
                            ["type": "text", "text": msg.text],
                            ["type": "image_url", "image_url": ["url": "data:image/png;base64,\(png.base64EncodedString())"]]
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

        let maxRounds = 4
        var useNativeTools = true
        let maxTokens: Int = (tier == .small) ? 1024 : (tier == .medium ? 1536 : 2048)

        for round in 0..<maxRounds {
            let result = try await streamOpenAITurn(
                url: url,
                model: model,
                apiKey: apiKey,
                messages: apiMessages,
                includeTools: useNativeTools,
                temperature: tier == .small ? 0.2 : 0.5,
                maxTokens: maxTokens,
                onThinking: {
                    await onToolStatus("Thinking…")
                },
                onVisibleText: { visible in
                    await onToolStatus(nil)
                    await onTextUpdate(visible)
                }
            )

            // If server rejected `tools` schema (older local backends), switch system prompt to XML fallback and retry once
            if result.rejectedToolsSchema && useNativeTools {
                useNativeTools = false
                apiMessages[0] = [
                    "role": "system",
                    "content": PromptBuilder.systemPrompt(
                        persona: persona,
                        tier: tier,
                        isLocalOrCluster: (provider == .local || provider == .lapis),
                        currentDateString: currentDateString,
                        useXMLToolFallback: true
                    )
                ]
                continue
            }

            // Collect native tool calls OR fallback text-tag tool calls
            var toolCalls = result.nativeToolCalls
            let usedTextFallback: Bool
            if toolCalls.isEmpty {
                let parsed = AgentTools.parseTextToolCalls(from: result.rawContent)
                if !parsed.isEmpty {
                    toolCalls = parsed
                    usedTextFallback = true
                } else {
                    usedTextFallback = false
                }
            } else {
                usedTextFallback = false
            }

            if toolCalls.isEmpty {
                let finalClean = AgentTools.stripToolCallMarkup(from: result.rawContent)
                await onTextUpdate(finalClean)
                return
            }

            // Execute tool calls and feed observations back
            await onResetAnswerText()

            if usedTextFallback {
                apiMessages.append(["role": "assistant", "content": result.rawContent])
                var observationBlocks: [String] = []
                for tc in toolCalls.prefix(2) {
                    await onToolStatus(statusLabel(for: tc))
                    let (output, event) = await AgentTools.execute(tc, onMacAction: { act in
                        if let onMacAction { return await onMacAction(act) }
                        return await AgentTools.defaultMacAction(act)
                    }, onDesignStyle: onDesignStyle)
                    await onToolEvent(event)
                    observationBlocks.append("Tool `\(tc.name)` result:\n\(output)")
                }
                let reminder = (round == maxRounds - 2)
                    ? "\n\nNow provide your final verified answer concisely without calling more tools."
                    : "\n\nVerify the observation above. If you have enough evidence, write your final concise answer (no <tool_call> tags). Otherwise make one refined tool call."
                apiMessages.append([
                    "role": "user",
                    "content": observationBlocks.joined(separator: "\n\n") + reminder
                ])
            } else {
                // Standard OpenAI tool_calls + role:"tool" messages
                let assistantToolCallsPayload: [[String: Any]] = toolCalls.map { tc in
                    let argJSON = (try? JSONSerialization.data(withJSONObject: tc.arguments))
                        .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
                    return [
                        "id": tc.id,
                        "type": "function",
                        "function": [
                            "name": tc.name,
                            "arguments": argJSON
                        ]
                    ]
                }
                apiMessages.append([
                    "role": "assistant",
                    "content": result.rawContent.isEmpty ? NSNull() : result.rawContent,
                    "tool_calls": assistantToolCallsPayload
                ])

                for tc in toolCalls.prefix(3) {
                    await onToolStatus(statusLabel(for: tc))
                    let (output, event) = await AgentTools.execute(tc, onMacAction: { act in
                        if let onMacAction { return await onMacAction(act) }
                        return await AgentTools.defaultMacAction(act)
                    }, onDesignStyle: onDesignStyle)
                    await onToolEvent(event)
                    apiMessages.append([
                        "role": "tool",
                        "tool_call_id": tc.id,
                        "name": tc.name,
                        "content": output
                    ])
                }
            }
            await onToolStatus(nil)
        }
    }

    private struct OpenAITurnResult: Sendable {
        let rawContent: String
        let nativeToolCalls: [ParsedToolCall]
        let rejectedToolsSchema: Bool
    }

    nonisolated private static func streamOpenAITurn(
        url: URL,
        model: String,
        apiKey: String,
        messages: [[String: Any]],
        includeTools: Bool,
        temperature: Double,
        maxTokens: Int,
        onThinking: @escaping @Sendable () async -> Void,
        onVisibleText: @escaping @Sendable (String) async -> Void
    ) async throws -> OpenAITurnResult {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        var body: [String: Any] = [
            "model": model,
            "messages": messages,
            "temperature": temperature,
            "max_tokens": maxTokens,
            "stream": true
        ]
        if includeTools {
            body["tools"] = AgentTools.openAIToolsSchema
            body["tool_choice"] = "auto"
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            if includeTools && (http.statusCode == 400 || http.statusCode == 422) {
                return OpenAITurnResult(rawContent: "", nativeToolCalls: [], rejectedToolsSchema: true)
            }
            throw NSError(domain: "NotchBuddyAI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode) from \(url.host ?? "endpoint")"])
        }

        var rawContent = ""
        var rawFallback = ""
        var receivedSSE = false
        var notifiedThinking = false

        // Accumulate streaming tool_calls by index
        struct ToolCallAcc {
            var id: String = ""
            var name: String = ""
            var argumentsJSON: String = ""
        }
        var accMap: [Int: ToolCallAcc] = [:]

        for try await line in bytes.lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("data:") {
                receivedSSE = true
                let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if payload == "[DONE]" { break }
                guard let data = payload.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let choices = json["choices"] as? [[String: Any]],
                      let delta = choices.first?["delta"] as? [String: Any] else { continue }

                if let rc = delta["reasoning_content"] as? String, !rc.isEmpty, !notifiedThinking {
                    notifiedThinking = true
                    await onThinking()
                }

                if let content = delta["content"] as? String, !content.isEmpty {
                    rawContent += content
                    if !rawContent.contains("<tool_call>") && !rawContent.contains("<function_call>") {
                        let visible = AgentTools.stripThinkingBlocks(from: rawContent)
                        if !visible.isEmpty {
                            await onVisibleText(visible)
                        }
                    }
                }

                if let tcDeltas = delta["tool_calls"] as? [[String: Any]] {
                    for tc in tcDeltas {
                        let idx = (tc["index"] as? Int) ?? 0
                        var acc = accMap[idx] ?? ToolCallAcc()
                        if let id = tc["id"] as? String, !id.isEmpty { acc.id = id }
                        if let fn = tc["function"] as? [String: Any] {
                            if let name = fn["name"] as? String, !name.isEmpty { acc.name += name }
                            if let args = fn["arguments"] as? String { acc.argumentsJSON += args }
                        }
                        accMap[idx] = acc
                    }
                }
            } else if !trimmed.isEmpty {
                rawFallback += trimmed
            }
        }

        // Non-streaming JSON fallback
        if !receivedSSE, let data = rawFallback.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let choices = json["choices"] as? [[String: Any]],
           let msg = choices.first?["message"] as? [String: Any] {
            if let content = msg["content"] as? String {
                rawContent = content
            }
            if let tcs = msg["tool_calls"] as? [[String: Any]] {
                for (i, tc) in tcs.enumerated() {
                    var acc = ToolCallAcc()
                    acc.id = (tc["id"] as? String) ?? "call_\(i)"
                    if let fn = tc["function"] as? [String: Any] {
                        acc.name = (fn["name"] as? String) ?? ""
                        acc.argumentsJSON = (fn["arguments"] as? String) ?? "{}"
                    }
                    accMap[i] = acc
                }
            }
        }

        let nativeCalls: [ParsedToolCall] = accMap.keys.sorted().compactMap { idx in
            guard let acc = accMap[idx], !acc.name.isEmpty else { return nil }
            var args: [String: String] = [:]
            if let d = acc.argumentsJSON.data(using: .utf8),
               let dict = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                for (k, v) in dict { args[k] = "\(v)" }
            }
            return ParsedToolCall(
                id: acc.id.isEmpty ? "call_\(idx)" : acc.id,
                name: acc.name,
                arguments: args
            )
        }

        return OpenAITurnResult(rawContent: rawContent, nativeToolCalls: nativeCalls, rejectedToolsSchema: false)
    }

    // MARK: - Anthropic Claude Agent Loop (Native tool_use / tool_result)

    nonisolated private static func runAnthropicAgentLoop(
        endpoint: String,
        model: String,
        apiKey: String,
        systemPrompt: String,
        history: [ChatMessage],
        latestAttachment: ChatAttachment?,
        onMacAction: (@Sendable (String) async -> String)?,
        onDesignStyle: (@Sendable (CustomBuddyStyle) async -> String)?,
        onToolStatus: @escaping @Sendable (String?) async -> Void,
        onToolEvent: @escaping @Sendable (ToolEvent) async -> Void,
        onResetAnswerText: @escaping @Sendable () async -> Void,
        onTextUpdate: @escaping @Sendable (String) async -> Void
    ) async throws {
        guard !apiKey.isEmpty else {
            throw NSError(domain: "NotchBuddyAI", code: 401, userInfo: [NSLocalizedDescriptionKey: "Add your Anthropic API key in Customize (or switch to Browser mode)."])
        }
        guard let url = URL(string: endpoint.isEmpty ? AIProviderKind.anthropic.defaultEndpoint : endpoint) else {
            throw URLError(.badURL)
        }

        let slice = Array(history.suffix(10))
        var apiMessages: [[String: Any]] = slice.enumerated().map { idx, msg in
            let role = msg.role == .user ? "user" : "assistant"
            if idx == slice.count - 1, let att = latestAttachment {
                if let png = att.imagePNG {
                    return [
                        "role": role,
                        "content": [
                            ["type": "image", "source": ["type": "base64", "media_type": "image/png", "data": png.base64EncodedString()]],
                            ["type": "text", "text": msg.text]
                        ]
                    ]
                } else if let txt = att.textContent {
                    return ["role": role, "content": "\(msg.text)\n\n[\(att.name)]:\n\(txt)"]
                }
            }
            return ["role": role, "content": msg.text]
        }

        for _ in 0..<4 {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 60
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

            let body: [String: Any] = [
                "model": model,
                "max_tokens": 1024,
                "system": systemPrompt,
                "tools": AgentTools.anthropicToolsSchema,
                "messages": apiMessages
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw NSError(domain: "NotchBuddyAI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Anthropic HTTP \(http.statusCode)"])
            }

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let blocks = json["content"] as? [[String: Any]] else {
                throw NSError(domain: "NotchBuddyAI", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unexpected Anthropic response."])
            }

            var textParts: [String] = []
            var toolCalls: [ParsedToolCall] = []

            for b in blocks {
                let type = b["type"] as? String
                if type == "text", let t = b["text"] as? String {
                    textParts.append(t)
                } else if type == "tool_use",
                          let id = b["id"] as? String,
                          let name = b["name"] as? String {
                    var args: [String: String] = [:]
                    if let input = b["input"] as? [String: Any] {
                        for (k, v) in input { args[k] = "\(v)" }
                    }
                    toolCalls.append(ParsedToolCall(id: id, name: name, arguments: args))
                }
            }

            if toolCalls.isEmpty {
                await onTextUpdate(textParts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
                return
            }

            await onResetAnswerText()
            apiMessages.append(["role": "assistant", "content": blocks])

            var toolResults: [[String: Any]] = []
            for tc in toolCalls.prefix(3) {
                await onToolStatus(statusLabel(for: tc))
                let (output, event) = await AgentTools.execute(tc, onMacAction: { act in
                    if let onMacAction { return await onMacAction(act) }
                    return await AgentTools.defaultMacAction(act)
                }, onDesignStyle: onDesignStyle)
                await onToolEvent(event)
                toolResults.append([
                    "type": "tool_result",
                    "tool_use_id": tc.id,
                    "content": output
                ])
            }
            apiMessages.append(["role": "user", "content": toolResults])
            await onToolStatus(nil)
        }
    }

    // MARK: - Google Gemini Agent Loop (Native functionCall / functionResponse)

    nonisolated private static func runGeminiAgentLoop(
        endpoint: String,
        model: String,
        apiKey: String,
        systemPrompt: String,
        history: [ChatMessage],
        latestAttachment: ChatAttachment?,
        onMacAction: (@Sendable (String) async -> String)?,
        onDesignStyle: (@Sendable (CustomBuddyStyle) async -> String)?,
        onToolStatus: @escaping @Sendable (String?) async -> Void,
        onToolEvent: @escaping @Sendable (ToolEvent) async -> Void,
        onResetAnswerText: @escaping @Sendable () async -> Void,
        onTextUpdate: @escaping @Sendable (String) async -> Void
    ) async throws {
        guard !apiKey.isEmpty else {
            throw NSError(domain: "NotchBuddyAI", code: 401, userInfo: [NSLocalizedDescriptionKey: "Add your Gemini API key in Customize (or switch to Browser mode)."])
        }
        let base = endpoint.isEmpty ? AIProviderKind.gemini.defaultEndpoint : endpoint
        guard let url = URL(string: "\(base)/\(model):generateContent?key=\(apiKey)") else {
            throw URLError(.badURL)
        }

        let slice = Array(history.suffix(10))
        var contents: [[String: Any]] = slice.enumerated().map { idx, msg in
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

        for _ in 0..<4 {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 60
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")

            let body: [String: Any] = [
                "systemInstruction": ["parts": [["text": systemPrompt]]],
                "tools": AgentTools.geminiToolsSchema,
                "contents": contents
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw NSError(domain: "NotchBuddyAI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Gemini HTTP \(http.statusCode)"])
            }

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let candidates = json["candidates"] as? [[String: Any]],
                  let content = candidates.first?["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]] else {
                throw NSError(domain: "NotchBuddyAI", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unexpected Gemini response."])
            }

            var textParts: [String] = []
            var toolCalls: [ParsedToolCall] = []

            for part in parts {
                if let t = part["text"] as? String {
                    textParts.append(t)
                } else if let fc = part["functionCall"] as? [String: Any],
                          let name = fc["name"] as? String {
                    var args: [String: String] = [:]
                    if let rawArgs = fc["args"] as? [String: Any] {
                        for (k, v) in rawArgs { args[k] = "\(v)" }
                    }
                    toolCalls.append(ParsedToolCall(id: "gem_\(UUID().uuidString.prefix(6))", name: name, arguments: args))
                }
            }

            if toolCalls.isEmpty {
                await onTextUpdate(textParts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
                return
            }

            await onResetAnswerText()
            contents.append(["role": "model", "parts": parts])

            var responseParts: [[String: Any]] = []
            for tc in toolCalls.prefix(3) {
                await onToolStatus(statusLabel(for: tc))
                let (output, event) = await AgentTools.execute(tc, onMacAction: { act in
                    if let onMacAction { return await onMacAction(act) }
                    return await AgentTools.defaultMacAction(act)
                }, onDesignStyle: onDesignStyle)
                await onToolEvent(event)
                responseParts.append([
                    "functionResponse": [
                        "name": tc.name,
                        "response": ["result": output]
                    ]
                ])
            }
            contents.append(["role": "user", "parts": responseParts])
            await onToolStatus(nil)
        }
    }

    nonisolated private static func statusLabel(for call: ParsedToolCall) -> String {
        switch call.name {
        case "web_search": return "Searching: \(call.arguments["query"] ?? "web")…"
        case "fetch_url": return "Reading webpage…"
        case "calculate": return "Calculating \(call.arguments["expression"] ?? "")…"
        case "get_current_time": return "Checking time…"
        case "get_clipboard": return "Reading clipboard…"
        case "run_macos_action": return "Running \(call.arguments["action"] ?? "action")…"
        case "design_buddy_style": return "Designing \(call.arguments["name"] ?? "new look")…"
        default: return "Running \(call.name)…"
        }
    }
}
