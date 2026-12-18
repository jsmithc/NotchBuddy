import AppKit
import Foundation
import Observation

enum AgentPersona: String, CaseIterable, Identifiable, Codable {
    case assistant = "Assistant"
    case coder = "Coder"
    case concise = "Concise"

    var id: String { rawValue }
    var isCoderFamily: Bool { self == .coder || self == .concise }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if raw == "Assistant" || raw == "Chat" {
            self = .assistant
        } else if let matched = AgentPersona(rawValue: raw) {
            self = matched
        } else {
            self = .assistant
        }
    }
}

struct ChatAttachment: Identifiable, Equatable, Codable {
    var id = UUID()
    let name: String
    let imagePNG: Data?
    let textContent: String?
}

struct ChatMessage: Identifiable, Equatable, Codable {
    var id = UUID()
    let role: Role
    var text: String
    let attachmentName: String?
    var toolEvents: [ToolEvent] = []
    let timestamp: Date

    enum Role: String, Codable {
        case user
        case assistant
        case error
    }
}

struct ChatSession: Identifiable, Codable {
    static let defaultTitle = "New conversation"
    static func isDefaultTitle(_ title: String) -> Bool {
        title == defaultTitle || title == "New Chat" || title == "New chat"
    }
    let id: UUID
    var title: String
    var messages: [ChatMessage] = []
    var draft: String = ""
    var pendingAttachment: ChatAttachment?
    var persona: AgentPersona = .assistant
    /// Optional per-session override. Nil follows the current persona's context default.
    var effort: AgentEffort?
    /// Optional folder where Coder file tools and shell commands start. Nil uses the home folder.
    var projectFolder: String?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var isSending: Bool = false
    var isStreamingText: Bool = false
    var loadingStatus: String?
    var activeToolStatus: String?
    var activeToolKind: String?

    enum CodingKeys: String, CodingKey {
        case id, title, messages, draft, pendingAttachment, persona, effort, projectFolder, createdAt, updatedAt
    }

    init(id: UUID = UUID(), title: String = ChatSession.defaultTitle, persona: AgentPersona = .assistant) {
        self.id = id
        self.title = title
        self.persona = persona
    }
}

struct PendingShellConfirmation: Identifiable {
    let id = UUID()
    let sessionID: UUID
    let prompt: ShellSafetyPrompt
}

@MainActor
@Observable
final class AIChatController {
    var sessions: [ChatSession] { didSet { scheduleSave() } }
    var activeSessionID: UUID
    var recentHappyBurst: Bool = false
    var recentCompletionLabel: String? = nil
    var recentCompletionSucceeded: Bool = true
    var pendingShellConfirmation: PendingShellConfirmation?
    @ObservationIgnored private var shellConfirmationContinuation: CheckedContinuation<Bool, Never>?
    /// Commands the user canceled during the current turn. A model retry is declined without another card until the next user message.
    @ObservationIgnored private var declinedShellCommands: [UUID: Set<String>] = [:]
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var completionClearTask: Task<Void, Never>?
    var anySending: Bool { sessions.contains { $0.isSending } }
    var loadingStatus: String? { activeSession?.loadingStatus }

    /// The session currently doing live work (prefers the active session if sending, else the most recent sending session).
    var activeWorkingSession: ChatSession? {
        if let active = activeSession, active.isSending { return active }
        return sessions.first(where: { $0.isSending })
    }

    struct WingProgressSnapshot: Equatable {
        let label: String
        let icon: String
        let isIndeterminate: Bool
        let isStreaming: Bool
        let isDone: Bool
        let isError: Bool
    }

    /// Real-time concise progress state for the collapsed right wing.
    var liveWingProgress: WingProgressSnapshot? {
        if let working = activeWorkingSession {
            if let tool = working.activeToolStatus?.trimmingCharacters(in: .whitespacesAndNewlines), !tool.isEmpty {
                let lower = tool.lowercased()
                if lower.contains("search") || lower.contains("grep") {
                    return WingProgressSnapshot(label: "Searching", icon: "magnifyingglass", isIndeterminate: true, isStreaming: false, isDone: false, isError: false)
                }
                if lower.contains("fetch") || lower.contains("url") || lower.contains("page") {
                    return WingProgressSnapshot(label: "Fetching", icon: "globe", isIndeterminate: true, isStreaming: false, isDone: false, isError: false)
                }
                if lower.contains("screen") || lower.contains("view") {
                    return WingProgressSnapshot(label: "Viewing", icon: "display", isIndeterminate: true, isStreaming: false, isDone: false, isError: false)
                }
                if lower.contains("read") || lower.contains("list") || lower.contains("dir") {
                    return WingProgressSnapshot(label: "Reading", icon: "doc.text", isIndeterminate: true, isStreaming: false, isDone: false, isError: false)
                }
                if lower.contains("edit") || lower.contains("write") {
                    return WingProgressSnapshot(label: "Editing", icon: "pencil", isIndeterminate: true, isStreaming: false, isDone: false, isError: false)
                }
                if lower.contains("run") || lower.contains("shell") || lower.contains("command") {
                    return WingProgressSnapshot(label: "Running", icon: "terminal.fill", isIndeterminate: true, isStreaming: false, isDone: false, isError: false)
                }
                if lower.contains("style") || lower.contains("design") {
                    return WingProgressSnapshot(label: "Styling", icon: "paintpalette.fill", isIndeterminate: true, isStreaming: false, isDone: false, isError: false)
                }
                if lower.contains("calc") {
                    return WingProgressSnapshot(label: "Solving", icon: "function", isIndeterminate: true, isStreaming: false, isDone: false, isError: false)
                }
                return WingProgressSnapshot(label: "Thinking", icon: "sparkles", isIndeterminate: true, isStreaming: false, isDone: false, isError: false)
            }
            if working.isStreamingText {
                return WingProgressSnapshot(label: "Replying", icon: "text.bubble.fill", isIndeterminate: false, isStreaming: true, isDone: false, isError: false)
            }
            if let loading = working.loadingStatus?.lowercased() {
                if loading.contains("local") || loading.contains("prepar") || loading.contains("start") {
                    return WingProgressSnapshot(label: "Loading", icon: "bolt.horizontal.fill", isIndeterminate: true, isStreaming: false, isDone: false, isError: false)
                }
                if loading.contains("connect") || loading.contains("choos") {
                    return WingProgressSnapshot(label: "Linking", icon: "antenna.radiowaves.left.and.right", isIndeterminate: true, isStreaming: false, isDone: false, isError: false)
                }
            }
            return WingProgressSnapshot(label: "Thinking", icon: "sparkles", isIndeterminate: true, isStreaming: false, isDone: false, isError: false)
        }

        if let doneLabel = recentCompletionLabel {
            return WingProgressSnapshot(
                label: doneLabel,
                icon: recentCompletionSucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                isIndeterminate: false,
                isStreaming: false,
                isDone: recentCompletionSucceeded,
                isError: !recentCompletionSucceeded
            )
        }
        return nil
    }

