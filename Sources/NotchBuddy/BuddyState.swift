import AppKit
import Foundation
import IOKit
import Observation
import ServiceManagement
import SwiftUI

@MainActor
@Observable
final class BuddyState {
    var isExpanded: Bool = false
    var isPinned: Bool = false
    var isDragTargeted: Bool = false
    var isTypingFieldActive: Bool = false
    var selectedTab: BuddyTab = .home
    var showMirror: Bool = false
    var launchAtLogin: Bool = false
    var isCaffeineActive: Bool = false
    var isDesktopHidden: Bool = false
    var isHiddenForFullscreen: Bool = false

    var batteryPercent: Int = 100
    var isPluggedIn: Bool = false
    var clockText: String = ""

    let prefs = BuddyPreferences()
    let audio = AudioController()
    let clipboard = ClipboardMonitor()
    let fileCache = FileCacheStore()
    let dropFolders = DropFoldersStore()
    let aiChat = AIChatController()
    let voice = BuddyVoiceController()
    let pills = NotchPillController()
    let selectionActions = SelectionActionController()
    let calendar = CalendarMeetingController()
    let reminders = RemindersController()
    let connections = ExternalConnectionsController()
    let agentMonitor = CodingAgentMonitor()
    let automations = BuddyAutomationController()
    let timer = TimerController()
    let updater = UpdateManager()
    let hud = SystemHUDMonitor()
    let telemetry = SystemTelemetryMonitor()
    let modelScanner = LocalModelScanner()
    let accounts = AccountController()
    let buddyRouter = AutomaticBuddyRouter()
    let openAIAccount = OpenAIAccount()
    var settingsSection: SettingsSection = .accounts
    var isCommandPaletteOpen: Bool = false
    var chatFocusRequest: Int = 0
    var chatFocusResetRequest: Int = 0
    let memory = BuddyMemoryStore()
    let proactive = ProactiveHelperController()
    var onOpenBuddyWindow: (() -> Void)?
    /// Automation chats whose finished reply should be spoken (Morning Brief "Read aloud").
    @ObservationIgnored var spokenAutomationSessions: Set<UUID> = []
    func openBuddyWindow() { onOpenBuddyWindow?() }
    func scanModels() {
        modelScanner.scan(customEndpoint: prefs.aiEndpoint, provider: prefs.aiProvider, apiKey: prefs.aiApiKey, folders: prefs.modelSearchFolders)
    }

    func configureLocalDefaults() {
        if prefs.localServerPath.isEmpty {
            prefs.localServerPath = modelScanner.serverBinaries.first(where: { $0.hasPrefix("/opt/homebrew") || $0.contains("/Library/Application Support/") }) ?? modelScanner.serverBinaries.first ?? ""
        }
        if prefs.aiProvider == .local, prefs.localModelPath.isEmpty,
           prefs.aiModel.isEmpty || prefs.aiModel == AIProviderKind.recommendedModelName,
           let model = modelScanner.discoveredModels.first(where: { $0.source == "GGUF" && $0.name.lowercased().contains("ornith") }) {
            prefs.selectDiscoveredModel(model)
        }
    }

    func refreshProviderModels() {
        let provider = prefs.aiProvider, endpoint = prefs.aiEndpoint, configuredKey = prefs.aiApiKey
        if provider == .local { scanModels(); return }
        if provider == .lapis || provider == .lapisCrew {
            Task {
                await accounts.refreshLapis(prefs: prefs, scanner: modelScanner)
                if modelScanner.discoveredModels.contains(where: { $0.source == AIProviderKind.lapisCrew.rawValue }) {
                    buddyRouter.noteCrewCatalogReachable(state: self)
                }
            }
            return
        }
        Task {
            do {
                let key = provider == .openAICompatible && configuredKey.isEmpty && OpenAIAccount.isConnected
                    ? try await OpenAIAccount.accessToken() : configuredKey
                let models = try await LocalModelScanner.probe(endpoint: endpoint, source: provider.rawValue, apiKey: key)
                modelScanner.discoveredModels.removeAll { $0.source == provider.rawValue }
                modelScanner.discoveredModels += models
            } catch {
                modelScanner.scanMessage = "Could not refresh \(provider.rawValue): \(error.localizedDescription)"
            }
        }
    }