    func wingMood(voicePhase: BuddyVoiceController.Phase) -> BuddyMood {
        switch voicePhase {
        case .listening:
            return .listening
        case .transcribing:
            return .thinking
        case .idle, .error:
            break
        }
        if let working = activeWorkingSession {
            if working.loadingStatus != nil { return .thinking }
            if let status = working.activeToolStatus?.lowercased() {
                if status.contains("search") || status.contains("read") || status.contains("screen") || status.contains("grep") || status.contains("list") || status.contains("check") || status.contains("calc") || status.contains("run") {
                    return .searching
                }
                return .thinking
            }
            return working.isStreamingText ? .speaking : .thinking
        }
        if recentHappyBurst { return .happy }
        return currentMood
    }
    private var archiveURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchBuddy/chats.json")
    }
    private func scheduleSave() {
        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return }
        guard saveTask == nil else { return }
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            self?.saveTask = nil
            self?.save()
        }
    }
    func save() {
        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return }
        guard let data = try? JSONEncoder().encode(sessions) else { return }
        try? FileManager.default.createDirectory(at: archiveURL.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? data.write(to: archiveURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: archiveURL.path)
    }
    func cancel(sessionID: UUID? = nil) {
        let id = sessionID ?? activeSessionID
        if pendingShellConfirmation?.sessionID == id { resolveShellConfirmation(false) }
        tasks[id]?.cancel()
    }
    func stop() {
        if pendingShellConfirmation != nil { resolveShellConfirmation(false) }
        for task in tasks.values { task.cancel() }
        save()
    }

    private func shellCommandKey(_ command: String) -> String {
        command.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// Shows an in-chat confirmation card for a destructive shell command from Coder.
    func requestShellConfirmation(_ prompt: ShellSafetyPrompt, sessionID: UUID) async -> Bool {
        if Task.isCancelled { return false }
        if declinedShellCommands[sessionID]?.contains(shellCommandKey(prompt.command)) == true { return false }
        if pendingShellConfirmation != nil { resolveShellConfirmation(false) }
        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            pendingShellConfirmation = PendingShellConfirmation(sessionID: sessionID, prompt: prompt)
            shellConfirmationContinuation = continuation
        }
    }

    func resolveShellConfirmation(_ allow: Bool) {
        let pending = pendingShellConfirmation
        if !allow, let pending {
            declinedShellCommands[pending.sessionID, default: []].insert(shellCommandKey(pending.prompt.command))
        }
        pendingShellConfirmation = nil
        let continuation = shellConfirmationContinuation
        shellConfirmationContinuation = nil
        continuation?.resume(returning: allow)
    }

    private var activeIndex: Int {
        sessions.firstIndex(where: { $0.id == activeSessionID }) ?? 0
    }

    var activeSession: ChatSession? {
        sessions.first(where: { $0.id == activeSessionID })
    }

    var messages: [ChatMessage] {
        get { sessions.indices.contains(activeIndex) ? sessions[activeIndex].messages : [] }
        set {
            guard sessions.indices.contains(activeIndex) else { return }
            sessions[activeIndex].messages = newValue
        }
    }

    var draft: String {
        get { sessions.indices.contains(activeIndex) ? sessions[activeIndex].draft : "" }
        set {
            guard sessions.indices.contains(activeIndex) else { return }
            sessions[activeIndex].draft = newValue
        }
    }

    var pendingAttachment: ChatAttachment? {
        get { sessions.indices.contains(activeIndex) ? sessions[activeIndex].pendingAttachment : nil }
        set {
            guard sessions.indices.contains(activeIndex) else { return }
            sessions[activeIndex].pendingAttachment = newValue
        }
    }

    var persona: AgentPersona {
        get { sessions.indices.contains(activeIndex) ? sessions[activeIndex].persona : .assistant }
        set {
            guard sessions.indices.contains(activeIndex) else { return }
            sessions[activeIndex].persona = newValue
        }
    }

    var effort: AgentEffort? {
        get { sessions.indices.contains(activeIndex) ? sessions[activeIndex].effort : nil }
        set {
            guard sessions.indices.contains(activeIndex) else { return }
            sessions[activeIndex].effort = newValue
        }
    }

    var projectFolder: String? {
        get { sessions.indices.contains(activeIndex) ? sessions[activeIndex].projectFolder : nil }
        set {
            guard sessions.indices.contains(activeIndex) else { return }
            sessions[activeIndex].projectFolder = newValue
            sessions[activeIndex].updatedAt = Date()
        }
    }

    var isSending: Bool {
        sessions.indices.contains(activeIndex) ? sessions[activeIndex].isSending : false
    }

    var activeToolStatus: String? {
        sessions.indices.contains(activeIndex) ? sessions[activeIndex].activeToolStatus : nil
    }

    var activeToolKind: String? {
        sessions.indices.contains(activeIndex) ? sessions[activeIndex].activeToolKind : nil
    }

    var isStreamingText: Bool {
        sessions.indices.contains(activeIndex) ? sessions[activeIndex].isStreamingText : false
    }

    var currentMood: BuddyMood {
        if loadingStatus != nil { return .thinking }
        if let status = activeToolStatus?.lowercased() {
            if status.contains("search") || status.contains("read") || status.contains("screen") || status.contains("grep") || status.contains("list") || status.contains("check") || status.contains("calc") || status.contains("run") {
                return .searching
            }
            return .thinking
        }
        if isSending {
            // ONLY appear to be talking while response tokens are actively streaming to the user!
            return isStreamingText ? .speaking : .thinking
        }
        if recentHappyBurst { return .happy }
        if !draft.trimmingCharacters(in: .whitespaces).isEmpty {
            return .listening
        }
        return .idle
    }

    var onProviderFailure: (@MainActor (AIProviderKind) -> Void)?
    var beforeSend: (@MainActor () async -> Void)?
    var onStartTimerMinutes: (@MainActor @Sendable (Int) -> Void)?
    var onApplyCustomStyle: (@MainActor @Sendable (CustomBuddyStyle) -> Void)?
    var onConnectedToolCall: (@MainActor @Sendable (String, [String: String]) async -> ToolExecutionResult?)?
    var connectedToolSchemasProvider: (@MainActor () -> [[String: Any]])?
    var onAnswerFinished: (@MainActor (String, UUID) -> Void)?
    /// Starts the built-in Morning Brief. Returns false when it has been deleted.
    var onRunMorningBrief: (@MainActor () -> Bool)?
    var systemPromptSuffixProvider: (@MainActor () -> String)?

    init() {
        let initial = ChatSession()
        self.sessions = [initial]
        self.activeSessionID = initial.id
        if let data = try? Data(contentsOf: archiveURL), var restored = try? JSONDecoder().decode([ChatSession].self, from: data), !restored.isEmpty {
            for idx in restored.indices {
                restored[idx].isSending = false
                restored[idx].activeToolStatus = nil
                restored[idx].activeToolKind = nil
                restored[idx].loadingStatus = nil
                if ChatSession.isDefaultTitle(restored[idx].title) { restored[idx].title = ChatSession.defaultTitle }
            }
            self.sessions = restored
            self.activeSessionID = restored[0].id
        }
    }

    @discardableResult
    func newChat(persona: AgentPersona? = nil) -> UUID {
        var session = ChatSession(persona: persona ?? self.persona)
        session.effort = effort
        sessions.insert(session, at: 0)
        sessions[0].updatedAt = Date()
        activeSessionID = session.id
        return session.id
    }

    func selectChat(_ id: UUID) {
        guard sessions.contains(where: { $0.id == id }) else { return }
        activeSessionID = id
    }

    func session(withID id: UUID) -> ChatSession? {
        sessions.first(where: { $0.id == id })
    }

    func deleteActiveChat() {
        cancel()
        guard sessions.count > 1 else {
            clear()
            return
        }
        sessions.removeAll { $0.id == activeSessionID }
        if let first = sessions.first {
            activeSessionID = first.id
        }
    }

    func clear() {
        clear(sessionID: activeSessionID)
    }

    func clear(sessionID: UUID) {
        if pendingShellConfirmation?.sessionID == sessionID { resolveShellConfirmation(false) }
        tasks[sessionID]?.cancel()
        tasks[sessionID] = nil
        guard let idx = sessions.firstIndex(where: { $0.id == sessionID }) else { return }
        if sessionID == activeSessionID { cancel() }
        sessions[idx].messages.removeAll()
        sessions[idx].pendingAttachment = nil
        sessions[idx].activeToolStatus = nil
        sessions[idx].activeToolKind = nil
        sessions[idx].loadingStatus = nil
        sessions[idx].isSending = false
        sessions[idx].isStreamingText = false
        sessions[idx].title = ChatSession.defaultTitle
        sessions[idx].updatedAt = Date()
    }

    // MARK: - Slash Commands

    /// Runs a typed slash command in a session. UI callers use this before sending text to the model.
    @discardableResult
    func runSlashCommand(_ raw: String, using prefs: BuddyPreferences, in explicitSessionID: UUID? = nil) async -> SlashCommandOutcome {
        let targetID = explicitSessionID ?? activeSessionID
        guard let idx = sessions.firstIndex(where: { $0.id == targetID }) else { return .notACommand }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("/") else { return .notACommand }

        guard let parsed = SlashCommands.command(from: trimmed) else {
            let firstToken = trimmed.split(separator: " ").first.map(String.init) ?? trimmed
            if trimmed.contains(" ") { return .notACommand }
            DiagnosticsLog.append("Slash command unknown")
            appendLocalCommandExchange(
                sessionID: targetID,
                raw: trimmed,
                reply: "Unknown command `\(firstToken)`. Type `/help` to see all commands.",
                event: ToolEvent(toolName: "run_chat_command", summary: "Unknown command", succeeded: false)
            )
            return .handled
        }

        if sessions[idx].isSending {
            tasks[targetID]?.cancel()
            tasks[targetID] = nil
            sessions[idx].isSending = false
            sessions[idx].isStreamingText = false
            sessions[idx].activeToolStatus = nil
            sessions[idx].activeToolKind = nil
            sessions[idx].loadingStatus = nil
        }

        switch parsed.command.name {
        case "new":
            let newID = newChat(persona: sessions[idx].persona)
            return .newSession(newID)
        case "clear":
            clear(sessionID: targetID)
            return .handled
        default:
            let result = await executeSlashCommand(name: parsed.command.name, args: parsed.args, prefs: prefs, sessionID: targetID)
            DiagnosticsLog.append("Slash command /\(parsed.command.name): \(result.event.succeeded ? "ok" : "failed")")
            appendLocalCommandExchange(sessionID: targetID, raw: trimmed, reply: result.output, event: result.event)
            return .handled
        }
    }

    private func appendLocalCommandExchange(sessionID: UUID, raw: String, reply: String, event: ToolEvent) {
        guard let idx = sessions.firstIndex(where: { $0.id == sessionID }) else { return }
        if sessions[idx].messages.isEmpty || ChatSession.isDefaultTitle(sessions[idx].title) {
            sessions[idx].title = Self.makeTitle(from: raw, attachmentName: nil)
        }
        sessions[idx].pendingAttachment = nil
        sessions[idx].draft = ""
        sessions[idx].messages.append(ChatMessage(role: .user, text: raw, attachmentName: nil, timestamp: Date()))
        var assistant = ChatMessage(role: .assistant, text: reply, attachmentName: nil, timestamp: Date())
        assistant.toolEvents = [event]
        sessions[idx].messages.append(assistant)
        sessions[idx].updatedAt = Date()
    }

    private func slashUsageResult(for command: SlashCommand) -> ToolExecutionResult {
        ToolExecutionResult(
            output: "Usage: `\(command.usage)`\n\(command.summary).",
            event: ToolEvent(toolName: "run_chat_command", summary: "Usage: \(command.token)", succeeded: false)
        )
    }

    private func executeSlashCommand(name: String, args: String, prefs: BuddyPreferences, sessionID: UUID) async -> ToolExecutionResult {
        let command = SlashCommands.all.first(where: { $0.name == name })
        let trimmedArgs = args.trimmingCharacters(in: .whitespacesAndNewlines)

        switch name {
        case "help":
            return ToolExecutionResult(
                output: SlashCommands.helpText(),
                event: ToolEvent(toolName: "run_chat_command", summary: "Showed slash commands", succeeded: true)
            )
        case "effort":
            guard let effortIdx = sessions.firstIndex(where: { $0.id == sessionID }) else {
                return ToolExecutionResult(output: "This conversation is no longer available.", event: ToolEvent(toolName: "run_chat_command", summary: "Missing conversation", succeeded: false))
            }
            let effortModelLimit: Int? = (prefs.aiProvider == .local || prefs.aiProvider == .lapis)
                ? AgentContextBudget.modelLimit(provider: prefs.aiProvider, localModelPath: prefs.localModelPath, modelName: prefs.aiModel)
                : nil
            if trimmedArgs.isEmpty {
                let current = sessions[effortIdx]
                let summary = AgentContextBudget.summary(maximum: prefs.localContext, persona: current.persona, override: current.effort, modelLimit: effortModelLimit)
                let origin = current.effort == nil ? "mode default" : "manual override"
                return ToolExecutionResult(
                    output: "Context effort: **\(summary)** (\(origin)). Use `/effort low`, `/effort med`, `/effort high`, or `/effort auto` for mode defaults.",
                    event: ToolEvent(toolName: "run_chat_command", summary: "Showed context effort", succeeded: true)
                )
            }
            if ["auto", "default"].contains(trimmedArgs.lowercased()) {
                sessions[effortIdx].effort = nil
                let current = sessions[effortIdx]
                let summary = AgentContextBudget.summary(maximum: prefs.localContext, persona: current.persona, override: nil, modelLimit: effortModelLimit)
                return ToolExecutionResult(
                    output: "Restored **\(current.persona.rawValue)** mode defaults: **\(summary)** for Local and Lapis API models. Applies on your next message.",
                    event: ToolEvent(toolName: "run_chat_command", summary: "Restored mode context", succeeded: true)
                )
            }
            guard let selected = AgentEffort.parse(trimmedArgs) else { return slashUsageResult(for: command ?? SlashCommands.all[0]) }
            sessions[effortIdx].effort = selected
            let current = sessions[effortIdx]
            let summary = AgentContextBudget.summary(maximum: prefs.localContext, persona: current.persona, override: selected, modelLimit: effortModelLimit)
            return ToolExecutionResult(
                output: "Context effort set to **\(summary)** for Local and Lapis API models. Applies on your next message; changing a running local model's context reloads it.",
                event: ToolEvent(toolName: "run_chat_command", summary: "Set \(selected.displayName) context", succeeded: true)
            )
        case "time":
            return await executeToolForSlashCommand(name: "get_current_time", arguments: [:])
        case "clipboard":
            return await executeToolForSlashCommand(name: "get_clipboard", arguments: [:])
        case "screen":
            return await executeToolForSlashCommand(name: "capture_screen", arguments: ["mode": "full"])
        case "search":
            guard !trimmedArgs.isEmpty else { return slashUsageResult(for: command ?? SlashCommands.all[0]) }
            return await executeToolForSlashCommand(name: "web_search", arguments: ["query": trimmedArgs])
        case "fetch":
            guard !trimmedArgs.isEmpty else { return slashUsageResult(for: command ?? SlashCommands.all[0]) }
            var url = trimmedArgs
            if !url.lowercased().hasPrefix("http://") && !url.lowercased().hasPrefix("https://") { url = "https://" + url }
            return await executeToolForSlashCommand(name: "fetch_url", arguments: ["url": url])
        case "calc":
            guard !trimmedArgs.isEmpty else { return slashUsageResult(for: command ?? SlashCommands.all[0]) }
            return await executeToolForSlashCommand(name: "calculate", arguments: ["expression": trimmedArgs])
        case "timer":
            let digits = trimmedArgs.lowercased().replacingOccurrences(of: "minutes", with: "").replacingOccurrences(of: "min", with: "").replacingOccurrences(of: "m", with: "").trimmingCharacters(in: .whitespaces)
            guard let mins = Int(digits), mins > 0, mins <= 600 else { return slashUsageResult(for: command ?? SlashCommands.all[0]) }
            return await executeToolForSlashCommand(name: "run_macos_action", arguments: ["action": "start_timer:\(mins)"])
        case "mute":
            return await executeToolForSlashCommand(name: "run_macos_action", arguments: ["action": "mute"])
        case "unmute":
            return await executeToolForSlashCommand(name: "run_macos_action", arguments: ["action": "unmute"])
        case "brief":
            guard onRunMorningBrief?() == true else {
                return ToolExecutionResult(
                    output: "The Morning Brief isn't set up. Ask me to create one, for example: \"Every weekday at 8:00 send me a morning brief\".",
                    event: ToolEvent(toolName: "run_chat_command", summary: "No Morning Brief", succeeded: false)
                )
            }
            return ToolExecutionResult(
                output: "Your Morning Brief is on its way. It opens as its own conversation in a few seconds.",
                event: ToolEvent(toolName: "run_chat_command", summary: "Started Morning Brief", succeeded: true)
            )
        case "automations":
            return await executeToolForSlashCommand(name: "manage_automations", arguments: ["action": "list"])
        case "meeting":
            return await executeToolForSlashCommand(name: "manage_calendar", arguments: ["action": "list"])
        case "remind":
            guard !trimmedArgs.isEmpty else { return slashUsageResult(for: command ?? SlashCommands.all[0]) }
            return await executeToolForSlashCommand(name: "manage_reminders", arguments: ["action": "create", "title": trimmedArgs])
        case "snap":
            let mode = trimmedArgs.lowercased()
            let action: String
            switch mode {
            case "left", "l": action = "window_left"
            case "right", "r": action = "window_right"
            case "max", "full", "maximize", "m": action = "window_max"
            default: return slashUsageResult(for: command ?? SlashCommands.all[0])
            }
            return await executeToolForSlashCommand(name: "run_macos_action", arguments: ["action": action])
        case "remember":
            guard !trimmedArgs.isEmpty else { return slashUsageResult(for: command ?? SlashCommands.all[0]) }
            return await executeToolForSlashCommand(name: "remember_fact", arguments: ["fact": trimmedArgs])
        case "memory":
            return await executeToolForSlashCommand(name: "list_memories", arguments: [:])
        case "skills":
            return ToolExecutionResult(
                output: BuddySkillLibrary.helpText(),
                event: ToolEvent(toolName: "run_chat_command", summary: "Showed Buddy skills", succeeded: true)
            )
        default:
            return ToolExecutionResult(
                output: "Unknown command `/\(name)`. Type `/help` to see all commands.",
                event: ToolEvent(toolName: "run_chat_command", summary: "Unknown command", succeeded: false)
            )
        }
    }

    private func executeToolForSlashCommand(name: String, arguments: [String: String]) async -> ToolExecutionResult {
        let call = ParsedToolCall(id: "slash_\(UUID().uuidString.prefix(8))", name: name, arguments: arguments)
        let timerCallback = onStartTimerMinutes
        let connectedToolCallback = onConnectedToolCall
        return await AgentTools.execute(
            call,
            persona: .assistant,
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
            onDesignStyle: nil,
            onConnectedTool: { name, args in
                guard let connectedToolCallback else { return nil }
                return await connectedToolCallback(name, args)
            }
        )
    }

    /// Tool handler for `run_chat_command`: lets Buddy run the same slash-command actions directly.
    func runChatCommandTool(_ commandText: String, using prefs: BuddyPreferences, sessionID: UUID, keepPlaceholderID: UUID? = nil) async -> ToolExecutionResult {
        var trimmed = commandText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return ToolExecutionResult(
                output: "Missing command. " + SlashCommands.helpText(),
                event: ToolEvent(toolName: "run_chat_command", summary: "Missing command", succeeded: false)
            )
        }
        if !trimmed.hasPrefix("/") { trimmed = "/" + trimmed }
        guard let parsed = SlashCommands.command(from: trimmed) else {
            return ToolExecutionResult(
                output: "Unknown command `\(trimmed)`. " + SlashCommands.helpText(),
                event: ToolEvent(toolName: "run_chat_command", summary: "Unknown command", succeeded: false)
            )
        }
        switch parsed.command.name {
        case "new":
            let currentPersona = sessions.first(where: { $0.id == sessionID })?.persona ?? persona
            let newID = newChat(persona: currentPersona)
            appendLocalCommandExchange(
                sessionID: newID,
                raw: "/new",
                reply: "Started a new conversation. The previous conversation is saved in your conversation list.",
                event: ToolEvent(toolName: "run_chat_command", summary: "Started a new conversation", succeeded: true)
            )
            return ToolExecutionResult(
                output: "Started a new conversation.",
                event: ToolEvent(toolName: "run_chat_command", summary: "Started a new conversation", succeeded: true)
            )
        case "clear":
            if let idx = sessions.firstIndex(where: { $0.id == sessionID }) {
                let keep = keepPlaceholderID.flatMap { id in sessions[idx].messages.first(where: { $0.id == id }) }
                sessions[idx].messages.removeAll()
                if let keep { sessions[idx].messages.append(keep) }
                sessions[idx].title = ChatSession.defaultTitle
                sessions[idx].updatedAt = Date()
            }
            return ToolExecutionResult(
                output: "Cleared this conversation's messages.",
                event: ToolEvent(toolName: "run_chat_command", summary: "Cleared conversation", succeeded: true)
            )
        default:
            return await executeSlashCommand(name: parsed.command.name, args: parsed.args, prefs: prefs, sessionID: sessionID)
        }
    }

    func attach(_ attachment: ChatAttachment, to explicitSessionID: UUID? = nil) {
        let targetID = explicitSessionID ?? activeSessionID
        guard let idx = sessions.firstIndex(where: { $0.id == targetID }) else { return }
        sessions[idx].pendingAttachment = attachment
        sessions[idx].updatedAt = Date()
    }

    @discardableResult
    func sendVoicePrompt(_ prompt: String, using prefs: BuddyPreferences) -> UUID {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return activeSessionID }
        // Reuse the active session if it's idle, otherwise spin up a fresh voice session
        let targetID: UUID
        if let active = activeSession, !active.isSending {
            targetID = active.id
        } else {
            targetID = newChat()
        }
        send(prompt: trimmed, using: prefs, in: targetID)
        return targetID
    }

    private func showTransientCompletion(label: String, succeeded: Bool) {
        completionClearTask?.cancel()
        recentCompletionLabel = label
        recentCompletionSucceeded = succeeded
        completionClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard let self, !Task.isCancelled else { return }
            self.recentCompletionLabel = nil
        }
    }

    func send(prompt: String, using prefs: BuddyPreferences, in sessionID: UUID) {
        guard let idx = sessions.firstIndex(where: { $0.id == sessionID }) else { return }
        sessions[idx].draft = prompt
        send(using: prefs, in: sessionID)
    }

    func copy(_ message: ChatMessage) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(message.text, forType: .string)
    }

    func attachFromCacheOrClipboard(cache: FileCacheStore, clipboard: ClipboardMonitor) {
        var resolved: ChatAttachment?
        if let firstCache = cache.items.first {
            if let img = NSImage(data: firstCache.data),
               let tiff = img.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                resolved = ChatAttachment(name: firstCache.name, imagePNG: png, textContent: nil)
            } else if let str = String(data: firstCache.data, encoding: .utf8) {
                resolved = ChatAttachment(name: firstCache.name, imagePNG: nil, textContent: String(str.prefix(6000)))
            }
        }
        if resolved == nil, let imgData = clipboard.latestImagePNG {
            resolved = ChatAttachment(name: "Clipboard Image", imagePNG: imgData, textContent: nil)
        } else if resolved == nil, let text = clipboard.latestText {
            resolved = ChatAttachment(name: "Clipboard Text", imagePNG: nil, textContent: String(text.prefix(4000)))
        }
        if let resolved {
            pendingAttachment = resolved
        }
    }

    private func mutateSession(_ id: UUID, _ body: (inout ChatSession) -> Void) {
        guard let idx = sessions.firstIndex(where: { $0.id == id }) else { return }
        body(&sessions[idx])
    }

    private static func makeTitle(from prompt: String, attachmentName: String?) -> String {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return attachmentName ?? ChatSession.defaultTitle
        }
        let singleLine = trimmed.replacingOccurrences(of: "\n", with: " ")
        if singleLine.count <= 30 { return singleLine }
        return String(singleLine.prefix(30)).trimmingCharacters(in: .whitespaces) + "…"
    }

    func send(using prefs: BuddyPreferences, in explicitSessionID: UUID? = nil) {
        let targetSessionID = explicitSessionID ?? activeSessionID
        guard let sessionIdx = sessions.firstIndex(where: { $0.id == targetSessionID }) else { return }

        let prompt = sessions[sessionIdx].draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let attachment = sessions[sessionIdx].pendingAttachment
        guard (!prompt.isEmpty || attachment != nil), !sessions[sessionIdx].isSending else { return }

        declinedShellCommands[targetSessionID] = []
        sessions[sessionIdx].pendingAttachment = nil
        sessions[sessionIdx].draft = ""

        let userDisplay = prompt.isEmpty ? "Analyze attached \(attachment?.name ?? "file")" : prompt
        if sessions[sessionIdx].messages.isEmpty || ChatSession.isDefaultTitle(sessions[sessionIdx].title) {
            sessions[sessionIdx].title = Self.makeTitle(from: userDisplay, attachmentName: attachment?.name)
        }
        sessions[sessionIdx].messages.append(ChatMessage(role: .user, text: userDisplay, attachmentName: attachment?.name, timestamp: Date()))
        sessions[sessionIdx].updatedAt = Date()

        // Browser (No API Key) mode: send directly into signed-in ChatGPT / Claude / Gemini browser session
        if prefs.aiProvider == .webBrowser && !prefs.automaticBuddyRouting {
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
            sessions[sessionIdx].messages.append(ChatMessage(role: .assistant, text: note, attachmentName: nil, timestamp: Date()))
            sessions[sessionIdx].updatedAt = Date()
            return
        }

        let assistantPlaceholder = ChatMessage(role: .assistant, text: "", attachmentName: nil, timestamp: Date())
        sessions[sessionIdx].messages.append(assistantPlaceholder)
        let targetID = assistantPlaceholder.id
        sessions[sessionIdx].isSending = true
        sessions[sessionIdx].isStreamingText = false
        sessions[sessionIdx].activeToolStatus = nil
        sessions[sessionIdx].activeToolKind = nil
        sessions[sessionIdx].updatedAt = Date()

        let history = sessions[sessionIdx].messages.filter { $0.role != .error && $0.id != targetID }
        let currentPersona = sessions[sessionIdx].persona
        let currentEffort = sessions[sessionIdx].effort
        let rawProjectFolder = currentPersona.isCoderFamily
            ? (sessions[sessionIdx].projectFolder?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
            : ""
        var workingDirectory: String? = nil
        if !rawProjectFolder.isEmpty {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: rawProjectFolder, isDirectory: &isDir), isDir.boolValue {
                workingDirectory = URL(fileURLWithPath: rawProjectFolder).standardizedFileURL.path
            }
        }
        let buddyName = prefs.buddyName
        let timerCallback = onStartTimerMinutes
        let styleCallback = onApplyCustomStyle
        let connectedToolCallback = onConnectedToolCall
        let shellConfirmationCallback: @Sendable (ShellSafetyPrompt) async -> Bool = { prompt in
            await self.requestShellConfirmation(prompt, sessionID: targetSessionID)
        }
        let extraSchemas = connectedToolSchemasProvider?() ?? []
        let extraSchemasData = extraSchemas.isEmpty ? nil : (try? JSONSerialization.data(withJSONObject: extraSchemas))
        let systemPromptSuffix = systemPromptSuffixProvider?() ?? ""

        let idleSeconds = prefs.localIdleSeconds
        mutateSession(targetSessionID) { $0.loadingStatus = "Choosing Buddy connection…" }
        tasks[targetSessionID] = Task {
            var managedLocal = false
            var submittedProvider: AIProviderKind?
            defer {
                if managedLocal { LocalModelRuntime.shared.finish(idleSeconds: idleSeconds) }
                self.tasks[targetSessionID] = nil
                self.mutateSession(targetSessionID) { $0.loadingStatus = nil; $0.isSending = false; $0.isStreamingText = false }
            }
            do {
                await self.beforeSend?()
                try Task.checkCancellation()
                let provider = prefs.aiProvider
                let configuredEndpoint = prefs.aiEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
                let model = prefs.aiModel.trimmingCharacters(in: .whitespacesAndNewlines)
                let configuredKey = prefs.aiApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                let useChatGPT = provider == .openAICompatible && OpenAIAccount.isConnected && configuredKey.isEmpty
                let localPath = prefs.localModelPath
                let serverPath = prefs.localServerPath
                let contextModelLimit: Int? = (provider == .local || provider == .lapis)
                    ? AgentContextBudget.modelLimit(provider: provider, localModelPath: localPath, modelName: model)
                    : nil
                let context = AgentContextBudget.tokens(maximum: prefs.localContext, persona: currentPersona, override: currentEffort, modelLimit: contextModelLimit)
                self.mutateSession(targetSessionID) { $0.loadingStatus = provider == .local ? "Preparing local model · \(AgentContextBudget.label(tokens: context)) context…" : "Connecting to \(provider.rawValue)…" }
                submittedProvider = provider
                let apiKey = useChatGPT ? try await OpenAIAccount.accessToken() : configuredKey
                var endpoint = useChatGPT ? AIProviderKind.openAICompatible.defaultEndpoint : configuredEndpoint
                if provider == .local && !localPath.isEmpty {
                    endpoint = try await LocalModelRuntime.shared.prepare(path: localPath, serverPath: serverPath, context: context)
                    managedLocal = true
                }
                self.mutateSession(targetSessionID) { $0.loadingStatus = "Waiting for \(model.isEmpty ? provider.rawValue : model) to respond…" }
                try Task.checkCancellation()
                try await Self.runAgentLoop(
                    provider: provider,
                    endpoint: endpoint,
                    model: model,
                    apiKey: apiKey,
                    persona: currentPersona,
                    buddyName: buddyName,
                    history: history,
                    latestAttachment: attachment,
                    contextTokens: context,
                    systemSuffix: systemPromptSuffix,
                    workingDirectory: workingDirectory,
                    onShellConfirmation: shellConfirmationCallback,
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
                        return "Saved and equipped custom animated style '\(style.name)' (\(style.bodyShape.rawValue), \(style.primaryHex)/\(style.accentHex), pattern=\(style.pattern.rawValue)(\(style.patternHex)), top=\(style.topFeature.rawValue), sides=\(style.sideFeature.rawValue), muzzle=\(style.muzzle.rawValue), eyes=\(style.eyeStyle.rawValue), motion=\(style.motion.rawValue), speed=\(style.animSpeed.rawValue), aura=\(style.aura.rawValue), layers=\(style.customLayers.count), button icon=\(style.iconShape.rawValue)/\(style.iconFeature.rawValue)/\(style.iconPattern.rawValue)/\(style.iconFace.rawValue))."
                    },
                    extraOpenAIToolsData: extraSchemasData,
                    onConnectedTool: { name, args in
                        if name == "run_chat_command" {
                            return await self.runChatCommandTool(
                                args["command"] ?? "",
                                using: prefs,
                                sessionID: targetSessionID,
                                keepPlaceholderID: targetID
                            )
                        }
                        guard let connectedToolCallback else { return nil }
                        return await connectedToolCallback(name, args)
                    },
                    onToolStatus: { status in
                        await MainActor.run {
                            guard let session = self.sessions.first(where: { $0.id == targetSessionID }) else { return }
                            let statusChanged = session.activeToolStatus != status
                            let loadingChanged = status != nil && session.loadingStatus != nil
                            let streamingChanged = status != nil && session.isStreamingText
                            guard statusChanged || loadingChanged || streamingChanged else { return }
                            self.mutateSession(targetSessionID) {
                                $0.activeToolStatus = status
                                if status != nil {
                                    $0.loadingStatus = nil
                                    $0.isStreamingText = false
                                }
                            }
                        }
                    },
                    onToolKind: { kind in
                        await MainActor.run {
                            guard let session = self.sessions.first(where: { $0.id == targetSessionID }),
                                  session.activeToolKind != kind else { return }
                            self.mutateSession(targetSessionID) { $0.activeToolKind = kind }
                        }
                    },
                    onToolEvent: { event in
                        await MainActor.run {
                            self.mutateSession(targetSessionID) { session in
                                if let idx = session.messages.firstIndex(where: { $0.id == targetID }) {
                                    session.messages[idx].toolEvents.append(event)
                                }
                            }
                        }
                    },
                    onResetAnswerText: {
                        await MainActor.run {
                            guard let session = self.sessions.first(where: { $0.id == targetSessionID }),
                                  let message = session.messages.first(where: { $0.id == targetID }),
                                  (!message.text.isEmpty || session.isStreamingText) else { return }
                            self.mutateSession(targetSessionID) { session in
                                if let idx = session.messages.firstIndex(where: { $0.id == targetID }) {
                                    session.messages[idx].text = ""
                                }
                                session.isStreamingText = false
                            }
                        }
                    },
                    onTextUpdate: { fullCleanText in
                        await MainActor.run {
                            guard let session = self.sessions.first(where: { $0.id == targetSessionID }),
                                  let messageIdx = session.messages.firstIndex(where: { $0.id == targetID }) else { return }
                            let textChanged = session.messages[messageIdx].text != fullCleanText
                            let loadingChanged = session.loadingStatus != nil
                            guard textChanged || loadingChanged else { return }
                            self.mutateSession(targetSessionID) { session in
                                if let idx = session.messages.firstIndex(where: { $0.id == targetID }) {
                                    let grew = fullCleanText != session.messages[idx].text && !fullCleanText.isEmpty
                                    session.messages[idx].text = fullCleanText
                                    if grew && session.activeToolStatus == nil {
                                        session.isStreamingText = true
                                    }
                                }
                                session.loadingStatus = nil
                                session.updatedAt = Date()
                            }
                        }
                    }
                )
                await MainActor.run {
                    self.mutateSession(targetSessionID) { session in
                        if let idx = session.messages.firstIndex(where: { $0.id == targetID }),
                           session.messages[idx].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            session.messages[idx].text = "(No response received)"
                        }
                        session.activeToolStatus = nil
                        session.activeToolKind = nil
                        session.isSending = false
                        session.isStreamingText = false
                        session.updatedAt = Date()
                    }
                    self.recentHappyBurst = true
                    self.showTransientCompletion(label: "Done", succeeded: true)
                    let finalText = self.sessions.first(where: { $0.id == targetSessionID })?.messages.first(where: { $0.id == targetID })?.text ?? ""
                    if !finalText.isEmpty { self.onAnswerFinished?(finalText, targetSessionID) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
                        self?.recentHappyBurst = false
                    }
                }
            } catch {
                let cancelled = Task.isCancelled
                if !cancelled, let submittedProvider { self.onProviderFailure?(submittedProvider) }
                if !cancelled { DiagnosticsLog.append("Chat error (\(submittedProvider?.rawValue ?? "unknown")): \(error.localizedDescription)") }
                await MainActor.run {
                    self.mutateSession(targetSessionID) { session in
                        session.messages.removeAll { $0.id == targetID && $0.text.isEmpty }
                        if !cancelled { session.messages.append(ChatMessage(role: .error, text: error.localizedDescription, attachmentName: nil, timestamp: Date())) }
                        session.activeToolStatus = nil
                        session.activeToolKind = nil
                        session.isSending = false
                        session.isStreamingText = false
                        session.updatedAt = Date()
                    }
                    if !cancelled {
                        self.recentHappyBurst = false
                        self.showTransientCompletion(label: "Failed", succeeded: false)
                    }
                }
            }
        }
    }

    // MARK: - Multi-Turn Agentic Loop (Tool Calling + Web Search across ALL API Providers)

    nonisolated static func maxOutputTokens(for persona: AgentPersona, tier: ModelSizeTier) -> Int {
        switch persona {
        case .coder:
            switch tier {
            case .small: return 4096
            case .medium: return 6144
            case .large: return 8192
            }
        case .concise:
            switch tier {
            case .small: return 2048
            case .medium: return 3072
            case .large: return 4096
            }
        case .assistant:
            switch tier {
            case .small: return 1024
            case .medium: return 1536
            case .large: return 2048
            }
        }
    }

    nonisolated static func runAgentLoop(
        provider: AIProviderKind,
        endpoint: String,
        model: String,
        apiKey: String,
        persona: AgentPersona,
        buddyName: String = "Buddy",
        history: [ChatMessage],
        latestAttachment: ChatAttachment?,
        contextTokens: Int? = nil,
        systemSuffix: String = "",
        workingDirectory: String? = nil,
        onShellConfirmation: (@Sendable (ShellSafetyPrompt) async -> Bool)? = nil,
        onMacAction: (@Sendable (String) async -> String)? = nil,
        onDesignStyle: (@Sendable (CustomBuddyStyle) async -> String)? = nil,
        extraOpenAIToolsData: Data? = nil,
        onConnectedTool: (@Sendable (String, [String: String]) async -> ToolExecutionResult?)? = nil,
        onToolStatus: @escaping @Sendable (String?) async -> Void,
        onToolKind: (@Sendable (String?) async -> Void)? = nil,
        onToolEvent: @escaping @Sendable (ToolEvent) async -> Void,
        onResetAnswerText: @escaping @Sendable () async -> Void,
        onTextUpdate: @escaping @Sendable (String) async -> Void
    ) async throws {
        let resolvedModel = model.isEmpty ? provider.defaultModel : model
        let tier = ModelSizeTier.classify(modelName: resolvedModel, provider: provider)
        let df = DateFormatter()
        df.dateFormat = "EEEE, MMM d, yyyy h:mm a zzz"
        let projectDirectoryNote: String = {
            guard let workingDirectory, !workingDirectory.isEmpty else { return "" }
            return "\n\nProject folder for this chat: \(workingDirectory). File tools and shell commands start in this folder. Use relative paths inside it unless the user gives an absolute path."
        }()
        let systemPrompt = PromptBuilder.systemPrompt(
            persona: persona,
            buddyName: buddyName,
            tier: tier,
            isLocalOrCluster: (provider == .local || provider == .lapis),
            currentDateString: df.string(from: Date()),
            useXMLToolFallback: provider == .lapisCrew
        ) + AgentTools.connectedToolsPromptNote(from: extraOpenAIToolsData) + systemSuffix + projectDirectoryNote

        switch provider {
        case .local, .lapis, .lapisCrew, .openAICompatible:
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
                contextTokens: contextTokens,
                systemSuffix: systemSuffix,
                workingDirectory: workingDirectory,
                onShellConfirmation: onShellConfirmation,
                onMacAction: onMacAction,
                onDesignStyle: onDesignStyle,
                extraOpenAIToolsData: extraOpenAIToolsData,
                onConnectedTool: onConnectedTool,
                onToolStatus: onToolStatus,
                onToolKind: onToolKind,
                onToolEvent: onToolEvent,
                onResetAnswerText: onResetAnswerText,
                onTextUpdate: onTextUpdate
            )
        case .anthropic:
            try await runAnthropicAgentLoop(
                endpoint: endpoint,
                model: resolvedModel,
                apiKey: apiKey,
                persona: persona,
                systemPrompt: systemPrompt,
                history: history,
                latestAttachment: latestAttachment,
                workingDirectory: workingDirectory,
                onShellConfirmation: onShellConfirmation,
                onMacAction: onMacAction,
                onDesignStyle: onDesignStyle,
                extraOpenAIToolsData: extraOpenAIToolsData,
                onConnectedTool: onConnectedTool,
                onToolStatus: onToolStatus,
                onToolKind: onToolKind,
                onToolEvent: onToolEvent,
                onResetAnswerText: onResetAnswerText,
                onTextUpdate: onTextUpdate
            )
        case .gemini:
            try await runGeminiAgentLoop(
                endpoint: endpoint,
                model: resolvedModel,
                apiKey: apiKey,
                persona: persona,
                systemPrompt: systemPrompt,
                history: history,
                latestAttachment: latestAttachment,
                workingDirectory: workingDirectory,
                onShellConfirmation: onShellConfirmation,
                onMacAction: onMacAction,
                onDesignStyle: onDesignStyle,
                extraOpenAIToolsData: extraOpenAIToolsData,
                onConnectedTool: onConnectedTool,
                onToolStatus: onToolStatus,
                onToolKind: onToolKind,
                onToolEvent: onToolEvent,
                onResetAnswerText: onResetAnswerText,
                onTextUpdate: onTextUpdate
            )
        case .webBrowser:
            return
        }
    }

    // MARK: - OpenAI / Ollama / Lapis / llama.cpp Agent Loop

    nonisolated static func estimatedTokens(_ text: String) -> Int {
        // Calibrated against llama-server chat-template prompts (~3.5 UTF-8 bytes/token).
        max(1, (text.utf8.count * 10 + 17) / 35)
    }

    nonisolated static func compactToolOutput(_ output: String, limit: Int = 700) -> String {
        let clean = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count > limit else { return clean }
        let headCount = max(1, limit * 2 / 3)
        let tailCount = max(1, limit - headCount - 18)
        let head = String(clean.prefix(headCount))
        var preserved = ""
        if let idLabel = clean.range(of: "id:") {
            let valueStart = clean.index(idLabel.upperBound, offsetBy: 1, limitedBy: clean.endIndex) ?? idLabel.upperBound
            let searchEnd = clean.index(valueStart, offsetBy: 120, limitedBy: clean.endIndex) ?? clean.endIndex
            let segment = clean[valueStart..<searchEnd]
            let stop = segment.firstIndex(where: { $0 == "," || $0 == "\n" || $0 == "·" || $0 == "]" }) ?? segment.endIndex
            let idValue = String(segment[..<stop]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !idValue.isEmpty && !head.contains(idValue) {
                preserved = "\n…[id: \(idValue)]…\n"
            }
        }
        return head + preserved + "…[trimmed]…" + String(clean.suffix(tailCount))
    }

    nonisolated static func toolTraceEvent(_ event: ToolEvent, call: ParsedToolCall, output: String) -> ToolEvent {
        var traced = event
        let rawID = call.id.trimmingCharacters(in: .whitespacesAndNewlines)
        traced.callID = rawID.isEmpty ? "call_\(event.id.uuidString.prefix(8))" : rawID
        let argJSON = (try? JSONSerialization.data(withJSONObject: call.arguments, options: [.sortedKeys]))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        traced.argumentsJSON = argJSON
        traced.output = String(output.prefix(6000))
        return traced
    }

    nonisolated static func openAIHistoryMessages(
        history: [ChatMessage],
        latestAttachment: ChatAttachment?,
        toolsSchema: [[String: Any]],
        systemPrompt: String,
        contextTokens: Int?,
        maxTokens: Int,
        provider: AIProviderKind
    ) -> [[String: Any]] {
        let slice: [ChatMessage]
        let historyBudget: Int?
        if let contextTokens, provider == .local || provider == .lapis {
            slice = Array(history.suffix(40))
            let toolsText = (try? JSONSerialization.data(withJSONObject: toolsSchema)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let base = estimatedTokens(systemPrompt + toolsText) + 128
            let reserve = min(maxTokens, 512)
            historyBudget = max(160, contextTokens - reserve - base)
        } else {
            slice = Array(history.suffix(10))
            historyBudget = nil
        }

        func apiMessages(for msg: ChatMessage, isLast: Bool, toolLimit: Int = 700, textLimit: Int = 4000, maxToolEvents: Int? = nil) -> [[String: Any]] {
            var out: [[String: Any]] = []
            if msg.role == .user {
                if isLast, let att = latestAttachment {
                    let combinedPrompt: String = {
                        if let txt = att.textContent, !txt.isEmpty {
                            return "\(msg.text)\n\n[\(att.name)]:\n\(txt)"
                        }
                        return msg.text
                    }()
                    if let png = att.imagePNG {
                        out.append([
                            "role": "user",
                            "content": [
                                ["type": "text", "text": combinedPrompt],
                                ["type": "image_url", "image_url": ["url": "data:image/png;base64,\(png.base64EncodedString())"]]
                            ]
                        ])
                    } else if let txt = att.textContent {
                        out.append(["role": "user", "content": "\(msg.text)\n\n[\(att.name)]:\n\(txt)"])
                    } else {
                        out.append(["role": "user", "content": msg.text])
                    }
                } else {
                    out.append(["role": "user", "content": msg.text])
                }
                return out
            }
            // Replay real assistant tool calls and their matching tool results.
            let tracedAll = msg.toolEvents.filter { !($0.output ?? "").isEmpty }
            let traced = maxToolEvents.map { Array(tracedAll.suffix($0)) } ?? tracedAll
            if !traced.isEmpty {
                for event in traced {
                    let callID = (event.callID?.isEmpty == false ? event.callID! : "call_\(event.id.uuidString.prefix(8))")
                    let args = (event.argumentsJSON?.isEmpty == false ? event.argumentsJSON! : "{}")
                    out.append([
                        "role": "assistant",
                        "content": NSNull(),
                        "tool_calls": [[
                            "id": callID,
                            "type": "function",
                            "function": ["name": event.toolName, "arguments": args]
                        ]]
                    ])
                    out.append([
                        "role": "tool",
                        "tool_call_id": callID,
                        "name": event.toolName,
                        "content": compactToolOutput(event.output ?? event.summary, limit: toolLimit)
                    ])
                }
            }
            if !msg.text.isEmpty {
                let text = msg.text.count > textLimit ? String(msg.text.prefix(textLimit)) + "…" : msg.text
                out.append(["role": "assistant", "content": text])
            } else if traced.isEmpty {
                out.append(["role": "assistant", "content": ""])
            }
            return out
        }

        let groups = slice.enumerated().map { idx, msg in
            apiMessages(for: msg, isLast: idx == slice.count - 1)
        }
        guard let budget = historyBudget else { return groups.flatMap { $0 } }

        func groupTokens(_ group: [[String: Any]]) -> Int {
            guard let data = try? JSONSerialization.data(withJSONObject: group), let text = String(data: data, encoding: .utf8) else { return 32 }
            return estimatedTokens(text) + 8 * group.count
        }

        var kept: [[[String: Any]]] = []
        var used = 0
        for (offset, group) in groups.reversed().enumerated() {
            var candidate = group
            var cost = groupTokens(candidate)
            if offset != 0 && used + cost > budget {
                // Compress the nearest older turn (especially tool call/result traces) before dropping it.
                let original = slice[slice.count - 1 - offset]
                let compressed = apiMessages(for: original, isLast: false, toolLimit: 320, textLimit: 260)
                let compressedCost = groupTokens(compressed)
                if used + compressedCost <= budget {
                    candidate = compressed
                    cost = compressedCost
                } else {
                    let paired = apiMessages(for: original, isLast: false, toolLimit: 260, textLimit: 200, maxToolEvents: 2)
                    let pairedCost = groupTokens(paired)
                    if used + pairedCost <= budget {
                        candidate = paired
                        cost = pairedCost
                    } else {
                        let ultra = apiMessages(for: original, isLast: false, toolLimit: 190, textLimit: 130, maxToolEvents: 2)
                        let ultraCost = groupTokens(ultra)
                        if used + ultraCost <= budget {
                            candidate = ultra
                            cost = ultraCost
                        } else {
                            break
                        }
                    }
                }
            }
            if offset == 0 || used + cost <= budget {
                kept.append(candidate)
                used += cost
            } else {
                break
            }
        }
        return kept.reversed().flatMap { $0 }
    }

    nonisolated static func trimOpenAIMessagesForContext(
        _ messages: inout [[String: Any]],
        toolsSchema: [[String: Any]],
        contextTokens: Int?,
        maxTokens: Int,
        provider: AIProviderKind
    ) {
        guard let contextTokens, provider == .local || provider == .lapis, messages.count > 1 else { return }
        let toolsText = (try? JSONSerialization.data(withJSONObject: toolsSchema)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        let toolsEstimate = estimatedTokens(toolsText)
        let budget = max(1024, contextTokens - min(maxTokens, 512))
        func estimate() -> Int {
            guard let data = try? JSONSerialization.data(withJSONObject: messages), let text = String(data: data, encoding: .utf8) else { return 64 }
            return estimatedTokens(text) + toolsEstimate + 8 * messages.count
        }
        guard estimate() > budget else { return }

        // Drop older conversation groups before the current user turn first.
        let realUserIdx = messages.indices.last { idx in
            guard (messages[idx]["role"] as? String) == "user", let content = messages[idx]["content"] as? String else { return false }
            return !content.hasPrefix("Tool check:") && !content.hasPrefix("The tool-step budget is exhausted.")
        } ?? (messages.count - 1)
        if realUserIdx > 1 {
            messages.removeSubrange(1..<realUserIdx)
        }

        func compactTools(limit: Int) {
            for idx in messages.indices where (messages[idx]["role"] as? String) == "tool" {
                if let content = messages[idx]["content"] as? String {
                    messages[idx]["content"] = compactToolOutput(content, limit: limit)
                }
            }
        }
        compactTools(limit: 700)
        if estimate() <= budget { return }
        compactTools(limit: 320)
        if estimate() <= budget { return }

        // Keep the latest user turn and the newest tool exchange; drop older exchanges.
        let currentUserIdx = messages.indices.last { ($0 > 0) && (messages[$0]["role"] as? String) == "user" } ?? 1
        while estimate() > budget {
            guard let firstCallIdx = messages.indices.first(where: { idx in
                idx > currentUserIdx && (messages[idx]["role"] as? String) == "assistant" && messages[idx]["tool_calls"] != nil
            }) else { break }
            let hasLaterCall = messages.indices.contains { idx in
                idx > firstCallIdx && (messages[idx]["role"] as? String) == "assistant" && messages[idx]["tool_calls"] != nil
            }
            guard hasLaterCall else { break }
            var end = firstCallIdx + 1
            while end < messages.count && (messages[end]["role"] as? String) == "tool" { end += 1 }
            messages.removeSubrange(firstCallIdx..<end)
        }
    }

    nonisolated static func shouldRetryWithoutToolCall(history: [ChatMessage], persona: AgentPersona, response: String) -> Bool {
        guard let latestUser = history.last(where: { $0.role == .user }) else { return false }
        let latest = latestUser.text.lowercased()
        let recent = history.suffix(5).flatMap { msg -> [String] in
            var parts = [msg.text]
            for event in msg.toolEvents { parts.append("\(event.toolName) \(event.summary)") }
            return parts
        }.joined(separator: " ").lowercased()
        func matches(_ text: String, _ patterns: [String]) -> Bool {
            patterns.contains { text.range(of: $0, options: .regularExpression) != nil }
        }
        let organizerContext = matches(recent, ["\\b(reminder|reminders|calendar|event|events|appointment|appointments|manage_reminders|manage_calendar)\\b"])
        let actionVerbs = ["\\b(add|create|make|set|put|schedule|remind|update|change|rename|move|reschedule|complete|reopen|delete|remove|cancel|clear|list|show|check|mark)\\b"]
        let organizerRequest = organizerContext && matches(latest, actionVerbs)
        let explicitTool = matches(latest, ["\\b(manage_reminders|manage_calendar|run_shell|write_file|edit_file|read_file|list_dir|glob_search|grep_search|web_search|fetch_url|manage_app)\\b"])
        let codingContext = matches(recent, ["\\b(script|file|files|code|function|test|tests|unittest|pytest|bug|error|compile|build|project|repo|directory|folder|shell|terminal|command|hello|python|swift|javascript)\\b|\\.(py|swift|js|ts|sh|json|md)\\b"])
        let codingVerbs = ["\\b(write|create|make|add|fix|run|execute|test|build|debug|implement|refactor|edit|modify|update|delete|remove|check|verify|find|search|inspect|open|read|compile)\\b"]
        let codingRequest = persona.isCoderFamily && codingContext && matches(latest, codingVerbs)
        guard organizerRequest || explicitTool || codingRequest else { return false }
        let trimmed = response.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        let lower = trimmed.lowercased()
        let claims = matches(lower, ["\\b(done|created|added|updated|changed|renamed|deleted|removed|scheduled|saved|completed|moved|fixed|wrote|ran|executed|passed|success|successful|set)\\b"])
        if lower.contains("?") && !claims { return false }
        return true
    }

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
        contextTokens: Int? = nil,
        systemSuffix: String = "",
        workingDirectory: String? = nil,
        onShellConfirmation: (@Sendable (ShellSafetyPrompt) async -> Bool)? = nil,
        onMacAction: (@Sendable (String) async -> String)?,
        onDesignStyle: (@Sendable (CustomBuddyStyle) async -> String)?,
        extraOpenAIToolsData: Data?,
        onConnectedTool: (@Sendable (String, [String: String]) async -> ToolExecutionResult?)?,
        onToolStatus: @escaping @Sendable (String?) async -> Void,
        onToolKind: (@Sendable (String?) async -> Void)? = nil,
        onToolEvent: @escaping @Sendable (ToolEvent) async -> Void,
        onResetAnswerText: @escaping @Sendable () async -> Void,
        onTextUpdate: @escaping @Sendable (String) async -> Void
    ) async throws {
        guard let url = URL(string: endpoint.isEmpty ? provider.defaultEndpoint : endpoint) else {
            throw URLError(.badURL)
        }

        // Coder gets enough observe → act → verify steps for multi-file work. The last
        // step always removes tools and asks for a handoff, matching OpenCode's step cap.
        let maxRounds = persona == .coder ? 40 : (persona == .concise ? 20 : 6)
        var useNativeTools = provider != .lapisCrew
        var allowVisionPayloads = true
        var toolsSchema = AgentTools.openAIToolsSchema(for: persona)
        if let extraOpenAIToolsData,
           let parsed = try? JSONSerialization.jsonObject(with: extraOpenAIToolsData) as? [[String: Any]] {
            toolsSchema.append(contentsOf: parsed)
        }
        let configuredMaxTokens = Self.maxOutputTokens(for: persona, tier: tier)
        let maxTokens = contextTokens.map { min(configuredMaxTokens, max(512, $0 / 2)) } ?? configuredMaxTokens
        var apiMessages: [[String: Any]] = [["role": "system", "content": systemPrompt]]
        apiMessages.append(contentsOf: Self.openAIHistoryMessages(
            history: history,
            latestAttachment: latestAttachment,
            toolsSchema: toolsSchema,
            systemPrompt: systemPrompt,
            contextTokens: contextTokens,
            maxTokens: maxTokens,
            provider: provider
        ))
        var toolCallRetries = 0
        let maxToolCallRetries = 2
        var executedAnyTool = false
        var shellCanceled = false

        for round in 0..<maxRounds {
            let finalStep = round == maxRounds - 1
            if finalStep {
                apiMessages.append(["role": "user", "content": "The tool-step budget is exhausted. Do not call another tool. Give the user a concise handoff now: what you changed or learned, the verification you actually ran, and any remaining blocker."])
            }
            Self.trimOpenAIMessagesForContext(&apiMessages, toolsSchema: toolsSchema, contextTokens: contextTokens, maxTokens: maxTokens, provider: provider)
            let result = try await streamOpenAITurn(
                url: url,
                model: model,
                apiKey: apiKey,
                messages: apiMessages,
                includeTools: useNativeTools && !finalStep && !shellCanceled,
                toolsSchema: toolsSchema,
                temperature: toolCallRetries > 0 ? 0 : (persona.isCoderFamily ? 0.15 : (tier == .small ? 0.2 : 0.5)),
                maxTokens: maxTokens,
                contextTokens: contextTokens,
                applyContextWindow: provider == .local || provider == .lapis,
                onThinking: {
                    await onToolStatus("Thinking…")
                },
                onVisibleText: { visible in
                    await onToolStatus(nil)
                    await onToolKind?(nil)
                    await onTextUpdate(visible)
                }
            )

            // If server rejected multimodal image_url (text-only local model), strip image blocks and retry cleanly with OCR text!
            if result.rejectedToolsSchema && allowVisionPayloads && Self.containsImagePayload(apiMessages) {
                allowVisionPayloads = false
                apiMessages = Self.stripImagePayloads(apiMessages)
                continue
            }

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
                    ) + AgentTools.connectedToolsPromptNote(from: extraOpenAIToolsData) + systemSuffix
                ]
                continue
            }

            // Once the user cancels a destructive command, the one follow-up turn is a tool-free
            // acknowledgement so the model cannot immediately re-open the same confirmation card.
            if shellCanceled {
                let clean = AgentTools.stripToolCallMarkup(from: result.rawContent)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty { await onTextUpdate(clean) }
                return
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

            let missingToolAction = !executedAnyTool && toolCalls.isEmpty && !finalStep && !shellCanceled && Self.shouldRetryWithoutToolCall(history: history, persona: persona, response: result.rawContent)
            if missingToolAction && useNativeTools && toolCallRetries < maxToolCallRetries {
                toolCallRetries += 1
                await onResetAnswerText()
                await onToolStatus("Checking tool call…")
                let previous = result.rawContent.trimmingCharacters(in: .whitespacesAndNewlines)
                apiMessages.append(["role": "assistant", "content": previous.isEmpty ? "(empty reply)" : previous])
                apiMessages.append(["role": "user", "content": "Tool check: that reply did not call a tool, but this request needs real action. Call the required tool now and wait for its result. Do not claim the action is done until the tool succeeds."])
                continue
            }

            if toolCalls.isEmpty || finalStep {
                if missingToolAction && toolCallRetries >= maxToolCallRetries {
                    await onResetAnswerText()
                    await onTextUpdate("I could not complete that action because the model did not call a tool. Please try again.")
                    return
                }
                let finalClean = AgentTools.stripToolCallMarkup(from: result.rawContent)
                await onTextUpdate(finalClean)
                return
            }

            // Execute tool calls and feed observations back
            executedAnyTool = true
            await onResetAnswerText()
            let maxCallsPerRound = persona == .coder ? 6 : (persona == .concise ? 4 : 3)

            if usedTextFallback {
                apiMessages.append(["role": "assistant", "content": result.rawContent])
                var observationBlocks: [String] = []
                var capturedImages: [Data] = []
                for tc in toolCalls.prefix(maxCallsPerRound) {
                    if shellCanceled {
                        observationBlocks.append("Tool `\(tc.name)` skipped: the user canceled the previous destructive command. Do not retry it.")
                        continue
                    }
                    await onToolStatus(statusLabel(for: tc))
                    await onToolKind?(toolKindLabel(for: tc.name))
                    let exec = await AgentTools.execute(tc, persona: persona, onMacAction: { act in
                        if let onMacAction { return await onMacAction(act) }
                        return await AgentTools.defaultMacAction(act)
                    }, onDesignStyle: onDesignStyle, onConnectedTool: onConnectedTool, workingDirectory: workingDirectory, onShellConfirmation: onShellConfirmation)
                    await onToolEvent(Self.toolTraceEvent(exec.event, call: tc, output: exec.output))
                    if tc.name == "run_shell" && exec.output.hasPrefix("Canceled by user:") {
                        shellCanceled = true
                        await onTextUpdate("Canceled. I did not run that command and will not retry it unless you ask again.")
                    }
                    observationBlocks.append("Tool `\(tc.name)` result:\n\(exec.output)")
                    if allowVisionPayloads, let jpeg = exec.attachedImageJPEG { capturedImages.append(jpeg) }
                }
                let reminder = (round == maxRounds - 2)
                    ? "\n\nNow provide your final verified answer concisely without calling more tools."
                    : "\n\nVerify the observation above. If you have enough evidence, write your final concise answer (no <tool_call> tags). Otherwise make your next targeted tool call."
                let obsText = observationBlocks.joined(separator: "\n\n") + reminder
                if let img = capturedImages.last, allowVisionPayloads {
                    apiMessages.append([
                        "role": "user",
                        "content": [
                            ["type": "text", "text": obsText],
                            ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(img.base64EncodedString())"]]
                        ]
                    ])
                } else {
                    apiMessages.append(["role": "user", "content": obsText])
                }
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

                var capturedImages: [Data] = []
                for tc in toolCalls.prefix(maxCallsPerRound) {
                    if shellCanceled {
                        apiMessages.append([
                            "role": "tool",
                            "tool_call_id": tc.id,
                            "name": tc.name,
                            "content": "Skipped: the user canceled the previous destructive command. Do not retry it."
                        ])
                        continue
                    }
                    await onToolStatus(statusLabel(for: tc))
                    await onToolKind?(toolKindLabel(for: tc.name))
                    let exec = await AgentTools.execute(tc, persona: persona, onMacAction: { act in
                        if let onMacAction { return await onMacAction(act) }
                        return await AgentTools.defaultMacAction(act)
                    }, onDesignStyle: onDesignStyle, onConnectedTool: onConnectedTool, workingDirectory: workingDirectory, onShellConfirmation: onShellConfirmation)
                    await onToolEvent(Self.toolTraceEvent(exec.event, call: tc, output: exec.output))
                    if tc.name == "run_shell" && exec.output.hasPrefix("Canceled by user:") {
                        shellCanceled = true
                        await onTextUpdate("Canceled. I did not run that command and will not retry it unless you ask again.")
                    }
                    if allowVisionPayloads, let jpeg = exec.attachedImageJPEG { capturedImages.append(jpeg) }
                    apiMessages.append([
                        "role": "tool",
                        "tool_call_id": tc.id,
                        "name": tc.name,
                        "content": exec.output
                    ])
                }
                if let img = capturedImages.last, allowVisionPayloads {
                    apiMessages.append([
                        "role": "user",
                        "content": [
                            ["type": "text", "text": "Here is the live screenshot captured by `capture_screen`. Inspect it together with the OCR text above to answer the user accurately."],
                            ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(img.base64EncodedString())"]]
                        ]
                    ])
                }
            }
            if shellCanceled {
                apiMessages.append([
                    "role": "user",
                    "content": "The user canceled the destructive shell command. Do not retry it and do not call any tools. Briefly acknowledge the cancellation and ask how the user wants to proceed."
                ])
            }
            await onToolStatus(nil)
            await onToolKind?(nil)
        }
    }

    struct OpenAITurnResult: Sendable {
        let rawContent: String
        let nativeToolCalls: [ParsedToolCall]
        let rejectedToolsSchema: Bool
    }

    nonisolated private static func containsImagePayload(_ messages: [[String: Any]]) -> Bool {
        messages.contains { msg in
            guard let arr = msg["content"] as? [[String: Any]] else { return false }
            return arr.contains { ($0["type"] as? String) == "image_url" }
        }
    }

    nonisolated private static func stripImagePayloads(_ messages: [[String: Any]]) -> [[String: Any]] {
        messages.map { msg in
            guard let arr = msg["content"] as? [[String: Any]] else { return msg }
            let texts = arr.compactMap { $0["text"] as? String }
            var copy = msg
            copy["content"] = texts.joined(separator: "\n")
            return copy
        }
    }

    nonisolated static func streamOpenAITurn(
        url: URL,
        model: String,
        apiKey: String,
        messages: [[String: Any]],
        includeTools: Bool,
        toolsSchema: [[String: Any]]? = nil,
        temperature: Double,
        maxTokens: Int,
        contextTokens: Int? = nil,
        applyContextWindow: Bool = false,
        session: URLSession = .shared,
        journal: CrewRequestJournal = .shared,
        onThinking: @escaping @Sendable () async -> Void,
        onVisibleText: @escaping @Sendable (String) async -> Void
    ) async throws -> OpenAITurnResult {
        let isOllama = url.path.hasSuffix("/api/chat") || ((url.host == "localhost" || url.host == "127.0.0.1") && url.port == 11434)
        var nativeURL = URLComponents(url: url, resolvingAgainstBaseURL: false)
        if isOllama { nativeURL?.path = "/api/chat" }
        var req = URLRequest(url: nativeURL?.url ?? url)
        req.httpMethod = "POST"
        req.timeoutInterval = 600
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("NotchBuddy/1.6.2", forHTTPHeaderField: "User-Agent")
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
        if url.host == "lapis.im", url.path.hasPrefix("/api/crew/") {
            body["profile"] = "interactive"
            body["feature"] = "notchbuddy"
            if model == "auto" || model == "inherit" { body["minimum_tier"] = "junior" }
            // Crew scopes inference credentials by project. The Lapis account key is
            // authorized for the shared lapis-ecosystem project; the old "notchbuddy"
            // value is rejected with HTTP 403 "exceeds credential scope".
            body["project"] = "lapis-ecosystem"
            body["deadline_seconds"] = 120
            req.setValue("nb-" + UUID().uuidString, forHTTPHeaderField: "Idempotency-Key")
        }
        if includeTools {
            body["tools"] = toolsSchema ?? AgentTools.openAIToolsSchema
            body["tool_choice"] = "auto"
        }
        let isLocalHost = url.host == "localhost" || url.host == "127.0.0.1"
        if let contextTokens, !isOllama, applyContextWindow || isLocalHost {
            // Local and Lapis API requests carry the mode/effort context window.
            // Managed llama.cpp also receives the same window at process launch.
            // Cloud OpenAI requests never receive the non-standard num_ctx field.
            body["num_ctx"] = max(AgentContextBudget.minimumTokens, contextTokens)
        }
        if !isOllama, isLocalHost {
            body["chat_template_kwargs"] = ["enable_thinking": false]
        }
        if isOllama {
            body["keep_alive"] = "5m"
            body["think"] = false
            body.removeValue(forKey: "tool_choice")
            body.removeValue(forKey: "max_tokens")
            body["options"] = ["num_ctx": max(AgentContextBudget.minimumTokens, contextTokens ?? 32768), "num_predict": maxTokens, "temperature": temperature]
            body.removeValue(forKey: "temperature")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let crewKey = req.value(forHTTPHeaderField: "Idempotency-Key")
        if let crewKey { try await journal.begin(key: crewKey, model: model) }
        let bytes: URLSession.AsyncBytes
        let resp: URLResponse
        do { (bytes, resp) = try await session.bytes(for: req) }
        catch {
            if let crewKey {
                await journal.mark(key: crewKey, state: "connection_uncertain")
                if Task.isCancelled { throw CancellationError() }
                throw NSError(domain: "NotchBuddyCrew", code: 1, userInfo: [NSLocalizedDescriptionKey: "Crew connection lost. Request reference \(crewKey) is saved; its outcome is unknown. \(error.localizedDescription)"])
            }
            throw error
        }
        let crewRequestID = (resp as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-Crew-Request-ID") ?? ""
        if let crewKey { await journal.mark(key: crewKey, id: crewRequestID, state: "submitted") }
        if let http = resp as? HTTPURLResponse, crewKey != nil, http.statusCode == 202 {
            throw NSError(domain: "NotchBuddyCrew", code: 202, userInfo: [NSLocalizedDescriptionKey: "Crew request \(crewRequestID) is still pending. Its reference is saved; check its receipt before retrying."])
        }
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            if crewKey == nil && (http.statusCode == 400 || http.statusCode == 422) && (includeTools || Self.containsImagePayload(messages)) {
                return OpenAITurnResult(rawContent: "", nativeToolCalls: [], rejectedToolsSchema: true)
            }
            var errorBody = ""
            do {
                for try await line in bytes.lines {
                    errorBody += line
                    if errorBody.count > 8192 { break }
                }
            } catch {
                if let crewKey {
                    await journal.mark(key: crewKey, state: "receipt_required")
                    if Task.isCancelled { throw CancellationError() }
                    throw NSError(domain: "NotchBuddyCrew", code: 1, userInfo: [NSLocalizedDescriptionKey: "Crew reply was lost. Saved request \(crewRequestID.isEmpty ? crewKey : crewRequestID); outcome unknown."])
                }
                throw error
            }
            let json = errorBody.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let rawDetail = (json?["error"] as? [String: Any])?["message"] as? String ?? json?["detail"] as? String ?? "Request failed"
            let detail = Self.friendlyCrewError(rawDetail, status: http.statusCode)
            if let crewKey { await journal.mark(key: crewKey, state: "receipt_required") }
            let reference = crewKey.map { " · Saved request " + (crewRequestID.isEmpty ? $0 : crewRequestID) } ?? ""
            throw NSError(domain: "NotchBuddyAI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "\(detail) (HTTP \(http.statusCode))\(reference)"])
        }

        var rawContent = ""
        var rawFallback = ""
        var receivedSSE = false
        var notifiedThinking = false
        var completedStream = false
        var emittedVisibleText = ""
        var lastVisibleEmitTime: TimeInterval = 0

        // Accumulate streaming tool_calls by index
        struct ToolCallAcc {
            var id: String = ""
            var name: String = ""
            var argumentsJSON: String = ""
        }
        var accMap: [Int: ToolCallAcc] = [:]

        do {
        for try await line in bytes.lines {
            try Task.checkCancellation()
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("data:") {
                receivedSSE = true
                let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if payload == "[DONE]" { break }
                guard let data = payload.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      json["error"] == nil else {
                    if let data = payload.data(using: .utf8), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let err = json["error"] as? [String: Any] {
                        if let crewKey { await journal.mark(key: crewKey, state: "receipt_required") }
                        let rawDetail = err["message"] as? String ?? err["code"] as? String ?? "The model stream was interrupted."
                        let detail = Self.friendlyCrewError(rawDetail)
                        let reference = crewRequestID.isEmpty ? "" : " · Request \(crewRequestID)"
                        throw NSError(domain: "NotchBuddyAI", code: 1, userInfo: [NSLocalizedDescriptionKey: detail + reference])
                    }
                    continue
                }
                if let choices = json["choices"] as? [[String: Any]], let finish = choices.first?["finish_reason"] as? String, !finish.isEmpty { completedStream = true }
                guard let choices = json["choices"] as? [[String: Any]],
                      let delta = choices.first?["delta"] as? [String: Any] else { continue }

                if let rc = delta["reasoning_content"] as? String, !rc.isEmpty, !notifiedThinking {
                    notifiedThinking = true
                    await onThinking()
                }

                if let content = delta["content"] as? String, !content.isEmpty {
                    rawContent += content
                    let now = ProcessInfo.processInfo.systemUptime
                    if lastVisibleEmitTime == 0 || now - lastVisibleEmitTime >= 0.05 {
                        let visible = AgentTools.visibleStreamingText(from: rawContent)
                        if !visible.isEmpty, visible != emittedVisibleText {
                            lastVisibleEmitTime = now
                            emittedVisibleText = visible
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
            } else if isOllama, let data = trimmed.data(using: .utf8), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                receivedSSE = true
                if let error = json["error"] as? String {
                    throw NSError(domain: "NotchBuddyAI", code: 1, userInfo: [NSLocalizedDescriptionKey: error])
                }
                if let message = json["message"] as? [String: Any] {
                    if let thinking = message["thinking"] as? String, !thinking.isEmpty, !notifiedThinking {
                        notifiedThinking = true
                        await onThinking()
                    }
                    if let content = message["content"] as? String, !content.isEmpty {
                        rawContent += content
                        let now = ProcessInfo.processInfo.systemUptime
                        if lastVisibleEmitTime == 0 || now - lastVisibleEmitTime >= 0.05 {
                            let visible = AgentTools.visibleStreamingText(from: rawContent)
                            if !visible.isEmpty, visible != emittedVisibleText {
                                lastVisibleEmitTime = now
                                emittedVisibleText = visible
                                await onVisibleText(visible)
                            }
                        }
                    }
                    if let calls = message["tool_calls"] as? [[String: Any]] {
                        for call in calls {
                            guard let fn = call["function"] as? [String: Any], let name = fn["name"] as? String else { continue }
                            let args = fn["arguments"] as? [String: Any] ?? [:]
                            let encoded = try JSONSerialization.data(withJSONObject: args)
                            accMap[accMap.count] = ToolCallAcc(id: call["id"] as? String ?? "call_" + UUID().uuidString, name: name, argumentsJSON: String(decoding: encoded, as: UTF8.self))
                        }
                    }
                }
                if json["done"] as? Bool == true { break }
            } else if !trimmed.isEmpty {
                rawFallback += trimmed
            }
        }

        } catch {
            if let crewKey {
                await journal.mark(key: crewKey, state: "receipt_required")
                if Task.isCancelled { throw CancellationError() }
                let reference = crewRequestID.isEmpty ? crewKey : crewRequestID
                throw NSError(domain: "NotchBuddyCrew", code: 1, userInfo: [NSLocalizedDescriptionKey: "\(error.localizedDescription) · Saved Crew request \(reference). Partial output is incomplete."])
            }
            throw error
        }

        // Flush any visible text held back by the streaming throttle.
        if receivedSSE {
            let visible = AgentTools.visibleStreamingText(from: rawContent)
            if !visible.isEmpty, visible != emittedVisibleText {
                emittedVisibleText = visible
                await onVisibleText(visible)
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
            completedStream = true
            let visible = AgentTools.visibleStreamingText(from: rawContent)
            if !visible.isEmpty, visible != emittedVisibleText {
                emittedVisibleText = visible
                await onVisibleText(visible)
            }
        }

        if let crewKey {
            guard completedStream else {
                await journal.mark(key: crewKey, state: "interrupted")
                throw NSError(domain: "NotchBuddyCrew", code: 1, userInfo: [NSLocalizedDescriptionKey: "Crew stopped before confirming completion. Request \(crewRequestID.isEmpty ? crewKey : crewRequestID) is saved. Any partial reply is incomplete."])
            }
            await journal.mark(key: crewKey, state: "completed")
        }
        let nativeCalls: [ParsedToolCall] = accMap.keys.sorted().compactMap { idx in
            guard let acc = accMap[idx], !acc.name.isEmpty else { return nil }
            var args: [String: String] = [:]
            if let d = acc.argumentsJSON.data(using: .utf8),
               let dict = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                for (k, v) in dict { args[k] = AgentTools.stringifyArg(v) }
            }
            return ParsedToolCall(
                id: acc.id.isEmpty ? "call_\(idx)" : acc.id,
                name: acc.name,
                arguments: args
            )
        }

        return OpenAITurnResult(rawContent: rawContent, nativeToolCalls: nativeCalls, rejectedToolsSchema: false)
    }

    nonisolated private static func friendlyCrewError(_ raw: String, status: Int = 0) -> String {
        let lower = raw.lowercased()
        if lower.contains("subscription_required") || lower.contains("subscription required") || (status == 403 && lower.contains("crew")) {
            return "Crew API needs a paid Lapis plan (Plus, Pro, or Ultra). Subscribe at lapis.im/subscriptions, then reconnect in Customize → Accounts."
        }
        if status == 401 || lower.contains("account key is invalid") {
            return "Lapis account key was rejected. Reconnect your Lapis account in Customize → Accounts."
        }
        if lower.contains("upstream_http_429") || lower.contains("rate limit") || lower.contains("too many requests") {
            return "This Crew model is rate-limited by its upstream provider right now (429). Pick another Crew model or use Auto."
        }
        if lower.contains("upstream_http_5") || lower.contains("upstream_unavailable") {
            return "This Crew model's upstream provider is temporarily unavailable. Pick another Crew model or use Auto."
        }
        return raw
    }

    // MARK: - Anthropic Claude Agent Loop (Native tool_use / tool_result)

    nonisolated private static func runAnthropicAgentLoop(
        endpoint: String,
        model: String,
        apiKey: String,
        persona: AgentPersona,
        systemPrompt: String,
        history: [ChatMessage],
        latestAttachment: ChatAttachment?,
        workingDirectory: String? = nil,
        onShellConfirmation: (@Sendable (ShellSafetyPrompt) async -> Bool)? = nil,
        onMacAction: (@Sendable (String) async -> String)?,
        onDesignStyle: (@Sendable (CustomBuddyStyle) async -> String)?,
        extraOpenAIToolsData: Data?,
        onConnectedTool: (@Sendable (String, [String: String]) async -> ToolExecutionResult?)?,
        onToolStatus: @escaping @Sendable (String?) async -> Void,
        onToolKind: (@Sendable (String?) async -> Void)? = nil,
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
                let combinedPrompt: String = {
                    if let txt = att.textContent, !txt.isEmpty {
                        return "\(msg.text)\n\n[\(att.name)]:\n\(txt)"
                    }
                    return msg.text
                }()
                if let png = att.imagePNG {
                    return [
                        "role": role,
                        "content": [
                            ["type": "image", "source": ["type": "base64", "media_type": "image/png", "data": png.base64EncodedString()]],
                            ["type": "text", "text": combinedPrompt]
                        ]
                    ]
                } else if let txt = att.textContent {
                    return ["role": role, "content": "\(msg.text)\n\n[\(att.name)]:\n\(txt)"]
                }
            }
            return ["role": role, "content": msg.text]
        }

        let maxRounds = persona.isCoderFamily ? 12 : 5
        let maxTokens = Self.maxOutputTokens(for: persona, tier: ModelSizeTier.classify(modelName: model, provider: .anthropic))
        var shellCanceled = false
        for _ in 0..<maxRounds {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 90
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

            var anthropicTools = AgentTools.anthropicToolsSchema(for: persona)
            if let extraOpenAIToolsData,
               let parsed = try? JSONSerialization.jsonObject(with: extraOpenAIToolsData) as? [[String: Any]] {
                for item in parsed {
                    if let fn = item["function"] as? [String: Any],
                       let name = fn["name"] as? String {
                        anthropicTools.append([
                            "name": name,
                            "description": (fn["description"] as? String) ?? "",
                            "input_schema": (fn["parameters"] as? [String: Any]) ?? ["type": "object", "properties": [:]]
                        ])
                    }
                }
            }

            let body: [String: Any] = [
                "model": model,
                "max_tokens": maxTokens,
                "system": systemPrompt,
                "tools": anthropicTools,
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
                        for (k, v) in input { args[k] = AgentTools.stringifyArg(v) }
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
            for tc in toolCalls.prefix(persona.isCoderFamily ? 4 : 3) {
                if shellCanceled {
                    toolResults.append([
                        "type": "tool_result",
                        "tool_use_id": tc.id,
                        "content": "Skipped: the user canceled the previous destructive command. Do not retry it."
                    ])
                    continue
                }
                await onToolStatus(statusLabel(for: tc))
                    await onToolKind?(toolKindLabel(for: tc.name))
                let exec = await AgentTools.execute(tc, persona: persona, onMacAction: { act in
                    if let onMacAction { return await onMacAction(act) }
                    return await AgentTools.defaultMacAction(act)
                }, onDesignStyle: onDesignStyle, onConnectedTool: onConnectedTool, workingDirectory: workingDirectory, onShellConfirmation: onShellConfirmation)
                await onToolEvent(Self.toolTraceEvent(exec.event, call: tc, output: exec.output))
                if tc.name == "run_shell" && exec.output.hasPrefix("Canceled by user:") {
                    shellCanceled = true
                    await onTextUpdate("Canceled. I did not run that command and will not retry it unless you ask again.")
                }
                if let img = exec.attachedImageJPEG {
                    toolResults.append([
                        "type": "tool_result",
                        "tool_use_id": tc.id,
                        "content": [
                            ["type": "text", "text": exec.output],
                            ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": img.base64EncodedString()]]
                        ]
                    ])
                } else {
                    toolResults.append([
                        "type": "tool_result",
                        "tool_use_id": tc.id,
                        "content": exec.output
                    ])
                }
            }
            apiMessages.append(["role": "user", "content": toolResults])
            if shellCanceled { return }
            await onToolStatus(nil)
            await onToolKind?(nil)
        }
    }

    // MARK: - Google Gemini Agent Loop (Native functionCall / functionResponse)

    nonisolated private static func runGeminiAgentLoop(
        endpoint: String,
        model: String,
        apiKey: String,
        persona: AgentPersona,
        systemPrompt: String,
        history: [ChatMessage],
        latestAttachment: ChatAttachment?,
        workingDirectory: String? = nil,
        onShellConfirmation: (@Sendable (ShellSafetyPrompt) async -> Bool)? = nil,
        onMacAction: (@Sendable (String) async -> String)?,
        onDesignStyle: (@Sendable (CustomBuddyStyle) async -> String)?,
        extraOpenAIToolsData: Data?,
        onConnectedTool: (@Sendable (String, [String: String]) async -> ToolExecutionResult?)?,
        onToolStatus: @escaping @Sendable (String?) async -> Void,
        onToolKind: (@Sendable (String?) async -> Void)? = nil,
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
                let combinedPrompt: String = {
                    if let txt = att.textContent, !txt.isEmpty {
                        return "\(msg.text)\n\n[\(att.name)]:\n\(txt)"
                    }
                    return msg.text
                }()
                if let png = att.imagePNG {
                    parts = [
                        ["text": combinedPrompt],
                        ["inlineData": ["mimeType": "image/png", "data": png.base64EncodedString()]]
                    ]
                } else if let txt = att.textContent {
                    parts = [["text": "\(msg.text)\n\n[\(att.name)]:\n\(txt)"]]
                }
            }
            return ["role": msg.role == .user ? "user" : "model", "parts": parts]
        }

        let maxRounds = persona.isCoderFamily ? 12 : 5
        var shellCanceled = false
        for _ in 0..<maxRounds {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 90
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")

            var geminiTools = AgentTools.geminiToolsSchema(for: persona)
            if let extraOpenAIToolsData,
               let parsed = try? JSONSerialization.jsonObject(with: extraOpenAIToolsData) as? [[String: Any]],
               var firstGroup = geminiTools.first,
               var decls = firstGroup["functionDeclarations"] as? [[String: Any]] {
                for item in parsed {
                    if let fn = item["function"] as? [String: Any],
                       let name = fn["name"] as? String {
                        decls.append([
                            "name": name,
                            "description": (fn["description"] as? String) ?? "",
                            "parameters": (fn["parameters"] as? [String: Any]) ?? ["type": "object", "properties": [:]]
                        ])
                    }
                }
                firstGroup["functionDeclarations"] = decls
                geminiTools[0] = firstGroup
            }

            let body: [String: Any] = [
                "systemInstruction": ["parts": [["text": systemPrompt]]],
                "tools": geminiTools,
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
                        for (k, v) in rawArgs { args[k] = AgentTools.stringifyArg(v) }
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
            for tc in toolCalls.prefix(persona.isCoderFamily ? 4 : 3) {
                if shellCanceled {
                    responseParts.append([
                        "functionResponse": [
                            "name": tc.name,
                            "response": ["result": "Skipped: the user canceled the previous destructive command. Do not retry it."]
                        ]
                    ])
                    continue
                }
                await onToolStatus(statusLabel(for: tc))
                await onToolKind?(toolKindLabel(for: tc.name))
                let exec = await AgentTools.execute(tc, persona: persona, onMacAction: { act in
                    if let onMacAction { return await onMacAction(act) }
                    return await AgentTools.defaultMacAction(act)
                }, onDesignStyle: onDesignStyle, onConnectedTool: onConnectedTool, workingDirectory: workingDirectory, onShellConfirmation: onShellConfirmation)
                await onToolEvent(Self.toolTraceEvent(exec.event, call: tc, output: exec.output))
                if tc.name == "run_shell" && exec.output.hasPrefix("Canceled by user:") {
                    shellCanceled = true
                    await onTextUpdate("Canceled. I did not run that command and will not retry it unless you ask again.")
                }
                responseParts.append([
                    "functionResponse": [
                        "name": tc.name,
                        "response": ["result": exec.output]
                    ]
                ])
                if let img = exec.attachedImageJPEG {
                    responseParts.append([
                        "inlineData": ["mimeType": "image/jpeg", "data": img.base64EncodedString()]
                    ])
                }
            }
            contents.append(["role": "user", "parts": responseParts])
            if shellCanceled { return }
            await onToolStatus(nil)
            await onToolKind?(nil)
        }
    }

    nonisolated private static func statusLabel(for call: ParsedToolCall) -> String {
        switch call.name {
        case "web_search": return "Searching: \(call.arguments["query"] ?? "web")…"
        case "fetch_url": return "Reading webpage…"
        case "capture_screen": return "Viewing screen…"
        case "list_dir": return "Listing \(call.arguments["path"] ?? "files")…"
        case "grep_search": return "Searching code: \(call.arguments["pattern"] ?? "")…"
        case "read_file": return "Reading \(URL(fileURLWithPath: call.arguments["path"] ?? "").lastPathComponent)…"
        case "edit_file": return "Editing \(URL(fileURLWithPath: call.arguments["path"] ?? "").lastPathComponent)…"
        case "write_file": return "Writing \(URL(fileURLWithPath: call.arguments["path"] ?? "").lastPathComponent)…"
        case "run_shell": return "Running command…"
        case "calculate": return "Calculating \(call.arguments["expression"] ?? "")…"
        case "get_current_time": return "Checking time…"
        case "get_clipboard": return "Reading clipboard…"
        case "run_macos_action": return "Running \(call.arguments["action"] ?? "action")…"
        case "design_buddy_style": return "Designing \(call.arguments["name"] ?? "new look")…"
        case "manage_automations":
            let action = call.arguments["action"] ?? "update"
            if action == "list" { return "Listing automations…" }
            let title = call.arguments["new_title"] ?? call.arguments["title"] ?? call.arguments["match"] ?? call.arguments["id"] ?? ""
            return title.isEmpty ? "\(action.capitalized) automation…" : "\(action.capitalized) automation \"\(title)\"…"
        case "run_chat_command":
            let command = call.arguments["command"] ?? "command"
            return "Running \(command.hasPrefix("/") ? command : "/" + command)…"
        case "manage_reminders":
            let action = (call.arguments["action"] ?? "list").lowercased()
            if action == "list" { return "Checking reminders…" }
            let title = call.arguments["new_title"] ?? call.arguments["title"] ?? call.arguments["match"] ?? call.arguments["query"] ?? ""
            return title.isEmpty ? "\(action.capitalized) reminder…" : "\(action.capitalized) reminder \"\(title)\"…"
        case "manage_calendar":
            let action = (call.arguments["action"] ?? "list").lowercased()
            if action == "list" { return "Checking calendar…" }
            let title = call.arguments["new_title"] ?? call.arguments["title"] ?? call.arguments["match"] ?? call.arguments["query"] ?? ""
            return title.isEmpty ? "\(action.capitalized) event…" : "\(action.capitalized) event \"\(title)\"…"
        case "manage_app":
            let action = (call.arguments["action"] ?? "list").lowercased()
            let app = call.arguments["app"] ?? call.arguments["name"] ?? call.arguments["bundle_id"] ?? ""
            if action == "list" { return "Listing running apps…" }
            return app.isEmpty ? "\(action.capitalized) app…" : "\(action.capitalized) app \(app)…"
        case "get_calendar_events", "calendar_today": return "Checking Calendar…"
        case "list_reminders", "reminders_list": return "Checking Reminders…"
        case "add_reminder", "reminders_add": return "Adding reminder…"
        case "remember_fact": return "Saving memory…"
        case "list_memories": return "Reading memory…"
        case "forget_fact": return "Forgetting memory…"
        case "check_gmail", "gmail_unread": return "Checking Gmail…"
        case "save_gmail_draft": return "Saving Gmail draft…"
        case "check_github", "github_status": return "Checking GitHub…"
        default:
            if call.name.hasPrefix("mcp_") {
                let short = String(call.name.dropFirst(4))
                return "Running MCP tool \(short)…"
            }
            return "Running \(call.name)…"
        }
    }

    /// Human-readable kind label shown in chat while a skill, MCP tool, or built-in tool runs.
    nonisolated static func toolKindLabel(for name: String) -> String {
        if name.hasPrefix("mcp_") { return "MCP · \(String(name.dropFirst(4)))" }
        if name == "manage_automations" { return "Skill · manage_automations" }
        if name == "manage_reminders" { return "Skill · manage_reminders" }
        if name == "manage_calendar" { return "Skill · manage_calendar" }
        if name == "manage_app" { return "Skill · manage_app" }
        if name == "run_chat_command" { return "Skill · run_chat_command" }
        if name == "design_buddy_style" { return "Skill · design_buddy_style" }
        if name == "remember_fact" || name == "list_memories" || name == "forget_fact" { return "Skill · memory" }
        return "Tool · \(name)"
    }
}