    private var caffeineProcess: Process?

    var hasInteractiveDropDown: Bool {
        selectionActions.isPresented
            || calendar.showPreflightPill
            || (pills.activePill?.isInteractive == true)
    }

    var currentExpandedHeight: CGFloat {
        // Buddy uses the same height as the other pages: its sidebar is sized to fit.
        if prefs.widthPreset == .standard { return 234 }
        if selectedTab == .home && !showMirror {
            switch prefs.widthPreset {
            case .compact: return 224
            case .standard: return 234
            case .wide: return 244
            }
        }
        return prefs.widthPreset.height
    }

    var onLayoutChange: (() -> Void)?
    var onRequestKeyFocus: (() -> Void)?

    private var clockTimer: Timer?
    private var collapseWork: DispatchWorkItem?
    private var lastCollapsedAt: Date?
    let resumeTabWindow: TimeInterval = 30.0

    /// True when reopening within the idle window should resume the last tab
    /// instead of returning to Home. The default window is 30 seconds.
    static func canResumeTab(lastCollapsedAt: Date?, now: Date = Date(), window: TimeInterval = 30.0) -> Bool {
        guard let lastCollapsedAt else { return false }
        return now.timeIntervalSince(lastCollapsedAt) <= window
    }
    private let formatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "h:mm a"
        return df
    }()

    init() {
        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)
        self.selectedTab = prefs.visibleMainTabs.contains(.home) ? .home : (prefs.visibleMainTabs.first ?? .home)
        self.hud.enabled = prefs.enableHUDs
        self.hud.onVolumeChanged = { [weak self] in
            self?.audio.refreshSystemAudio()
        }
        self.hud.onAccessibilityRechecked = { [weak self] in
            self?.voice.recheckAccessibilityAndPermissions()
        }
        self.voice.enabled = prefs.micKeyPushToTalk
        self.voice.onTranscriptReady = { [weak self] transcript in
            guard let self else { return }
            self.aiChat.sendVoicePrompt(transcript, using: self.prefs)
        }
        self.pills.enableHardwarePills = prefs.enableHardwarePills
        self.pills.enableDownloadsPill = prefs.enableDownloadsPill
        self.pills.onPillVisibilityChanged = { [weak self] in
            self?.onLayoutChange?()
        }
        self.selectionActions.onPresentationChanged = { [weak self] in
            self?.onLayoutChange?()
        }
        self.calendar.onPreflightChanged = { [weak self] in
            self?.onLayoutChange?()
        }
        self.agentMonitor.onAgentEventPill = { [weak self] title, sub, icon, tint, url in
            self?.pills.showCustomNotification(title: title, subtitle: sub, icon: icon, tint: tint, duration: 6.5, actionURL: url)
        }
        self.automations.onTriggerRun = { [weak self] automation in
            guard let self else { return }
            self.executeAutomation(automation)
        }
        self.aiChat.onRunMorningBrief = { [weak self] in
            self?.runMorningBriefNow() ?? false
        }
        self.aiChat.onConnectedToolCall = { [weak self] name, args in
            guard let self else { return nil }
            return await self.executeConnectedTool(name: name, arguments: args)
        }
        self.aiChat.systemPromptSuffixProvider = { [weak self] in self?.memory.promptSection ?? "" }
        self.aiChat.onAnswerFinished = { [weak self] text, sessionID in
            guard let self else { return }
            let isSpokenBrief = self.spokenAutomationSessions.remove(sessionID) != nil
            guard self.prefs.speakReplies || isSpokenBrief else { return }
            self.voice.speak(text)
        }
        self.proactive.onNotice = { [weak self] notice in
            self?.pills.showCustomNotification(
                title: notice.title,
                subtitle: notice.subtitle,
                icon: notice.icon,
                tint: notice.tint,
                duration: 6.0,
                actionURL: notice.actionURL
            )
        }
        self.aiChat.connectedToolSchemasProvider = { [weak self] in
            guard let self else { return [] }
            return self.buildConnectedOpenAIToolSchemas()
        }
        self.aiChat.onStartTimerMinutes = { [weak self] mins in
            self?.timer.setPreset(minutes: mins)
            self?.timer.start()
        }
        self.aiChat.onApplyCustomStyle = { [weak self] style in
            guard let self else { return }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                self.prefs.saveAndEquipCustomStyle(style)
            }
            self.aiChat.recentHappyBurst = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
                self?.aiChat.recentHappyBurst = false
            }
        }
        updateSystemPill()
        modelScanner.onDiscovery = { [weak self] in self?.configureLocalDefaults() }
        configureLocalDefaults()
        if ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" {
            scanModels()
            buddyRouter.start(state: self)
            aiChat.onProviderFailure = { [weak self] provider in
                if provider == .lapisCrew, self?.prefs.automaticBuddyRouting == true { self?.buddyRouter.noteCrewFailure() }
            }
            aiChat.beforeSend = { [weak self] in
                guard let self else { return }
                await self.buddyRouter.prepare(state: self)
            }
            Task {
                await accounts.refreshLapis(prefs: prefs, scanner: modelScanner)
                if modelScanner.discoveredModels.contains(where: { $0.source == AIProviderKind.lapisCrew.rawValue }) {
                    buddyRouter.noteCrewCatalogReachable(state: self)
                }
            }
            proactive.start { [weak self] in self?.checkProactiveHelpers() }
        }

        clockTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateSystemPill() }
        }
        if let clockTimer { RunLoop.main.add(clockTimer, forMode: .common) }
    }

    func stop() {
        clockTimer?.invalidate()
        clockTimer = nil
        buddyRouter.stop()
        aiChat.stop()
        voice.stop()
        proactive.stop()
        pills.stop()
        calendar.stop()
        reminders.stop()
        connections.stop()
        agentMonitor.stop()
        automations.stop()
        LocalModelRuntime.shared.shutdown()
        accounts.cancelConnection()
        audio.stop()
        clipboard.stop()
        timer.pause()
        updater.stop()
        hud.stop()
        telemetry.stop()
        stopCaffeine()
        fileCache.clear()
    }

    func pinHomeWidget(_ kind: HomeActionKind) {
        guard !prefs.homeActions.contains(kind) else { return }
        // Place in slot 3 (bottom-right) or slot 2 if slot 3 is already another live widget
        if prefs.homeActions.count >= 4 {
            if !prefs.homeActions[3].isLiveWidget {
                prefs.setHomeAction(kind, at: 3)
            } else if !prefs.homeActions[2].isLiveWidget {
                prefs.setHomeAction(kind, at: 2)
            } else {
                prefs.setHomeAction(kind, at: 3)
            }
        }
    }

    /// "Buddy, draft a reply": reads the email (without marking it read), opens a new Buddy chat with
    /// it attached, and asks for a draft. Saving to Gmail Drafts happens only when the user asks.
    func draftGmailReply(to message: GmailMessageSummary) {
        Task { @MainActor [weak self] in
            guard let self, message.canTriage else { return }
            self.connections.gmailBusyMessageIDs.insert(message.id)
            let text: String
            do {
                text = try await self.connections.gmailMessageText(message)
            } catch {
                self.connections.gmailBusyMessageIDs.remove(message.id)
                self.connections.gmailActionNote = "Couldn't open that email: \(error.localizedDescription)"
                return
            }
            self.connections.gmailBusyMessageIDs.remove(message.id)
            self.connections.rememberDraftTarget(message)
            let sessionID = self.aiChat.newChat(persona: .assistant)
            if let idx = self.aiChat.sessions.firstIndex(where: { $0.id == sessionID }) {
                self.aiChat.sessions[idx].title = "✉️ Re: \(message.subject)"
            }
            self.aiChat.attach(ChatAttachment(name: "Email: \(message.subject)", imagePNG: nil, textContent: Self.gmailDraftAttachment(message, text: text)), to: sessionID)
            self.aiChat.send(prompt: Self.gmailDraftPrompt(message), using: self.prefs, in: sessionID)
            self.expand(tab: .buddy)
            self.onRequestKeyFocus?()
        }
    }

    nonisolated static func gmailDraftAttachment(_ message: GmailMessageSummary, text: String) -> String {
        let sender = message.fromAddress.isEmpty ? message.from : "\(message.from) <\(message.fromAddress)>"
        let body = text.isEmpty ? "(The email has no readable text.)" : String(text.prefix(6000))
        return "From: \(sender)\nTo: \(message.accountEmail)\nSubject: \(message.subject)\nDate: \(message.dateText)\n\n\(body)"
    }

    nonisolated static func gmailDraftPrompt(_ message: GmailMessageSummary) -> String {
        """
        Draft a reply to the attached email from \(message.from) about "\(message.subject)". \
        Write only the reply body, in my voice, short and friendly, and sign off without a name placeholder. \
        Don't save or send anything yet: I'll tell you if I want changes. When I say to save it, call \
        save_gmail_draft with message_ref "\(message.id)" and the final body.
        """
    }

    func executeAutomation(_ automation: BuddyAutomation) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            // Refresh connected data before generating the brief
            if automation.includeLiveContext {
                self.calendar.refresh()
                self.reminders.refresh()
                if !self.connections.gmailAccounts.isEmpty {
                    await self.connections.refreshAllGmail()
                }
                if self.connections.githubConnected {
                    await self.connections.refreshGitHub()
                }
            }

            let sessionID = self.aiChat.newChat(persona: .assistant)
            let df = DateFormatter()
            df.dateFormat = "MMM d"
            let chatTitle = automation.isBuiltInMorningBrief ? "☀️ \(automation.title) · \(df.string(from: Date()))" : "⏱ \(automation.title)"
            if let idx = self.aiChat.sessions.firstIndex(where: { $0.id == sessionID }) {
                self.aiChat.sessions[idx].title = chatTitle
            }

            var fullPrompt = automation.prompt
            if automation.includeLiveContext {
                let weather = automation.isBuiltInMorningBrief ? await self.morningBriefWeatherLine() : nil
                let ctx = BuddyAutomationController.buildLiveContextSnapshot(state: self, weather: weather)
                fullPrompt += "\n\n\(ctx)"
            }
            if automation.speaksResult {
                self.spokenAutomationSessions.insert(sessionID)
                fullPrompt += "\n\nThis will also be read aloud, so keep it under about 150 words and write times and numbers the way you'd say them."
            }

            self.automations.markRan(id: automation.id, sessionID: sessionID)
            self.aiChat.send(prompt: fullPrompt, using: self.prefs, in: sessionID)

            let openURL = URL(string: "notchbuddy://open-chat?id=\(sessionID.uuidString)")
            self.pills.showCustomNotification(
                title: automation.title,
                subtitle: "Generating in Buddy · click Open to view",
                icon: automation.isBuiltInMorningBrief ? "sun.horizon.fill" : "clock.badge.checkmark.fill",
                tint: automation.isBuiltInMorningBrief ? "amber" : "purple",
                duration: 6.5,
                actionURL: openURL
            )
        }
    }

    /// Runs the built-in Morning Brief now. Returns false when it has been deleted.
    @discardableResult
    func runMorningBriefNow() -> Bool {
        guard let brief = automations.morningBrief else { return false }
        automations.runNow(brief)
        return true
    }

    /// The weather line for the Morning Brief, or a hint when no city is set or the fetch fails.
    func morningBriefWeatherLine() async -> String {
        let city = prefs.briefWeatherCity.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !city.isEmpty else {
            return "Weather: no city set. Mention once, briefly, that a city can be added in Customize → Automations."
        }
        do {
            return try await WeatherService.fetchToday(city: city).briefLine
        } catch {
            DiagnosticsLog.append("Morning Brief weather failed: \(error.localizedDescription)")
            return "Weather: unavailable right now (\(error.localizedDescription)). Leave weather out."
        }
    }

    func buildConnectedOpenAIToolSchemas() -> [[String: Any]] {
        var schemas: [[String: Any]] = []
        // Calendar and reminders are always available through manage_calendar and
        // manage_reminders (Apple apps when connected, built-in storage otherwise).
        if !connections.gmailAccounts.filter(\.enabled).isEmpty {
            schemas.append([
                "type": "function",
                "function": [
                    "name": "check_gmail",
                    "description": "Check unread count and recent unread email headers across all connected Gmail accounts.",
                    "parameters": ["type": "object", "properties": [:], "required": []]
                ]
            ])
            schemas.append([
                "type": "function",
                "function": [
                    "name": "save_gmail_draft",
                    "description": "Save a reply to Gmail Drafts, threaded under the email the user asked you to reply to. Never sends anything. Only call it after the user says to save the draft. message_ref is the ref given with that email.",
                    "parameters": [
                        "type": "object",
                        "properties": [
                            "message_ref": ["type": "string", "description": "The email's ref, exactly as given in the draft request"],
                            "body": ["type": "string", "description": "The full reply body, plain text, without a subject line or quoted original"]
                        ],
                        "required": ["message_ref", "body"]
                    ]
                ]
            ])
        }
        if connections.githubConnected {
            schemas.append([
                "type": "function",
                "function": [
                    "name": "check_github",
                    "description": "Check unread GitHub notifications and open Pull Requests for the connected GitHub account.",
                    "parameters": ["type": "object", "properties": [:], "required": []]
                ]
            ])
        }
        for tool in connections.allEnabledMCPTools.prefix(16) {
            let paramsObj = (try? JSONSerialization.jsonObject(with: Data(tool.parametersJSON.utf8)) as? [String: Any]) ?? ["type": "object", "properties": [:]]
            schemas.append([
                "type": "function",
                "function": [
                    "name": tool.buddyToolName,
                    "description": "[\(tool.serverName) MCP] \(tool.description)",
                    "parameters": paramsObj
                ]
            ])
        }
        return schemas
    }

    func executeConnectedTool(name: String, arguments: [String: String]) async -> ToolExecutionResult? {
        switch name {
        case "manage_reminders":
            return await reminders.handleTool(arguments: arguments)

        case "manage_calendar":
            return calendar.handleTool(arguments: arguments)

        case "manage_app":
            return await AppControlTools.handle(arguments: arguments)

        // Legacy connected tool names stay callable for old prompts and slash commands.
        case "get_calendar_events":
            return calendar.handleTool(arguments: ["action": "list"])

        case "list_reminders":
            return await reminders.handleTool(arguments: ["action": "list"])

        case "add_reminder":
            var args = arguments
            args["action"] = "create"
            return await reminders.handleTool(arguments: args)

        case "check_gmail":
            await connections.refreshAllGmail()
            let text = connections.gmailSummaryForBrief()
            let out = text.isEmpty ? "No Gmail accounts connected yet. Add one in Customize → Connections." : text
            let ok = connections.gmailAccounts.contains(where: \.enabled) && connections.gmailLastError == nil
            return ToolExecutionResult(output: out, event: ToolEvent(toolName: name, summary: ok ? "Checked Gmail (\(connections.gmailUnreadCount) unread)" : "Gmail check failed", succeeded: ok))

        case "save_gmail_draft":
            let ref = arguments["message_ref"] ?? arguments["ref"] ?? ""
            let body = (arguments["body"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let target = connections.gmailDraftTarget(ref: ref) else {
                return ToolExecutionResult(output: "Unknown message_ref. Ask the user to tap Draft reply on the email in the Gmail tile again.", event: ToolEvent(toolName: name, summary: "Draft not saved", succeeded: false))
            }
            guard !body.isEmpty else {
                return ToolExecutionResult(output: "The draft body is empty.", event: ToolEvent(toolName: name, summary: "Draft not saved", succeeded: false))
            }
            do {
                try await connections.saveGmailReplyDraft(to: target, body: body)
                return ToolExecutionResult(output: "Saved to Gmail Drafts in \(target.accountEmail), threaded under \"\(target.subject)\". It was not sent.", event: ToolEvent(toolName: name, summary: "Saved Gmail draft", succeeded: true))
            } catch {
                return ToolExecutionResult(output: "Couldn't save the draft: \(error.localizedDescription)", event: ToolEvent(toolName: name, summary: "Draft not saved", succeeded: false))
            }

        case "check_github":
            await connections.refreshGitHub()
            let text = connections.githubSummaryForBrief()
            let out = text.isEmpty ? "GitHub is not connected yet. Connect it in Customize → Connections." : text
            return ToolExecutionResult(output: out, event: ToolEvent(toolName: name, summary: "Checked GitHub", succeeded: connections.githubConnected))

        case "remember_fact":
            let result = memory.remember(arguments["fact"] ?? arguments["content"] ?? "")
            return ToolExecutionResult(output: result.message, event: ToolEvent(toolName: name, summary: result.ok ? "Saved memory" : "Memory not saved", succeeded: result.ok))

        case "list_memories":
            return ToolExecutionResult(output: memory.listText, event: ToolEvent(toolName: name, summary: "Listed memories (\(memory.facts.count))", succeeded: true))

        case "forget_fact":
            let result = memory.forget(arguments["query"] ?? arguments["fact"] ?? "")
            return ToolExecutionResult(output: result.message, event: ToolEvent(toolName: name, summary: result.ok ? "Forgot memory" : "No memory matched", succeeded: result.ok))

        case "manage_automations":
            return automations.handleTool(arguments: arguments)

        default:
            if name.hasPrefix("mcp_") {
                var anyArgs: [String: Any] = [:]
                for (k, v) in arguments { anyArgs[k] = v }
                let res = await connections.callMCPTool(buddyToolName: name, arguments: anyArgs)
                return ToolExecutionResult(output: res.output, event: ToolEvent(toolName: name, summary: name.replacingOccurrences(of: "mcp_", with: ""), succeeded: res.succeeded))
            }
            return nil
        }
    }

    func checkProactiveHelpers(now: Date = Date()) {
        if prefs.proactiveMeetingAlert,
           let meeting = calendar.imminentMeeting ?? calendar.nextTodayMeeting,
           let trigger = ProactivePlanner.meetingTrigger(title: meeting.title, start: meeting.startDate, joinURL: meeting.joinURL, now: now, enabled: true) {
            proactive.fire(trigger, key: "meeting-\(meeting.id)", now: now)
        }
        if prefs.proactiveReminderAlert {
            for item in reminders.reminders {
                if let trigger = ProactivePlanner.reminderTrigger(title: item.title, due: item.dueDate, now: now, enabled: true) {
                    proactive.fire(trigger, key: "reminder-\(item.id)", now: now)
                    break
                }
            }
        }
        if prefs.proactiveBatteryAlert {
            if isPluggedIn {
                proactive.reset(key: "battery-low")
            } else if let trigger = ProactivePlanner.batteryTrigger(percent: batteryPercent, isPluggedIn: false, enabled: true) {
                proactive.fire(trigger, key: "battery-low", now: now)
            }
        }
    }

    func openCommandPalette() {
        collapseWork?.cancel()
        collapseWork = nil
        if !isExpanded { expand() }
        isCommandPaletteOpen = true
        isTypingFieldActive = true
        DiagnosticsLog.append("Palette opened")
        onRequestKeyFocus?()
        onLayoutChange?()
    }

    func closeCommandPalette(reason: String = "") {
        guard isCommandPaletteOpen else { return }
        isCommandPaletteOpen = false
        isTypingFieldActive = false
        DiagnosticsLog.append(reason.isEmpty ? "Palette closed" : "Palette closed (\(reason))")
        onLayoutChange?()
    }

    func performPaletteAction(_ action: PaletteAction) {
        isCommandPaletteOpen = false
        isTypingFieldActive = false
        switch action {
        case .tab(let tab):
            DiagnosticsLog.append("Palette action: tab \(tab.rawValue)")
            selectedTab = tab
            if tab == .buddy || tab == .clipboard || tab == .tools || tab == .settings { onRequestKeyFocus?() }
        case .settings(let section):
            DiagnosticsLog.append("Palette action: settings \(section.rawValue)")
            settingsSection = section
            selectedTab = .settings
            onRequestKeyFocus?()
        case .insertChatCommand(let text):
            DiagnosticsLog.append("Palette action: command \(text.trimmingCharacters(in: .whitespaces))")
            let alreadyOnBuddy = selectedTab == .buddy
            selectedTab = .buddy
            aiChat.draft = text
            onRequestKeyFocus?()
            if alreadyOnBuddy { chatFocusRequest += 1 }
        case .macAction(let action):
            DiagnosticsLog.append("Palette action: mac \(action)")
            Task { @MainActor in
                if action.lowercased().hasPrefix("start_timer:") {
                    let mins = max(1, Int(action.dropFirst("start_timer:".count)) ?? 5)
                    self.timer.setPreset(minutes: mins)
                    self.timer.start()
                } else {
                    _ = AgentTools.defaultMacAction(action)
                }
            }
        case .newChat:
            DiagnosticsLog.append("Palette action: new chat")
            selectedTab = .buddy
            _ = aiChat.newChat()
            onRequestKeyFocus?()
        case .openBuddyWindow:
            DiagnosticsLog.append("Palette action: buddy window")
            openBuddyWindow()
        }
        onLayoutChange?()
    }

    func toggleCaffeine() {
        if isCaffeineActive {
            stopCaffeine()
        } else {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
            proc.arguments = ["-di"]
            do {
                try proc.run()
                caffeineProcess = proc
                isCaffeineActive = true
            } catch {
                isCaffeineActive = false
            }
        }
    }

    private func stopCaffeine() {
        if let proc = caffeineProcess, proc.isRunning {
            proc.terminate()
        }
        caffeineProcess = nil
        isCaffeineActive = false
    }

    func toggleDarkMode() {
        DispatchQueue.global(qos: .userInitiated).async {
            _ = AppleScriptRunner.execute("tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode")
        }
    }

    func toggleHideDesktop() {
        isDesktopHidden.toggle()
        let showDesktop = isDesktopHidden ? "false" : "true"
        DispatchQueue.global(qos: .userInitiated).async {
            let defaults = Process()
            defaults.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
            defaults.arguments = ["write", "com.apple.finder", "CreateDesktop", "-bool", showDesktop]
            try? defaults.run()
            defaults.waitUntilExit()

            let kill = Process()
            kill.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            kill.arguments = ["Finder"]
            try? kill.run()
        }
    }

    func expand(tab: BuddyTab? = nil) {
        collapseWork?.cancel()
        collapseWork = nil
        if let tab {
            selectedTab = tab
        } else if !isExpanded {
            let withinResumeWindow = Self.canResumeTab(lastCollapsedAt: lastCollapsedAt, now: Date(), window: resumeTabWindow)
            let canResumeCurrent = withinResumeWindow && (selectedTab == .settings || prefs.visibleMainTabs.contains(selectedTab))
            if !canResumeCurrent {
                selectedTab = prefs.visibleMainTabs.contains(.home) ? .home : (prefs.visibleMainTabs.first ?? .home)
            }
        } else if selectedTab != .settings && !prefs.visibleMainTabs.contains(selectedTab) {
            selectedTab = prefs.visibleMainTabs.first ?? .home
        }
        if !isExpanded {
            updateSystemPill()
            audio.refresh()
            withAnimation(.spring(response: 0.36, dampingFraction: 0.84, blendDuration: 0.12)) {
                isExpanded = true
            }
            onLayoutChange?()
        }
        if selectedTab == .buddy || selectedTab == .settings {
            onRequestKeyFocus?()
        }
    }

    func scheduleCollapse(delay: TimeInterval = 0.16) {
        guard !isPinned, !isDragTargeted, !isTypingFieldActive else { return }
        guard collapseWork == nil else { return } // Don't reset an already-pending collapse!
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.collapseWork = nil
                guard !self.isPinned, !self.isDragTargeted, !self.isTypingFieldActive else { return }
                self.isCommandPaletteOpen = false
                self.showMirror = false
                self.lastCollapsedAt = Date()
                withAnimation(.spring(response: 0.26, dampingFraction: 0.90, blendDuration: 0.10)) {
                    self.isExpanded = false
                }
                self.onLayoutChange?()
            }
        }
        collapseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func cancelCollapse() {
        collapseWork?.cancel()
        collapseWork = nil
    }

    func toggleExpanded() {
        if isExpanded {
            isPinned = false
            isTypingFieldActive = false
            isCommandPaletteOpen = false
            showMirror = false
            lastCollapsedAt = Date()
            withAnimation(.spring(response: 0.26, dampingFraction: 0.90, blendDuration: 0.10)) {
                isExpanded = false
            }
            onLayoutChange?()
        } else {
            expand()
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }

    func updateSystemPill() {
        clockText = formatter.string(from: Date())
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        var propsRef: Unmanaged<CFMutableDictionary>?
        if IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
           let props = propsRef?.takeRetainedValue() as? [String: Any] {
            batteryPercent = (props["CurrentCapacity"] as? NSNumber)?.intValue ?? batteryPercent
            isPluggedIn = (props["ExternalConnected"] as? Bool) ?? isPluggedIn
        }
    }
}
