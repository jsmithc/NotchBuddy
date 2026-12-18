import AppKit
import EventKit
import Foundation
import SwiftUI

private struct AppleReminderSnapshot: Hashable, Sendable {
    let id: String
    let title: String
    let completed: Bool
    let list: String
}

private final class ShellSafetyProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [ShellSafetyPrompt] = []
    private var allowNext = false

    func setAllow(_ allow: Bool) {
        lock.withLock { allowNext = allow }
    }

    private func record(_ prompt: ShellSafetyPrompt) -> Bool {
        lock.withLock {
            stored.append(prompt)
            return allowNext
        }
    }

    func confirm(_ prompt: ShellSafetyPrompt) async -> Bool {
        record(prompt)
    }

    var prompts: [ShellSafetyPrompt] {
        lock.withLock { stored }
    }

    func reset() {
        lock.withLock {
            stored.removeAll()
            allowNext = false
        }
    }
}

private struct AppleEventSnapshot: Hashable, Sendable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let calendar: String
}

@MainActor enum Verification {
    static func runIfRequested() -> Bool {
        setbuf(stdout, nil)
        let args = CommandLine.arguments
        if args.contains("--verify-apple-organizers") {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            let requestAccess = ProcessInfo.processInfo.environment["NOTCHBUDDY_APPLE_REQUEST_ACCESS"] == "1"
            if requestAccess { app.activate(ignoringOtherApps: true) }
            var liveDone = false
            var liveOK = false
            Task { @MainActor in
                liveOK = await verifyAppleOrganizersLive(requestAccess: requestAccess)
                liveDone = true
            }
            let deadline = Date().addingTimeInterval(requestAccess ? 600 : 30)
            while !liveDone && Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
            precondition(liveDone, "Apple organizer live checks timed out")
            precondition(liveOK, "Apple organizer live checks failed")
            return true
        }
        if args.contains("--verify-apple-organizers-chat") {
            setenv("NOTCHBUDDY_VERIFY", "1", 1)
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            var done = false
            var ok = false
            Task { @MainActor in
                ok = await verifyAppleOrganizersChat()
                done = true
            }
            let deadline = Date().addingTimeInterval(900)
            while !done && Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
            precondition(done, "Apple organizer chat verification timed out")
            precondition(ok, "Apple organizer chat verification failed")
            return true
        }
        if args.contains("--verify-coder-benchmark") {
            setenv("NOTCHBUDDY_VERIFY", "1", 1)
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            var done = false
            var ok = false
            Task { @MainActor in
                ok = await verifyCoderBenchmarks()
                done = true
            }
            let deadline = Date().addingTimeInterval(1800)
            while !done && Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
            precondition(done, "Coder benchmark verification timed out")
            precondition(ok, "Coder benchmark verification failed")
            return true
        }
        if args.contains("--verify-gmail") {
            setenv("NOTCHBUDDY_VERIFY", "1", 1)
            return GmailVerification.run()
        }
        if args.contains("--verify-refinements") {
            setenv("NOTCHBUDDY_VERIFY", "1", 1)
            let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
            let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
            defer { UserDefaults.standard.setPersistentDomain(saved, forName: domain) }
            let state = BuddyState()
            state.prefs.widthPreset = .standard
            for tab in BuddyTab.allCases {
                state.selectedTab = tab
                precondition(state.currentExpandedHeight == 234)
            }
            // Buddy matches the other (non-Home) pages at every width preset.
            state.selectedTab = .buddy
            state.prefs.widthPreset = .compact
            precondition(state.currentExpandedHeight == BuddyWidthPreset.compact.height)
            state.prefs.widthPreset = .wide
            precondition(state.currentExpandedHeight == BuddyWidthPreset.wide.height)
            state.prefs.widthPreset = .standard
            state.selectedTab = .home
            state.showMirror = true
            precondition(state.currentExpandedHeight == 234)
            // Idle return to Home: resume the last tab only within the 30-second window.
            precondition(state.resumeTabWindow == 30)
            let collapseTime = Date()
            precondition(BuddyState.canResumeTab(lastCollapsedAt: nil, now: collapseTime, window: state.resumeTabWindow) == false)
            precondition(BuddyState.canResumeTab(lastCollapsedAt: collapseTime, now: collapseTime.addingTimeInterval(29.9), window: state.resumeTabWindow))
            precondition(!BuddyState.canResumeTab(lastCollapsedAt: collapseTime, now: collapseTime.addingTimeInterval(30.1), window: state.resumeTabWindow))
            state.isExpanded = true
            state.selectedTab = .buddy
            state.toggleExpanded()
            precondition(!state.isExpanded)
            state.expand()
            precondition(state.isExpanded && state.selectedTab == .buddy)
            state.isExpanded = false
            state.selectedTab = .home
            state.stop()
            let args = ["name": "Mint Sprout", "body_shape": "round", "top_feature": "sprout", "eye_style": "kawaii", "icon_shape": "squircle", "icon_feature": "sprout", "icon_face": "dots"]
            let style = CustomBuddyStyle.from(arguments: args)
            precondition(style.iconShape == .squircle && style.iconFeature == .sprout && style.iconFace == .dots)
            // Zebra & rich anatomy + custom_layers + true black preservation
            let zebra = CustomBuddyStyle.from(arguments: [
                "name": "Savanna Zebra",
                "body_shape": "long",
                "primary_hex": "#F8FAFC",
                "accent_hex": "#CBD5E1",
                "pattern": "zebra_stripes",
                "pattern_hex": "#121216",
                "top_feature": "mane",
                "side_feature": "tail",
                "muzzle": "snout",
                "eye_style": "round_bright",
                "motion": "bounce",
                "anim_speed": "lively",
                "aura": "glow",
                "icon_shape": "long",
                "icon_feature": "mane",
                "icon_pattern": "stripes",
                "icon_face": "snout",
                "custom_layers": "[{\"kind\":\"circle\",\"x\":0,\"y\":-0.30,\"w\":0.08,\"h\":0.08,\"hex\":\"#FDE047\",\"anim\":\"pulse\"}]"
            ])
            precondition(zebra.pattern == .zebraStripes && zebra.patternHex == "#121216")
            precondition(zebra.topFeature == .mane && zebra.muzzle == .snout && zebra.sideFeature == .tail)
            precondition(zebra.iconPattern == .stripes && zebra.iconFace == .snout && zebra.customLayers.count == 1)
            // API route separation + Crew Auto junior/apprentice selection (never senior in Auto)
            precondition(AIProviderKind.lapis.defaultEndpoint == "https://lapis.im/v1/local/chat/completions")
            precondition(AIProviderKind.lapisCrew.defaultEndpoint == "https://lapis.im/api/crew/v1/chat/completions")
            precondition(BuddyPreferences.migrateLapisEndpoint("https://lapis.im/v1/chat/completions") == "https://lapis.im/v1/local/chat/completions")
            precondition(BuddyPreferences.isLegacyHostedLapisModel("lapis/space-bunny"))
            let sampleCrew = [
                DiscoveredModel(name: "frontier-senior-xl", source: "Lapis Crew", chatEndpoint: AIProviderKind.lapisCrew.defaultEndpoint, sizeLabel: nil, readiness: "ready", seniority: "senior"),
                DiscoveredModel(name: "nemotron-3.5-lightning-free", source: "Lapis Crew", chatEndpoint: AIProviderKind.lapisCrew.defaultEndpoint, sizeLabel: nil, readiness: "ready", seniority: "junior"),
                DiscoveredModel(name: "mimo-v2.6-flash", source: "Lapis Crew", chatEndpoint: AIProviderKind.lapisCrew.defaultEndpoint, sizeLabel: nil, readiness: "ready", seniority: "apprentice")
            ]
            precondition(AutomaticBuddyRouter.selectAutoCrewModel(from: sampleCrew) == "nemotron-3.5-lightning-free")
            let apprenticeOnly = [sampleCrew[0], sampleCrew[2]]
            precondition(AutomaticBuddyRouter.selectAutoCrewModel(from: apprenticeOnly) == "mimo-v2.6-flash")

            // Context effort scales differently by mode; cap by maximum, model metadata, and Lapis name hints.
            let newMax = AgentContextBudget.defaultMaximumTokens
            precondition(newMax == 204800)
            precondition(AgentContextBudget.tokens(maximum: newMax, persona: .assistant, override: nil) == 8192)
            precondition(AgentContextBudget.tokens(maximum: newMax, persona: .assistant, override: .med) == 16384)
            precondition(AgentContextBudget.tokens(maximum: newMax, persona: .assistant, override: .high) == 32768)
            precondition(AgentContextBudget.tokens(maximum: newMax, persona: .concise, override: nil) == 65536)
            precondition(AgentContextBudget.tokens(maximum: newMax, persona: .concise, override: .low) == 32768)
            precondition(AgentContextBudget.tokens(maximum: newMax, persona: .concise, override: .high) == 102400)
            precondition(AgentContextBudget.tokens(maximum: newMax, persona: .coder, override: nil) == 204800)
            precondition(AgentContextBudget.tokens(maximum: newMax, persona: .coder, override: .low) == 32768)
            precondition(AgentContextBudget.tokens(maximum: newMax, persona: .coder, override: .med) == 102400)
            precondition(AgentContextBudget.tokens(maximum: 65536, persona: .coder, override: .high) == 65536)
            precondition(AgentContextBudget.tokens(maximum: newMax, persona: .coder, override: .high, modelLimit: 262144) == 204800)
            precondition(AgentContextBudget.tokens(maximum: newMax, persona: .coder, override: .high, modelLimit: 65536) == 65536)
            precondition(AgentContextBudget.nameHintLimit(for: "ornith-1.5-9b-64k") == 65536)
            precondition(AgentContextBudget.nameHintLimit(for: "big-model-128k") == 131072)
            precondition(AgentContextBudget.nameHintLimit(for: "ornith-1.5-9b") == nil)
            precondition(AgentEffort.parse("low") == .low && AgentEffort.parse("medium") == .med && AgentEffort.parse("full") == .high)
            precondition(AgentContextBudget.summary(maximum: newMax, persona: .assistant, override: nil) == "Low · 8K of 200K")
            precondition(AgentContextBudget.summary(maximum: newMax, persona: .concise, override: nil) == "Med · 64K of 200K")
            precondition(AgentContextBudget.summary(maximum: newMax, persona: .coder, override: nil) == "High · 200K of 200K")
            precondition(AgentContextBudget.summary(maximum: newMax, persona: .coder, override: .high, modelLimit: 65536) == "High · 64K of 64K")
            // GGUF metadata context length parser fixture.
            var ggufFixture = Data("GGUF".utf8)
            func appendLE(_ value: UInt64, _ bytes: Int) {
                for i in 0..<bytes { ggufFixture.append(UInt8((value >> (8 * UInt64(i))) & 0xFF)) }
            }
            appendLE(3, 4); appendLE(0, 8); appendLE(1, 8)
            let key = "demo.context_length"
            appendLE(UInt64(key.utf8.count), 8); ggufFixture.append(Data(key.utf8))
            appendLE(4, 4); appendLE(262144, 4)
            let ggufURL = FileManager.default.temporaryDirectory.appendingPathComponent("nb-context-\(UUID().uuidString).gguf")
            try! ggufFixture.write(to: ggufURL)
            precondition(LocalModelScanner.ggufContextLength(at: ggufURL.path) == 262144)
            try? FileManager.default.removeItem(at: ggufURL)
            precondition(LocalModelScanner.ggufContextLength(at: "/tmp/no-such-model.gguf") == nil)
            let model54GB: Int64 = Int64(5.4 * 1_073_741_824)
            precondition(AgentContextBudget.localSafeContextLimit(modelSizeBytes: model54GB, physicalMemoryBytes: 16 * 1_073_741_824, trainedLimit: 262144) == 102400)
            precondition(AgentContextBudget.localSafeContextLimit(modelSizeBytes: model54GB, physicalMemoryBytes: 32 * 1_073_741_824, trainedLimit: 262144) == 204800)
            precondition(AgentContextBudget.localSafeContextLimit(modelSizeBytes: model54GB, physicalMemoryBytes: 16 * 1_073_741_824, trainedLimit: 65536) == 65536)

            // Local-stream crash hardening: every partial prefix must parse without crashing.
            let lt = "\u{003C}"
            let streamSample = "Plan " + lt + "think" + ">reason " + lt + "tool_call" + ">{\"name\":\"read_file\",\"arguments\":{\"path\":\"a\"}}" + lt + "/tool_call" + lt + "/think" + "> Done " + lt + "think" + ">late"
            for n in 0...streamSample.count {
                let prefix = String(streamSample.prefix(n))
                _ = AgentTools.visibleStreamingText(from: prefix)
                _ = AgentTools.stripToolCallMarkup(from: prefix)
                _ = AgentTools.parseTextToolCalls(from: prefix)
            }
            let mdSample = "# Title\n\n- item\n  continued\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n```swift\nprint(1)\n```\n> quote\n"
            for n in 0...mdSample.count {
                _ = ChatMarkdownParser.parse(String(mdSample.prefix(n)))
            }
            precondition(AgentTools.parseTodos(#"[{"content":"Inspect","status":"completed"}]"#).count == 1)
            precondition(AgentTools.parseTodos("[ ] one\n[~] two\n[x] three").map(\.status) == ["pending", "in_progress", "completed"])

            // Streaming-only talking mood check
            let moodChat = AIChatController()
            moodChat.sessions[0].draft = ""
            moodChat.sessions[0].isSending = true
            moodChat.sessions[0].isStreamingText = false
            moodChat.sessions[0].loadingStatus = "Loading model…"
            precondition(moodChat.currentMood == .thinking)
            moodChat.sessions[0].loadingStatus = nil
            precondition(moodChat.currentMood == .thinking)
            moodChat.sessions[0].isStreamingText = true
            precondition(moodChat.currentMood == .speaking)
            moodChat.sessions[0].activeToolStatus = "Viewing screen…"
            precondition(moodChat.currentMood == .searching)
            moodChat.sessions[0].activeToolStatus = nil
            moodChat.sessions[0].isSending = false
            moodChat.sessions[0].isStreamingText = false
            precondition(moodChat.currentMood == .idle)

            // Coder harness + screen tool verification
            let coderNames = Set(AgentTools.openAIToolsSchema(for: .coder).compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
            let chatNames = Set(AgentTools.openAIToolsSchema(for: .assistant).compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
            precondition(["list_dir", "glob_search", "grep_search", "read_file", "edit_file", "write_file", "run_shell", "todo_write", "capture_screen", "manage_automations"].allSatisfy(coderNames.contains))
            precondition(chatNames.contains("capture_screen") && chatNames.contains("manage_automations") && !chatNames.contains("run_shell"))
            // Assistant mode naming + always-available organizer/app tools in every persona.
            precondition(AgentPersona.assistant.rawValue == "Assistant")
            precondition(AgentPersona.allCases.map(\.rawValue) == ["Assistant", "Coder", "Concise"])
            precondition((try? JSONDecoder().decode(AgentPersona.self, from: Data("\"Chat\"".utf8))) == .assistant)
            // No visible stale Chat mode labels; old saved Chat selections and titles migrate to Assistant.
            precondition(!AgentPersona.allCases.contains { $0.rawValue.localizedCaseInsensitiveContains("chat") })
            precondition(HomeActionKind.resumeChat.rawValue == "Last Conversation")
            precondition(HomeActionKind.fromStored("Last Chat") == .resumeChat)
            precondition(ChatSession().title == "New conversation" && ChatSession.isDefaultTitle("New Chat") && ChatSession.isDefaultTitle("New conversation"))
            precondition(!SlashCommands.all.contains { $0.summary.localizedCaseInsensitiveContains("chat") })
            precondition(!CommandPaletteCatalog.all().contains { command in
                command.title.localizedCaseInsensitiveContains("chat") || command.subtitle.localizedCaseInsensitiveContains("chat")
            })
            precondition(!BuddySkillLibrary.all.contains { skill in
                (skill.name + skill.summary + skill.example).localizedCaseInsensitiveContains("chat")
            })
            precondition(!WhatsNew.highlights.contains { item in
                item.title.localizedCaseInsensitiveContains("chat mode") || item.detail.localizedCaseInsensitiveContains("chat mode")
            })
            func organizerProps(_ name: String) -> Set<String> {
                guard let tool = AgentTools.openAIToolsSchema(for: .assistant).first(where: { ($0["function"] as? [String: Any])?["name"] as? String == name }),
                      let function = tool["function"] as? [String: Any],
                      let parameters = function["parameters"] as? [String: Any],
                      let properties = parameters["properties"] as? [String: Any] else { return [] }
                return Set(properties.keys)
            }
            let reminderSchemaProps = organizerProps("manage_reminders")
            let calendarSchemaProps = organizerProps("manage_calendar")
            let sharedOrganizerFields: Set<String> = ["action", "id", "title", "new_title", "match", "query", "date", "time", "notes"]
            precondition(sharedOrganizerFields.isSubset(of: reminderSchemaProps) && sharedOrganizerFields.isSubset(of: calendarSchemaProps))
            precondition(["priority", "list", "clear_due", "completed"].allSatisfy(reminderSchemaProps.contains))
            precondition(["end_date", "end_time", "duration_minutes", "all_day", "location", "calendar"].allSatisfy(calendarSchemaProps.contains))
            for persona in AgentPersona.allCases {
                let prompt = PromptBuilder.systemPrompt(persona: persona, tier: .large, isLocalOrCluster: false, currentDateString: "test")
                precondition(!prompt.localizedCaseInsensitiveContains("chat mode"))
            }
            let organizerTools: Set<String> = ["manage_reminders", "manage_calendar", "manage_app"]
            precondition(organizerTools.allSatisfy(chatNames.contains) && organizerTools.allSatisfy(coderNames.contains))
            for persona in AgentPersona.allCases {
                let names = Set(AgentTools.openAIToolsSchema(for: persona).compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
                precondition(organizerTools.allSatisfy(names.contains), "Missing organizer tools for \(persona.rawValue)")
            }
            let assistantPrompt = PromptBuilder.systemPrompt(persona: .assistant, tier: .large, isLocalOrCluster: false, currentDateString: "test")
            precondition(assistantPrompt.contains("Assistant mode") && organizerTools.allSatisfy(assistantPrompt.contains))
            let xmlPrompt = PromptBuilder.systemPrompt(persona: .assistant, tier: .small, isLocalOrCluster: true, currentDateString: "test", useXMLToolFallback: true)
            precondition(organizerTools.allSatisfy(xmlPrompt.contains))
            let xmlOrganizerCalls = AgentTools.parseTextToolCalls(from: #"<tool_call>{"name":"manage_reminders","arguments":{"action":"create","title":"Call mom","date":"tomorrow","time":"18:00"}}</tool_call>"#)
            precondition(xmlOrganizerCalls.count == 1 && xmlOrganizerCalls[0].name == "manage_reminders")
            // Conversation history must replay real assistant tool calls and tool results.
            let tracedCall = ParsedToolCall(id: "call_test_1", name: "manage_reminders", arguments: ["action": "create", "title": "Test item"])
            let tracedEvent = AIChatController.toolTraceEvent(ToolEvent(toolName: "manage_reminders", summary: "Added reminder", succeeded: true), call: tracedCall, output: "Added reminder 'Test item' to Apple Reminders")
            precondition(tracedEvent.callID == "call_test_1" && tracedEvent.argumentsJSON?.contains("Test item") == true && tracedEvent.output?.contains("Added reminder") == true)
            let decodedTraceEvent = try! JSONDecoder().decode(ToolEvent.self, from: JSONEncoder().encode(tracedEvent))
            precondition(decodedTraceEvent == tracedEvent)
            let legacyEvent = try! JSONDecoder().decode(ToolEvent.self, from: Data(#"{"id":"A6C4D54A-4D9E-4A83-941D-3B9F92621B8D","toolName":"manage_calendar","summary":"Added event","succeeded":true}"#.utf8))
            precondition(legacyEvent.output == nil && legacyEvent.toolName == "manage_calendar")
            let traceHistory = [
                ChatMessage(role: .user, text: "add a reminder to test", attachmentName: nil, timestamp: Date()),
                ChatMessage(role: .assistant, text: "Done.", attachmentName: nil, toolEvents: [tracedEvent], timestamp: Date()),
                ChatMessage(role: .user, text: "actually rename those", attachmentName: nil, timestamp: Date())
            ]
            let traceSchema = AgentTools.openAIToolsSchema(for: .assistant)
            let tracePrompt = PromptBuilder.systemPrompt(persona: .assistant, tier: .small, isLocalOrCluster: true, currentDateString: "test")
            let rebuiltHistory = AIChatController.openAIHistoryMessages(history: traceHistory, latestAttachment: nil, toolsSchema: traceSchema, systemPrompt: tracePrompt, contextTokens: 32768, maxTokens: 1024, provider: .local)
            let rebuiltCalls = rebuiltHistory.compactMap { $0["tool_calls"] as? [[String: Any]] }
            let rebuiltToolResults = rebuiltHistory.filter { ($0["role"] as? String) == "tool" }
            precondition(rebuiltCalls.count == 1 && rebuiltCalls[0].first?["id"] as? String == "call_test_1")
            precondition(rebuiltToolResults.count == 1 && rebuiltToolResults[0]["tool_call_id"] as? String == "call_test_1" && (rebuiltToolResults[0]["content"] as? String)?.contains("Added reminder") == true)
            precondition(rebuiltHistory.last?["role"] as? String == "user" && rebuiltHistory.last?["content"] as? String == "actually rename those")
            var longHistory: [ChatMessage] = []
            for i in 0..<14 {
                longHistory.append(ChatMessage(role: .user, text: "old filler request \(i) " + String(repeating: "detail ", count: 20), attachmentName: nil, timestamp: Date()))
                longHistory.append(ChatMessage(role: .assistant, text: "old filler reply \(i) " + String(repeating: "answer ", count: 20), attachmentName: nil, timestamp: Date()))
            }
            longHistory.append(ChatMessage(role: .user, text: "latest request", attachmentName: nil, timestamp: Date()))
            let trimmedHistory = AIChatController.openAIHistoryMessages(history: longHistory, latestAttachment: nil, toolsSchema: traceSchema, systemPrompt: tracePrompt, contextTokens: 8192, maxTokens: 1024, provider: .local)
            precondition(trimmedHistory.count < longHistory.count && trimmedHistory.last?["content"] as? String == "latest request")
            let followUpHistory = [traceHistory[0], traceHistory[1], ChatMessage(role: .user, text: "ok delete them now", attachmentName: nil, timestamp: Date())]
            precondition(AIChatController.shouldRetryWithoutToolCall(history: followUpHistory, persona: .assistant, response: "Done! Both deleted successfully."))
            precondition(AIChatController.shouldRetryWithoutToolCall(history: [ChatMessage(role: .user, text: "add a reminder to call mom", attachmentName: nil, timestamp: Date())], persona: .assistant, response: "I did it."))
            precondition(!AIChatController.shouldRetryWithoutToolCall(history: [ChatMessage(role: .user, text: "what's a good local model to try?", attachmentName: nil, timestamp: Date())], persona: .assistant, response: "Try Ornith 1.5 9B for 16 GB Macs."))
            precondition(!AIChatController.shouldRetryWithoutToolCall(history: [ChatMessage(role: .user, text: "add a reminder", attachmentName: nil, timestamp: Date())], persona: .assistant, response: "What should the reminder say?"))
            print("PASS: tool history replay and missing-tool retry classification — real calls/results replay, context history trims, action claims retry, normal chat and clarification do not")
            let fallbackNote = AgentTools.connectedToolsPromptNote(from: nil)
            precondition(organizerTools.allSatisfy(fallbackNote.contains))
            // Shared date/time parsing for reminders and calendar tools.
            let fixedNow = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 10, minute: 0))!
            // Relative to fixedNow, not the real clock (this check failed once the date moved on).
            let fixedTomorrow = Calendar.current.date(byAdding: .day, value: 1, to: fixedNow)!
            func isFixedTomorrow(_ d: Date) -> Bool { Calendar.current.isDate(d, inSameDayAs: fixedTomorrow) }
            let parsedDue = OrganizerDateParser.parseDateTime(dateRaw: "2026-12-18", timeRaw: "15:30", now: fixedNow)
            precondition(parsedDue?.hasTime == true && Calendar.current.component(.hour, from: parsedDue!.date) == 15 && Calendar.current.component(.minute, from: parsedDue!.date) == 30)
            let naturalDue = OrganizerDateParser.parseDateTime(dateRaw: "tomorrow at 9am", timeRaw: nil, now: fixedNow)
            precondition(naturalDue?.hasTime == true && Calendar.current.component(.hour, from: naturalDue!.date) == 9 && isFixedTomorrow(naturalDue!.date))
            let dateOnlyDue = OrganizerDateParser.parseDateTime(dateRaw: "tomorrow", timeRaw: nil, now: fixedNow)
            precondition(dateOnlyDue?.hasTime == false && isFixedTomorrow(dateOnlyDue!.date))
            let parsedAutomationCall = AgentTools.parseTextToolCalls(from: #"<tool_call>{"name":"manage_automations","arguments":{"action":"create","title":"Daily News","prompt":"Summarize tech news","time":"07:30"}}</tool_call>"#)
            precondition(parsedAutomationCall.count == 1 && parsedAutomationCall[0].name == "manage_automations" && parsedAutomationCall[0].arguments["time"] == "07:30")
            precondition(AIChatController.toolKindLabel(for: "manage_automations") == "Skill · manage_automations")
            precondition(AIChatController.toolKindLabel(for: "mcp_linear_list_issues") == "MCP · linear_list_issues")
            precondition(AIChatController.toolKindLabel(for: "web_search") == "Tool · web_search")

            // Buddy automation skill: create, edit, list, pause, delete through chat tool arguments
            let automationSkill = BuddyAutomationController()
            automationSkill.automations = []
            let created = automationSkill.handleTool(arguments: ["action": "create", "title": "Daily News", "prompt": "Summarize top tech news", "time": "07:45", "weekdays_only": "true"])
            precondition(created.event.succeeded && created.event.toolName == "manage_automations" && automationSkill.automations.count == 1)
            precondition(automationSkill.automations[0].schedule == .daily(hour: 7, minute: 45, weekdaysOnly: true))
            let updated = automationSkill.handleTool(arguments: ["action": "update", "title": "Daily News", "new_title": "Morning News", "time": "09:15", "prompt": "Give 5 tech headlines"])
            precondition(updated.event.succeeded && automationSkill.automations[0].title == "Morning News")
            precondition(automationSkill.automations[0].schedule == .daily(hour: 9, minute: 15, weekdaysOnly: true) && automationSkill.automations[0].prompt == "Give 5 tech headlines")
            let intervalCreated = automationSkill.handleTool(arguments: ["action": "create", "title": "Stretch", "prompt": "Remind me to stretch", "schedule_type": "interval", "interval_minutes": "45"])
            precondition(intervalCreated.event.succeeded && automationSkill.automations.count == 2 && automationSkill.automations[1].schedule == .interval(minutes: 45))
            let listed = automationSkill.handleTool(arguments: ["action": "list"])
            precondition(listed.event.succeeded && listed.output.contains("Morning News") && listed.output.contains("Stretch"))
            let pausedAutomation = automationSkill.handleTool(arguments: ["action": "disable", "title": "Stretch"])
            precondition(pausedAutomation.event.succeeded && !automationSkill.automations[1].enabled)
            let deleted = automationSkill.handleTool(arguments: ["action": "delete", "title": "Stretch"])
            precondition(deleted.event.succeeded && automationSkill.automations.count == 1)
            let invalid = automationSkill.handleTool(arguments: ["action": "create", "title": "No prompt"])
            precondition(!invalid.event.succeeded)
            print("PASS: manage_automations chat skill — create, edit, interval, list, pause, delete, schema and XML fallback")

            // Slash commands: matching, inline completion selection, execution and run_chat_command tool
            precondition(SlashCommands.matches(for: "/h").map(\.name) == ["help"])
            precondition(SlashCommands.matches(for: "/b").map(\.name) == ["brief"])
            precondition(SlashCommands.matches(for: "/c").map(\.name) == ["clear", "clipboard", "calc"])
            precondition(SlashCommands.matches(for: "hello /c").isEmpty)
            precondition(SlashCommands.matches(for: "/search cats").isEmpty)
            precondition(SlashCommands.completedText(for: SlashCommands.all.first { $0.name == "search" }!) == "/search ")
            precondition(SlashCommands.completedText(for: SlashCommands.all.first { $0.name == "help" }!) == "/help ")
            let parsedSlash = SlashCommands.command(from: "/search cats and dogs")
            precondition(parsedSlash?.command.name == "search" && parsedSlash?.args == "cats and dogs")
            precondition(SlashCommands.command(from: "hello") == nil)
            precondition(SlashCommands.command(from: "/") == nil)
            var completion = SlashCompletionState()
            completion.update(draft: "/c")
            precondition(completion.options.count == 3 && completion.selectedIndex == nil && completion.selectedCommand == nil)
            completion.moveRight()
            precondition(completion.selectedIndex == 0 && completion.selectedCommand?.name == "clear")
            completion.moveRight()
            precondition(completion.selectedIndex == 1 && completion.selectedCommand?.name == "clipboard")
            completion.moveLeft()
            precondition(completion.selectedIndex == 0 && completion.selectedCommand?.name == "clear")
            completion.moveLeft()
            precondition(completion.selectedIndex == 2 && completion.selectedCommand?.name == "calc")
            completion.update(draft: "/cl")
            precondition(completion.options.map(\.name) == ["clear", "clipboard"] && completion.selectedIndex == nil)
            // Tab picks the first option; Enter without a highlighted option sends the typed text as-is.
            precondition(completion.options.first?.token == "/clear")
            let slashChatTools = Set(AgentTools.openAIToolsSchema(for: .assistant).compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
            precondition(slashChatTools.contains("run_chat_command"))
            let parsedCommandCall = AgentTools.parseTextToolCalls(from: #"<tool_call>{"name":"run_chat_command","arguments":{"command":"/time"}}</tool_call>"#)
            precondition(parsedCommandCall.count == 1 && parsedCommandCall[0].name == "run_chat_command" && parsedCommandCall[0].arguments["command"] == "/time")
            precondition(AIChatController.toolKindLabel(for: "run_chat_command") == "Skill · run_chat_command")
            let slashChat = AIChatController()
            slashChat.sessions = [ChatSession(persona: .assistant)]
            slashChat.activeSessionID = slashChat.sessions[0].id
            let slashPrefs = BuddyPreferences()
            var slashDone = false
            Task { @MainActor in
                let helpOutcome = await slashChat.runSlashCommand("/help", using: slashPrefs)
                precondition(helpOutcome == .handled)
                precondition(slashChat.sessions[0].messages.count == 2 && slashChat.sessions[0].messages[1].text.contains("/search"))
                let calcOutcome = await slashChat.runSlashCommand("/calc 6 * 7", using: slashPrefs)
                precondition(calcOutcome == .handled)
                precondition(slashChat.sessions[0].messages.last?.text == "42")
                let unknownOutcome = await slashChat.runSlashCommand("/nope", using: slashPrefs)
                precondition(unknownOutcome == .handled && slashChat.sessions[0].messages.last?.text.contains("Unknown command") == true)
                let normalOutcome = await slashChat.runSlashCommand("what is / not a command", using: slashPrefs)
                precondition(normalOutcome == .notACommand)
                let clearOutcome = await slashChat.runSlashCommand("/clear", using: slashPrefs)
                precondition(clearOutcome == .handled && slashChat.sessions[0].messages.isEmpty)
                let newOutcome = await slashChat.runSlashCommand("/new", using: slashPrefs)
                if case .newSession(let id) = newOutcome {
                    precondition(slashChat.activeSessionID == id && slashChat.sessions.count >= 2)
                } else {
                    preconditionFailure("Expected /new to create a session")
                }
                let toolResult = await slashChat.runChatCommandTool("/calc 2 + 5", using: slashPrefs, sessionID: slashChat.activeSessionID)
                precondition(toolResult.output == "7" && toolResult.event.toolName == "calculate")
                let effortHighOutcome = await slashChat.runSlashCommand("/effort high", using: slashPrefs)
                precondition(effortHighOutcome == .handled && slashChat.sessions.first(where: { $0.id == slashChat.activeSessionID })?.effort == .high)
                let effortLowOutcome = await slashChat.runSlashCommand("/effort low", using: slashPrefs)
                precondition(effortLowOutcome == .handled && slashChat.sessions.first(where: { $0.id == slashChat.activeSessionID })?.effort == .low)
                let effortMedOutcome = await slashChat.runSlashCommand("/effort med", using: slashPrefs)
                precondition(effortMedOutcome == .handled && slashChat.sessions.first(where: { $0.id == slashChat.activeSessionID })?.effort == .med)
                let effortAutoOutcome = await slashChat.runSlashCommand("/effort auto", using: slashPrefs)
                precondition(effortAutoOutcome == .handled && slashChat.sessions.first(where: { $0.id == slashChat.activeSessionID })?.effort == nil)
                let shellResult = await CoderAndScreenTools.runShell(command: "echo shell-ok; pwd; printf 'a\\nb\\n' | wc -l | tr -d ' '", cwd: nil, timeoutSeconds: 8)
                let shellOutput = shellResult.output.trimmingCharacters(in: .whitespacesAndNewlines)
                precondition(shellResult.event.succeeded && shellOutput.contains("Exit code: 0") && shellOutput.contains("shell-ok") && shellOutput.contains(FileManager.default.homeDirectoryForCurrentUser.path) && shellOutput.hasSuffix("2"))
                let badShell = await CoderAndScreenTools.runShell(command: "pwd", cwd: "/definitely/not-a-notchbuddy-folder", timeoutSeconds: 5)
                precondition(!badShell.event.succeeded && badShell.output.contains("working directory not found"))
                let todoResult = await AgentTools.execute(ParsedToolCall(id: "todo_1", name: "todo_write", arguments: ["todos": "[{\"content\":\"Inspect\",\"status\":\"completed\"},{\"content\":\"Fix\",\"status\":\"in_progress\"}]"]), persona: .coder)
                precondition(todoResult.event.succeeded && todoResult.output.contains("[x] 1. Inspect") && todoResult.output.contains("[~] 2. Fix"))
                let blockedTodo = await AgentTools.execute(ParsedToolCall(id: "todo_2", name: "todo_write", arguments: ["todos": "one"]), persona: .assistant)
                precondition(!blockedTodo.event.succeeded)
                let badEffort = await slashChat.runSlashCommand("/effort turbo", using: slashPrefs)
                precondition(badEffort == .handled && slashChat.sessions.first(where: { $0.id == slashChat.activeSessionID })?.messages.last?.text.contains("Usage:") == true)
                let skillsOutcome = await slashChat.runSlashCommand("/skills", using: slashPrefs)
                let activeAfterSkills = slashChat.sessions.first(where: { $0.id == slashChat.activeSessionID })
                precondition(skillsOutcome == .handled && activeAfterSkills?.messages.last?.text.contains("Buddy skills") == true)
                slashDone = true
            }
            let slashDeadline = Date().addingTimeInterval(30)
            while !slashDone && Date() < slashDeadline { RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01)) }
            precondition(slashDone, "Slash command checks timed out")
            print("PASS: slash commands — matching, arrow/tab/enter state, /help, /calc, /new, /clear, unknown command, run_chat_command tool")

            // Per-chat project folder: tools and shell start there, while ~ and absolute paths still work.
            var projectDone = false
            Task { @MainActor in
                let projectDir = FileManager.default.temporaryDirectory.appendingPathComponent("nb-project-\(UUID().uuidString.prefix(8))")
                try FileManager.default.createDirectory(at: projectDir.appendingPathComponent("sub"), withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: projectDir) }
                let projectDirName = projectDir.lastPathComponent
                let projectWrite = CoderAndScreenTools.writeFile(path: "note.txt", content: "hello project", baseDirectory: projectDir.path)
                precondition(projectWrite.event.succeeded && FileManager.default.fileExists(atPath: projectDir.appendingPathComponent("note.txt").path))
                let projectRead = CoderAndScreenTools.readFile(path: "note.txt", startLine: nil, endLine: nil, baseDirectory: projectDir.path)
                precondition(projectRead.event.succeeded && projectRead.output.contains("hello project"))
                let projectEdit = CoderAndScreenTools.editFile(path: "note.txt", oldText: "hello project", newText: "edited project", baseDirectory: projectDir.path)
                precondition(projectEdit.event.succeeded && projectEdit.output.contains(projectDir.appendingPathComponent("note.txt").path))
                let projectShell = await CoderAndScreenTools.runShell(command: "pwd; cat note.txt", cwd: nil, timeoutSeconds: 8, baseDirectory: projectDir.path)
                precondition(projectShell.event.succeeded && projectShell.output.contains(projectDirName) && projectShell.output.contains("edited project"))
                let nestedShell = await CoderAndScreenTools.runShell(command: "pwd", cwd: "sub", timeoutSeconds: 5, baseDirectory: projectDir.path)
                precondition(nestedShell.event.succeeded && nestedShell.output.contains("\(projectDirName)/sub"))
                let homeShell = await CoderAndScreenTools.runShell(command: "pwd", cwd: "~", timeoutSeconds: 5, baseDirectory: projectDir.path)
                precondition(homeShell.event.succeeded && homeShell.output.contains(FileManager.default.homeDirectoryForCurrentUser.path))
                let toolWrite = await AgentTools.execute(ParsedToolCall(id: "proj_write", name: "write_file", arguments: ["path": "tool.txt", "content": "via tool"]), persona: .coder, workingDirectory: projectDir.path)
                precondition(toolWrite.event.succeeded && FileManager.default.fileExists(atPath: projectDir.appendingPathComponent("tool.txt").path))
                let toolRead = await AgentTools.execute(ParsedToolCall(id: "proj_read", name: "read_file", arguments: ["path": "tool.txt"]), persona: .coder, workingDirectory: projectDir.path)
                precondition(toolRead.event.succeeded && toolRead.output.contains("via tool"))
                let toolShell = await AgentTools.execute(ParsedToolCall(id: "proj_shell", name: "run_shell", arguments: ["command": "pwd"]), persona: .coder, workingDirectory: projectDir.path)
                precondition(toolShell.event.succeeded && toolShell.output.contains(projectDirName))
                var projectSession = ChatSession(persona: .coder)
                projectSession.projectFolder = projectDir.path
                if let encoded = try? JSONEncoder().encode(projectSession),
                   let decoded = try? JSONDecoder().decode(ChatSession.self, from: encoded) {
                    precondition(decoded.projectFolder == projectDir.path)
                    if var legacy = try? JSONSerialization.jsonObject(with: encoded) as? [String: Any] {
                        legacy.removeValue(forKey: "projectFolder")
                        if let legacyData = try? JSONSerialization.data(withJSONObject: legacy),
                           let legacyDecoded = try? JSONDecoder().decode(ChatSession.self, from: legacyData) {
                            precondition(legacyDecoded.projectFolder == nil)
                        } else { preconditionFailure("Legacy ChatSession decode failed") }
                    } else { preconditionFailure("ChatSession JSON shape unexpected") }
                } else { preconditionFailure("ChatSession project folder round-trip failed") }
                projectDone = true
            }
            let projectDeadline = Date().addingTimeInterval(30)
            while !projectDone && Date() < projectDeadline { RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01)) }
            precondition(projectDone, "Project folder checks timed out")
            print("PASS: per-chat project folder — relative file tools and shell start in the chosen folder; ~, explicit cwd, and legacy session decoding still work")

            // Coder shell safety: destructive commands pause for confirmation; normal builds/tests run directly.
            var safetyDone = false
            Task { @MainActor in
                let safetyRoot = FileManager.default.temporaryDirectory.appendingPathComponent("nb-shell-safety-\(UUID().uuidString.prefix(8))")
                let safetyProject = safetyRoot.appendingPathComponent("project")
                try FileManager.default.createDirectory(at: safetyProject.appendingPathComponent(".build"), withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: safetyRoot) }
                let probe = ShellSafetyProbe()

                let deniedProject = await CoderAndScreenTools.runShell(command: "rm -rf .", cwd: safetyProject.path, timeoutSeconds: 5, baseDirectory: safetyProject.path, confirm: { await probe.confirm($0) })
                precondition(!deniedProject.event.succeeded && deniedProject.output.contains("Canceled by user"))
                precondition(probe.prompts.count == 1 && probe.prompts[0].reason.contains("project folder"))
                precondition(FileManager.default.fileExists(atPath: safetyProject.path))

                let noCallback = await CoderAndScreenTools.runShell(command: "rm -rf .", cwd: safetyProject.path, timeoutSeconds: 5, baseDirectory: safetyProject.path)
                precondition(!noCallback.event.succeeded && noCallback.output.contains("Confirmation required"))
                precondition(FileManager.default.fileExists(atPath: safetyProject.path))

                let importantDir = safetyProject.appendingPathComponent("important")
                try FileManager.default.createDirectory(at: importantDir, withIntermediateDirectories: true)
                probe.reset()
                probe.setAllow(true)
                let allowedDelete = await CoderAndScreenTools.runShell(command: "rm -rf important", cwd: safetyProject.path, timeoutSeconds: 5, baseDirectory: safetyProject.path, confirm: { await probe.confirm($0) })
                precondition(allowedDelete.event.succeeded && probe.prompts.count == 1 && probe.prompts[0].reason.contains("recursively deletes"))
                precondition(!FileManager.default.fileExists(atPath: importantDir.path))

                probe.reset()
                probe.setAllow(false)
                let buildCleanup = await CoderAndScreenTools.runShell(command: "rm -rf .build", cwd: safetyProject.path, timeoutSeconds: 5, baseDirectory: safetyProject.path, confirm: { await probe.confirm($0) })
                precondition(buildCleanup.event.succeeded && probe.prompts.isEmpty)
                precondition(!FileManager.default.fileExists(atPath: safetyProject.appendingPathComponent(".build").path))

                let tempChild = FileManager.default.temporaryDirectory.appendingPathComponent("nb-safety-temp-\(UUID().uuidString.prefix(8))")
                try FileManager.default.createDirectory(at: tempChild, withIntermediateDirectories: true)
                probe.reset()
                let tempCleanup = await CoderAndScreenTools.runShell(command: "rm -rf \(tempChild.path)", cwd: safetyProject.path, timeoutSeconds: 5, baseDirectory: safetyProject.path, confirm: { await probe.confirm($0) })
                precondition(tempCleanup.event.succeeded && probe.prompts.isEmpty)
                precondition(!FileManager.default.fileExists(atPath: tempChild.path))

                let agentDir = safetyProject.appendingPathComponent("agent-dir")
                try FileManager.default.createDirectory(at: agentDir, withIntermediateDirectories: true)
                let deniedTool = await AgentTools.execute(ParsedToolCall(id: "safe_deny", name: "run_shell", arguments: ["command": "rm -rf agent-dir"]), persona: .coder, workingDirectory: safetyProject.path)
                precondition(!deniedTool.event.succeeded && deniedTool.output.contains("Confirmation required"))
                precondition(FileManager.default.fileExists(atPath: agentDir.path))
                probe.reset()
                probe.setAllow(true)
                let allowedTool = await AgentTools.execute(ParsedToolCall(id: "safe_allow", name: "run_shell", arguments: ["command": "rm -rf agent-dir"]), persona: .coder, workingDirectory: safetyProject.path, onShellConfirmation: { await probe.confirm($0) })
                precondition(allowedTool.event.succeeded && probe.prompts.count == 1)
                precondition(!FileManager.default.fileExists(atPath: agentDir.path))

                probe.reset()
                probe.setAllow(false)
                let systemDenied = await CoderAndScreenTools.runShell(command: "echo nope > /etc/notchbuddy-safety-test", cwd: safetyProject.path, timeoutSeconds: 5, baseDirectory: safetyProject.path, confirm: { await probe.confirm($0) })
                precondition(!systemDenied.event.succeeded && probe.prompts.count == 1 && probe.prompts[0].reason.contains("system file"))
                precondition(!FileManager.default.fileExists(atPath: "/etc/notchbuddy-safety-test"))

                probe.reset()
                let sudoDenied = await CoderAndScreenTools.runShell(command: "sudo -n true", cwd: safetyProject.path, timeoutSeconds: 5, baseDirectory: safetyProject.path, confirm: { await probe.confirm($0) })
                precondition(!sudoDenied.event.succeeded && probe.prompts.first?.reason.contains("sudo") == true)

                probe.reset()
                let rootDenied = await CoderAndScreenTools.runShell(command: "rm -rf /", cwd: safetyProject.path, timeoutSeconds: 5, baseDirectory: safetyProject.path, confirm: { await probe.confirm($0) })
                precondition(!rootDenied.event.succeeded && rootDenied.output.contains("Refused") && probe.prompts.isEmpty)

                let root = safetyProject.path
                let home = FileManager.default.homeDirectoryForCurrentUser.path
                let destructive: [(String, String)] = [
                    ("rm -rf .", "project folder"),
                    ("rm -rf \(root)", "project folder"),
                    ("rm -rf src/important", "recursively deletes"),
                    ("git reset --hard HEAD~1", "git reset --hard"),
                    ("git clean -fd", "git clean"),
                    ("git checkout -- .", "git checkout"),
                    ("git restore .", "git restore"),
                    ("git push --force origin main", "git push --force"),
                    ("git branch -D old-branch", "git branch -D"),
                    ("git stash drop", "git stash"),
                    ("echo hi > /etc/hosts", "system"),
                    ("echo hi > /dev/sda", "system"),
                    ("mv /etc/hosts backup", "moves system file"),
                    ("dd if=/dev/zero of=/dev/disk9", "system"),
                    ("cd /etc && touch hosts", "system"),
                    ("sudo echo hi", "sudo"),
                    ("sh -c 'git reset --hard'", "git reset --hard"),
                    ("cd ~ && rm -rf Documents", "recursively deletes"),
                    ("find . -delete", "project folder"),
                    ("mv . /tmp/moved", "moves the project folder"),
                    ("echo $(rm -rf .)", "project folder")
                ]
                for (cmd, needle) in destructive {
                    let reason = ShellSafetyPolicy.destructiveReason(command: cmd, cwd: root, projectRoot: root, home: home)
                    precondition(reason?.lowercased().contains(needle.lowercased()) == true, "Expected destructive reason for \(cmd), got \(reason ?? "nil")")
                }
                let safeCommands: [String] = [
                    "swift build", "swift test", "xcodebuild -scheme App build test", "./build_app.sh",
                    "npm test", "pytest -q", "go test ./...", "cargo test",
                    "git status", "git diff", "git add .", "git commit -m \"update\"", "git restore --staged file.txt",
                    "git checkout main", "git switch -c feature", "git branch -d old-branch", "git reset --soft HEAD~1",
                    "cp /etc/hosts ./hosts-copy", "git clean -nfd", "git push origin main",
                    "rm -rf .build", "rm -rf node_modules", "rm -rf dist", "rm -rf /tmp/notchbuddy-clean", "rm -f scratch.txt",
                    "mkdir -p build && echo ok > build/out.txt", "sed -i '' 's/a/b/' Sources/App.swift",
                    "python3 add.py 2>/dev/null", "swift test > /dev/null 2>&1", "pytest -q 2>/dev/stderr",
                    "find .build -name '*.o' -delete"
                ]
                for cmd in safeCommands {
                    let reason = ShellSafetyPolicy.destructiveReason(command: cmd, cwd: root, projectRoot: root, home: home)
                    precondition(reason == nil, "Normal command should not need confirmation: \(cmd) -> \(reason ?? "nil")")
                }

                let confirmationChat = AIChatController()
                let confirmationSession = confirmationChat.activeSessionID
                var resolvedAllow: Bool?
                let pendingTask = Task { @MainActor in
                    resolvedAllow = await confirmationChat.requestShellConfirmation(ShellSafetyPrompt(command: "rm -rf tmp", reason: "test reason", directory: root), sessionID: confirmationSession)
                }
                for _ in 0..<100 where confirmationChat.pendingShellConfirmation == nil { await Task.yield() }
                precondition(confirmationChat.pendingShellConfirmation?.sessionID == confirmationSession)
                precondition(confirmationChat.pendingShellConfirmation?.prompt.reason == "test reason")
                confirmationChat.resolveShellConfirmation(true)
                await pendingTask.value
                precondition(resolvedAllow == true && confirmationChat.pendingShellConfirmation == nil)

                var resolvedCancel: Bool?
                let cancelTask = Task { @MainActor in
                    resolvedCancel = await confirmationChat.requestShellConfirmation(ShellSafetyPrompt(command: "rm -rf tmp", reason: "cancel reason", directory: root), sessionID: confirmationSession)
                }
                for _ in 0..<100 where confirmationChat.pendingShellConfirmation == nil { await Task.yield() }
                confirmationChat.cancel(sessionID: confirmationSession)
                await cancelTask.value
                precondition(resolvedCancel == false && confirmationChat.pendingShellConfirmation == nil)
                // A model retry of the same command in the same turn must be declined without a second card.
                let retryCanceled = await confirmationChat.requestShellConfirmation(
                    ShellSafetyPrompt(command: "rm -rf tmp", reason: "cancel reason", directory: root),
                    sessionID: confirmationSession
                )
                precondition(retryCanceled == false && confirmationChat.pendingShellConfirmation == nil,
                             "Canceled destructive command must stay declined for the rest of the turn")

                safetyDone = true
            }
            let safetyDeadline = Date().addingTimeInterval(30)
            while !safetyDone && Date() < safetyDeadline { RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01)) }
            precondition(safetyDone, "Shell safety checks timed out")
            print("PASS: Coder shell safety — destructive project delete, Git reset/clean/force push, system writes, sudo and shell substitution require confirmation; cancel/allow/rollback paths work; builds, tests, and build-cache cleanup run without prompts")

            // v2.3.3 organizer and app tools: built-in fallback stores, persistence, updates, deletion,
            // same date/time fields for reminders and calendar, app safety, and assistant-mode routing.
            let organizerDir = FileManager.default.temporaryDirectory.appendingPathComponent("nb-organizer-\(UUID())")
            try? FileManager.default.createDirectory(at: organizerDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: organizerDir) }
            let reminderFile = organizerDir.appendingPathComponent("built-in-reminders.json")
            let calendarFile = organizerDir.appendingPathComponent("built-in-calendar.json")
            var organizerDone = false
            Task { @MainActor in
                let saved24Hour = UserDefaults.standard.object(forKey: "nb.calendarUse24Hour")
                UserDefaults.standard.set(false, forKey: "nb.calendarUse24Hour")
                defer {
                    if let saved24Hour { UserDefaults.standard.set(saved24Hour, forKey: "nb.calendarUse24Hour") }
                    else { UserDefaults.standard.removeObject(forKey: "nb.calendarUse24Hour") }
                }
                // Reminders: Apple fallback to built-in; create, list, update, complete, reopen, reload, delete.
                let reminders = RemindersController(useBuiltInOnly: true, builtInFileURL: reminderFile)
                precondition(reminders.usingBuiltIn && !reminders.isAuthorized)
                let remCreate = await reminders.handleTool(arguments: [
                    "action": "create", "title": "Water plants", "date": "tomorrow", "time": "9:30 AM",
                    "notes": "Balcony and desk", "priority": "high", "list": "Home"
                ], now: fixedNow)
                precondition(remCreate.event.succeeded && remCreate.event.toolName == "manage_reminders" && remCreate.output.contains("built-in") && remCreate.output.contains("Verified receipt"))
                precondition(reminders.incompleteCount == 1 && reminders.reminders[0].title == "Water plants" && reminders.reminders[0].dueDate != nil && reminders.reminders[0].priority == 1)
                let remList = await reminders.handleTool(arguments: ["action": "list"], now: fixedNow)
                precondition(remList.event.succeeded && remList.output.contains("Water plants") && remList.output.contains("9:30 AM"))
                let remUpdate = await reminders.handleTool(arguments: [
                    "action": "update", "match": "Water plants", "new_title": "Water all plants", "date": "2026-12-20", "time": "18:00",
                    "notes": "All rooms", "priority": "low", "list": "Home"
                ], now: fixedNow)
                precondition(remUpdate.event.succeeded && remUpdate.output.contains("Verified receipt") && reminders.reminders[0].title == "Water all plants")
                precondition(reminders.reminders[0].priority == 9 && reminders.reminders[0].listName == "Home")
                precondition(Calendar.current.component(.hour, from: reminders.reminders[0].dueDate!) == 18)
                let remComplete = await reminders.handleTool(arguments: ["action": "complete", "match": "Water all plants"], now: fixedNow)
                precondition(remComplete.event.succeeded && reminders.incompleteCount == 0)
                let remReopen = await reminders.handleTool(arguments: ["action": "uncomplete", "match": "Water all plants"], now: fixedNow)
                precondition(remReopen.event.succeeded && reminders.incompleteCount == 1)
                let remReloaded = RemindersController(useBuiltInOnly: true, builtInFileURL: reminderFile)
                precondition(remReloaded.incompleteCount == 1 && remReloaded.reminders[0].title == "Water all plants" && remReloaded.reminders[0].priority == 9)
                let remSecond = await reminders.handleTool(arguments: ["action": "create", "title": "Call dentist", "date": "2026-12-19", "time": "10:00", "priority": "medium"], now: fixedNow)
                precondition(remSecond.event.succeeded && reminders.incompleteCount == 2)
                let remDelete = await reminders.handleTool(arguments: ["action": "delete", "match": "Call dentist"], now: fixedNow)
                precondition(remDelete.event.succeeded && remDelete.output.contains("Verified receipt") && reminders.incompleteCount == 1)
                let remMissing = await reminders.handleTool(arguments: ["action": "update", "match": "Does not exist", "title": "X"], now: fixedNow)
                precondition(!remMissing.event.succeeded)
                let remBadDate = await reminders.handleTool(arguments: ["action": "create", "title": "Bad date", "date": "someday maybe"], now: fixedNow)
                precondition(!remBadDate.event.succeeded && reminders.incompleteCount == 1)

                // Calendar: Apple fallback to built-in; create, list, update, reload, all-day, delete.
                let calendar = CalendarMeetingController(useBuiltInOnly: true, builtInFileURL: calendarFile)
                precondition(calendar.usingBuiltIn && !calendar.isAuthorized)
                let calCreate = calendar.handleTool(arguments: [
                    "action": "create", "title": "Dentist", "date": "2026-12-18", "time": "14:00", "duration_minutes": "45",
                    "location": "Downtown", "notes": "Bring insurance"
                ], now: fixedNow)
                precondition(calCreate.event.succeeded && calCreate.event.toolName == "manage_calendar" && calCreate.output.contains("built-in") && calCreate.output.contains("2:45 PM") && calCreate.output.contains("Verified receipt"))
                let calList = calendar.handleTool(arguments: ["action": "list"], now: fixedNow)
                precondition(calList.event.succeeded && calList.output.contains("Dentist") && calList.output.contains("Downtown") && calList.output.contains("2:00 PM") && calList.output.contains("2:45 PM"))
                let calUpdate = calendar.handleTool(arguments: [
                    "action": "update", "match": "Dentist", "new_title": "Dentist visit", "date": "2026-12-19", "time": "15:30",
                    "end_time": "16:15", "location": "Downtown Clinic", "notes": "Bring card"
                ], now: fixedNow)
                precondition(calUpdate.event.succeeded && calUpdate.output.contains("Verified receipt"))
                let calReloaded = CalendarMeetingController(useBuiltInOnly: true, builtInFileURL: calendarFile)
                let calListAfter = calReloaded.handleTool(arguments: ["action": "list"], now: fixedNow)
                precondition(calListAfter.output.contains("Dentist visit") && calListAfter.output.contains("3:30 PM") && calListAfter.output.contains("4:15 PM"))
                precondition(calListAfter.output.contains("Downtown Clinic") && calListAfter.output.contains("Bring card"))
                let calAllDay = calendar.handleTool(arguments: ["action": "create", "title": "Holiday", "date": "2026-12-25", "all_day": "true"], now: fixedNow)
                precondition(calAllDay.event.succeeded && calAllDay.output.contains("All day"))
                let calListAll = calendar.handleTool(arguments: ["action": "list"], now: fixedNow)
                precondition(calListAll.output.contains("Holiday") && calListAll.output.contains("Dentist visit"))
                let calQuery = calendar.handleTool(arguments: ["action": "query", "query": "Dentist"], now: fixedNow)
                precondition(calQuery.event.succeeded && calQuery.output.contains("Dentist visit") && !calQuery.output.contains("Holiday"))
                let calListQuery = calendar.handleTool(arguments: ["action": "list", "match": "Holiday"], now: fixedNow)
                precondition(calListQuery.event.succeeded && calListQuery.output.contains("Holiday") && !calListQuery.output.contains("Dentist visit"))
                let calEndField = calendar.handleTool(arguments: ["action": "create", "title": "Call", "date": "2026-12-21", "time": "10:00", "end": "11:00"], now: fixedNow)
                precondition(calEndField.event.succeeded && calEndField.output.contains("11:00 AM"))
                let calDelete = calendar.handleTool(arguments: ["action": "delete", "match": "Dentist visit"], now: fixedNow)
                precondition(calDelete.event.succeeded && calDelete.output.contains("Verified receipt"))
                let calDeleteCall = calendar.handleTool(arguments: ["action": "delete", "match": "Call"], now: fixedNow)
                precondition(calDeleteCall.event.succeeded && calDeleteCall.output.contains("Verified receipt"))
                let calAfterDelete = calendar.handleTool(arguments: ["action": "list"], now: fixedNow)
                precondition(!calAfterDelete.output.contains("Dentist visit") && !calAfterDelete.output.contains("Call") && calAfterDelete.output.contains("Holiday"))
                let calMissing = calendar.handleTool(arguments: ["action": "update", "match": "No such event", "title": "X"], now: fixedNow)
                precondition(!calMissing.event.succeeded)

                // Silent storage failures: a write/read-back failure must fail the call and roll back memory.
                let failRemDir = organizerDir.appendingPathComponent("reminder-storage-is-a-directory")
                try FileManager.default.createDirectory(at: failRemDir, withIntermediateDirectories: true)
                let failingReminders = RemindersController(useBuiltInOnly: true, builtInFileURL: failRemDir)
                let remSilentCreate = await failingReminders.handleTool(arguments: ["action": "create", "title": "Silent failure"], now: fixedNow)
                precondition(!remSilentCreate.event.succeeded && failingReminders.incompleteCount == 0)
                let failCalDir = organizerDir.appendingPathComponent("calendar-storage-is-a-directory")
                try FileManager.default.createDirectory(at: failCalDir, withIntermediateDirectories: true)
                let failingCalendar = CalendarMeetingController(useBuiltInOnly: true, builtInFileURL: failCalDir)
                let calSilentCreate = failingCalendar.handleTool(arguments: ["action": "create", "title": "Silent failure", "date": "2026-12-18", "time": "10:00"], now: fixedNow)
                precondition(!calSilentCreate.event.succeeded)
                precondition(!failingCalendar.handleTool(arguments: ["action": "list"], now: fixedNow).output.contains("Silent failure"))

                let lockedRemFile = organizerDir.appendingPathComponent("locked-reminders.json")
                let lockedReminders = RemindersController(useBuiltInOnly: true, builtInFileURL: lockedRemFile)
                let lockedRemSeed = await lockedReminders.handleTool(arguments: ["action": "create", "title": "Sticky note"], now: fixedNow)
                precondition(lockedRemSeed.event.succeeded)
                try FileManager.default.removeItem(at: lockedRemFile)
                try FileManager.default.createDirectory(at: lockedRemFile, withIntermediateDirectories: true)
                let remLockedRename = await lockedReminders.handleTool(arguments: ["action": "update", "match": "Sticky note", "new_title": "Renamed note"], now: fixedNow)
                precondition(!remLockedRename.event.succeeded && lockedReminders.reminders.first?.title == "Sticky note")
                let remLockedDelete = await lockedReminders.handleTool(arguments: ["action": "delete", "match": "Sticky note"], now: fixedNow)
                precondition(!remLockedDelete.event.succeeded && lockedReminders.reminders.count == 1 && lockedReminders.reminders.first?.title == "Sticky note")

                let lockedCalFile = organizerDir.appendingPathComponent("locked-calendar.json")
                let lockedCalendar = CalendarMeetingController(useBuiltInOnly: true, builtInFileURL: lockedCalFile)
                let lockedCalSeed = lockedCalendar.handleTool(arguments: ["action": "create", "title": "Sticky event", "date": "2026-12-18", "time": "10:00"], now: fixedNow)
                precondition(lockedCalSeed.event.succeeded)
                try FileManager.default.removeItem(at: lockedCalFile)
                try FileManager.default.createDirectory(at: lockedCalFile, withIntermediateDirectories: true)
                let calLockedRename = lockedCalendar.handleTool(arguments: ["action": "update", "match": "Sticky event", "new_title": "Renamed event"], now: fixedNow)
                precondition(!calLockedRename.event.succeeded && lockedCalendar.handleTool(arguments: ["action": "list"], now: fixedNow).output.contains("Sticky event"))
                let calLockedDelete = lockedCalendar.handleTool(arguments: ["action": "delete", "match": "Sticky event"], now: fixedNow)
                precondition(!calLockedDelete.event.succeeded && lockedCalendar.handleTool(arguments: ["action": "list"], now: fixedNow).output.contains("Sticky event"))

                // App tool: list, safe errors, self-close refusal, name resolution. No app is launched or closed.
                let appList = await AgentTools.execute(ParsedToolCall(id: "app_1", name: "manage_app", arguments: ["action": "list"]), persona: .assistant)
                precondition(appList.event.succeeded && appList.output.contains("Running apps"))
                let appMissing = await AgentTools.execute(ParsedToolCall(id: "app_2", name: "manage_app", arguments: ["action": "open", "app": "DefinitelyNoSuchAppXYZ"]), persona: .assistant)
                precondition(!appMissing.event.succeeded && appMissing.output.contains("Could not find"))
                let appSelfClose = await AgentTools.execute(ParsedToolCall(id: "app_3", name: "manage_app", arguments: ["action": "close", "app": "NotchBuddy"]), persona: .assistant)
                precondition(!appSelfClose.event.succeeded && appSelfClose.output.contains("won't close NotchBuddy"))
                precondition(AppControlTools.canonicalTarget(for: "safari")?.bundleID == "com.apple.Safari")
                precondition(AppControlTools.canonicalTarget(for: "Safari.app")?.bundleID == "com.apple.Safari")
                precondition(AppControlTools.normalizedQuery("  Google Chrome.app ") == "google chrome")
                precondition(AppControlTools.isSelfTarget("NotchBuddy") && !AppControlTools.isSelfTarget("Safari"))

                // Optional live open/close check against a hidden temp app. Off by default because
                // LaunchServices can be slow to answer in a CLI test; run with NOTCHBUDDY_VERIFY_LIVE_APP=1.
                if ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY_LIVE_APP"] == "1" {
                    let testAppURL = organizerDir.appendingPathComponent("NotchBuddyToolTest.app")
                    let testMacOS = testAppURL.appendingPathComponent("Contents/MacOS")
                    try? FileManager.default.createDirectory(at: testMacOS, withIntermediateDirectories: true)
                    let testPlist = """
                    <?xml version="1.0" encoding="UTF-8"?>
                    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
                    <plist version="1.0"><dict>
                    <key>CFBundleExecutable</key><string>NotchBuddyToolTest</string>
                    <key>CFBundleIdentifier</key><string>local.notchbuddy.tooltest</string>
                    <key>CFBundleName</key><string>NotchBuddyToolTest</string>
                    <key>CFBundlePackageType</key><string>APPL</string>
                    <key>LSUIElement</key><true/>
                    </dict></plist>
                    """
                    try? testPlist.write(to: testAppURL.appendingPathComponent("Contents/Info.plist"), atomically: true, encoding: .utf8)
                    let testExec = testMacOS.appendingPathComponent("NotchBuddyToolTest")
                    try? "#!/bin/sh\nsleep 30\n".write(to: testExec, atomically: true, encoding: .utf8)
                    try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: testExec.path)
                    let appOpened = await AppControlTools.handle(arguments: ["action": "open", "app": testAppURL.path])
                    precondition(appOpened.event.succeeded && appOpened.output.contains("Opened"))
                    let appClosed = await AppControlTools.handle(arguments: ["action": "close", "app": testAppURL.path, "force": "true"])
                    precondition(appClosed.event.succeeded, "Temporary test app did not close: \(appClosed.output)")
                }

                // Harness routing for assistant mode: manage_reminders/calendar reach the connected callback.
                let routedReminder = await AgentTools.execute(ParsedToolCall(id: "routed_1", name: "manage_reminders", arguments: ["action": "list"]), persona: .assistant, onConnectedTool: { name, _ in
                    ToolExecutionResult(output: "routed:\(name)", event: ToolEvent(toolName: name, summary: "routed", succeeded: true))
                })
                precondition(routedReminder.output == "routed:manage_reminders")
                let routedCalendar = await AgentTools.execute(ParsedToolCall(id: "routed_2", name: "manage_calendar", arguments: ["action": "list"]), persona: .assistant, onConnectedTool: { name, _ in
                    ToolExecutionResult(output: "routed:\(name)", event: ToolEvent(toolName: name, summary: "routed", succeeded: true))
                })
                precondition(routedCalendar.output == "routed:manage_calendar")
                organizerDone = true
            }
            let organizerDeadline = Date().addingTimeInterval(30)
            while !organizerDone && Date() < organizerDeadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
            precondition(organizerDone, "Organizer/app tool checks timed out")
            print("PASS: Assistant rename and organizer/app tools — built-in reminders + calendar fallback CRUD/persistence, verified read-back receipts, silent failure rollback, shared date/time fields, app open/close guards, assistant routing")

            // Memory, proactive helpers, command palette, spoken text, and new help content
            let memSuite = "nb.verify.memory.\(UUID().uuidString)"
            let memDefaults = UserDefaults(suiteName: memSuite)!
            defer { memDefaults.removePersistentDomain(forName: memSuite) }
            let memory = BuddyMemoryStore(defaults: memDefaults)
            precondition(memory.facts.isEmpty && memory.promptSection.isEmpty)
            let remembered = memory.remember("I prefer short answers")
            precondition(remembered.ok && memory.facts == ["I prefer short answers"])
            precondition(memory.remember("  i   prefer SHORT answers ").ok && memory.facts.count == 1)
            precondition(memory.remember("My dog is named Mochi").ok && memory.facts.count == 2)
            precondition(memory.promptSection.contains("My dog is named Mochi"))
            let reloaded = BuddyMemoryStore(defaults: memDefaults)
            precondition(reloaded.facts.count == 2)
            precondition(memory.forget("mochi").ok && memory.facts.count == 1)
            precondition(!memory.forget("nothing matches this").ok)
            precondition(memory.remember(String(repeating: "a", count: 400)).ok && memory.facts.last!.count <= BuddyMemoryStore.maxLength + 1)
            memory.clear()
            precondition(memory.facts.isEmpty)

            let now = Date()
            precondition(ProactivePlanner.meetingTrigger(title: "Standup", start: now.addingTimeInterval(5 * 60), joinURL: nil, now: now, enabled: true) == .meetingSoon(title: "Standup", minutes: 5, joinURL: nil))
            precondition(ProactivePlanner.meetingTrigger(title: "Later", start: now.addingTimeInterval(60 * 60), joinURL: nil, now: now, enabled: true) == nil)
            precondition(ProactivePlanner.meetingTrigger(title: "Off", start: now.addingTimeInterval(60), joinURL: nil, now: now, enabled: false) == nil)
            precondition(ProactivePlanner.reminderTrigger(title: "Call", due: now.addingTimeInterval(-60), now: now, enabled: true) == .reminderDue(title: "Call"))
            precondition(ProactivePlanner.reminderTrigger(title: "Future", due: now.addingTimeInterval(120), now: now, enabled: true) == nil)
            precondition(ProactivePlanner.batteryTrigger(percent: 10, isPluggedIn: false, enabled: true) == .lowBattery(percent: 10))
            precondition(ProactivePlanner.batteryTrigger(percent: 10, isPluggedIn: true, enabled: true) == nil)
            precondition(ProactivePlanner.batteryTrigger(percent: 80, isPluggedIn: false, enabled: true) == nil)
            let notice = ProactivePlanner.notice(for: .meetingSoon(title: "Standup", minutes: 0, joinURL: nil))
            precondition(notice.title.contains("starting now") && notice.actionURL?.absoluteString.contains("calendar") == true)
            let proactive = ProactiveHelperController()
            var fired = 0
            proactive.onNotice = { _ in fired += 1 }
            proactive.fire(.lowBattery(percent: 10), key: "battery-low", now: now)
            proactive.fire(.lowBattery(percent: 10), key: "battery-low", now: now)
            precondition(fired == 1)
            proactive.reset(key: "battery-low")
            proactive.fire(.lowBattery(percent: 10), key: "battery-low", now: now)
            precondition(fired == 2)

            precondition(CommandPaletteCatalog.filter("").count >= 20)
            precondition(SettingsSection.general.rawValue == "General" && SettingsSection.general.icon == "gearshape")
            precondition(CommandPaletteCatalog.filter("update").contains { $0.action == .settings(.general) })
            precondition(CommandPaletteCatalog.filter("memory").contains { $0.action == .settings(.memory) })
            precondition(CommandPaletteCatalog.filter("snap").contains { $0.action == .insertChatCommand("/snap ") })
            precondition(CommandPaletteCatalog.filter("clipboard").contains { $0.action == .insertChatCommand("/clipboard") })
            precondition(CommandPaletteCatalog.filter("zzzznotfound").isEmpty)
            let paletteFirst = CommandPaletteCatalog.filter("mute").first
            precondition(paletteFirst?.title.lowercased().contains("mute") == true)
            precondition(BuddySkillLibrary.helpText().contains("Long-term memory") && BuddySkillLibrary.all.count >= 10)
            precondition(BuddyVoiceController.spokenText(from: "**Hello** `world`\n```swift\nlet x = 1\n```\nDone").contains("code block omitted"))
            precondition(!BuddyVoiceController.spokenText(from: "**Hello**").contains("*"))
            precondition(SlashCommands.all.contains { $0.name == "remind" } && SlashCommands.all.contains { $0.name == "snap" } && SlashCommands.all.contains { $0.name == "meeting" })
            precondition(HomeActionKind.allCases.contains(.resumeChat) && HomeActionKind.allCases.contains(.help))
            precondition(PromptBuilder.systemPrompt(persona: .assistant, tier: .large, isLocalOrCluster: false, currentDateString: "test").contains("remember_fact"))
            precondition(AgentTools.parseTextToolCalls(from: #"<tool_call>{"name":"remember_fact","arguments":{"fact":"I like tea"}}</tool_call>"#).first?.name == "remember_fact")
            print("PASS: memory store, proactive planner/cooldown, command palette filter, skills help, spoken reply text, new slash commands and Home actions")
            let coderTmp = FileManager.default.temporaryDirectory.appendingPathComponent("nb-coder-\(UUID())")
            defer { try? FileManager.default.removeItem(at: coderTmp) }
            let fileURL = coderTmp.appendingPathComponent("demo.swift")
            precondition(CoderAndScreenTools.writeFile(path: fileURL.path, content: "let x = 1\nlet y = 2\n").event.succeeded)
            precondition(CoderAndScreenTools.readFile(path: fileURL.path, startLine: 1, endLine: 2).output.contains("1: let x = 1"))
            precondition(CoderAndScreenTools.editFile(path: fileURL.path, oldText: "let y = 2", newText: "let y = 42").event.succeeded)
            precondition((try? String(contentsOf: fileURL, encoding: .utf8))?.contains("let y = 42") == true)
            precondition(BuddyPetColor.allCases.count >= 12 && BuddyPetKind.allCases.count == 8)
            // Retired styles map to replacements; saved choices that still exist are kept.
            precondition(BuddyPetKind.migrated("Unit-02") == .drake && BuddyPetKind.migrated("Shinji") == .owl)
            precondition(BuddyPetKind.allCases.allSatisfy { BuddyPetKind.migrated($0.rawValue) == $0 } && BuddyPetKind.migrated("") == .moon)
            var legacy = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(style)) as! [String: Any]
            for key in ["iconShape", "iconFeature", "iconFace", "pattern", "patternHex", "muzzle", "iconPattern", "customLayers"] { legacy.removeValue(forKey: key) }
            let restored = try! JSONDecoder().decode(CustomBuddyStyle.self, from: JSONSerialization.data(withJSONObject: legacy))
            precondition(restored.iconShape == restored.bodyShape && restored.iconFeature == restored.topFeature && restored.pattern == .none && restored.customLayers.isEmpty)
            for tier in [ModelSizeTier.small, .medium, .large] {
                let prompt = PromptBuilder.systemPrompt(persona: .assistant, tier: tier, isLocalOrCluster: true, currentDateString: "test", useXMLToolFallback: true)
                precondition(prompt.contains("icon_shape") && prompt.contains("icon_feature") && prompt.contains("icon_face"))
            }
            let tools = AgentTools.openAIToolsSchema.compactMap { $0["function"] as? [String: Any] }
            let schema = tools.first { $0["name"] as? String == "design_buddy_style" }!["parameters"] as! [String: Any]
            let required = schema["required"] as! [String]
            precondition(["icon_shape", "icon_feature", "icon_face"].allSatisfy(required.contains))
            let coffee = WingMetrics(notchWidth: 196, leftContent: 26, rightContent: 0)
            precondition(coffee.right == 12 && coffee.width == 267)
            precondition(coffee.left + 98 - coffee.width / 2 + coffee.offset == 0)
            let rightOnly = WingMetrics(notchWidth: 196, leftContent: 0, rightContent: 24)
            precondition(rightOnly.left == 12 && rightOnly.left + 98 - rightOnly.width / 2 + rightOnly.offset == 0)
            precondition(AudioController.youTubeThumbnail("https://www.youtube.com/watch?v=abcdefghijk") == "https://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg")
            precondition(AudioController.youTubeThumbnail("https://notyoutube.com/watch?v=abcdefghijk") == nil)
            precondition(AudioController.youTubeThumbnail("https://youtube.com/watch?v=../../bad") == nil)
            typealias E = AccessibilityMediaReader.Element
            let paused = [E(role: "AXGroup", title: "", detail: "", value: "", identifier: "Music.miniPlayer.contentView[isPlaying=false]"), E(role: "AXButton", title: "", detail: "Pause", value: "", identifier: "")]
            precondition(AccessibilityMediaReader.track(bundle: "com.apple.Music", elements: paused)?.isPlaying == false)
            let playing = [E(role: "AXGroup", title: "", detail: "", value: "", identifier: "Music.miniPlayer.contentView[isPlaying=true]")]
            precondition(AccessibilityMediaReader.track(bundle: "com.apple.Music", elements: playing)?.isPlaying == true)
            precondition(AccessibilityMediaReader.track(bundle: "com.apple.Safari", elements: [E(role: "AXWindow", title: "Video - YouTube", detail: "", value: "", identifier: "")]) == nil)
            precondition(AccessibilityMediaReader.track(bundle: "com.apple.Safari", elements: [E(role: "AXButton", title: "", detail: "Unmute this tab", value: "", identifier: "")]) == nil)
            let tab = E(role: "AXButton", title: "mute tab", detail: "volume high", value: "", identifier: "", containerTitle: "Video - YouTube")
            let indicator = E(role: "AXButton", title: "", detail: "Mute This Tab", value: "", identifier: "UnifiedField._audioIndicator")
            let youtube = AccessibilityMediaReader.track(bundle: "com.apple.Safari", elements: [indicator, tab])
            precondition(youtube?.title == "Video" && youtube?.isYouTube == true)
            print("PASS: Standard height with Buddy composer clearance, style + icon schema for all tiers, legacy style migration, native paused/playing state, idle/muted Safari, independent wing geometry and YouTube artwork URLs")
            return true
        }
        if args.contains("--verify-crew-transport") {
            var done = false
            Task { await verifyCrewTransport(); done = true }
            let deadline = Date().addingTimeInterval(15)
            while !done && Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
            precondition(done, "Crew transport fixture timed out")
            return true
        }
        if args.contains("--verify-routing") {
            setenv("NOTCHBUDDY_VERIFY", "1", 1)
            let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
            let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
            defer { UserDefaults.standard.setPersistentDomain(saved, forName: domain) }
            var done = false
            Task { await verifyRouting(); done = true }
            let deadline = Date().addingTimeInterval(15)
            while !done && Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
            precondition(done, "Asynchronous routing checks timed out")
            return true
        }
        if args.contains("--verify-audio") {
            let silentEngine = AudioTrackInfo(app: .system, title: "Audio playing", isPlaying: true, hasTrack: true)
            precondition(!PlaybackResolver.resolve(candidates: [], signal: false, generic: silentEngine).isPlaying)
            var music = AudioTrackInfo(app: .music, title: "Same song", isPlaying: false, hasTrack: true)
            let stale = AudioTrackInfo(app: .system, title: "Same song", isPlaying: true, hasTrack: true)
            precondition(!PlaybackResolver.resolve(candidates: [stale, music], signal: false, generic: silentEngine).isPlaying)
            music.isPlaying = true
            precondition(PlaybackResolver.resolve(candidates: [music], signal: false, generic: silentEngine).isPlaying)
            precondition(PlaybackResolver.resolve(candidates: [], signal: true, generic: silentEngine).isPlaying)
            let levels = AudioSignalState()
            levels.set(running: true, status: "Test")
            levels.record(peak: 0, at: 10_000)
            levels.record(peak: .nan, at: 10_000)
            precondition(!levels.snapshot(now: 10_000).hasSound)
            levels.record(peak: 0.1, at: 10_000)
            precondition(levels.snapshot(now: 500_010_000).hasSound)
            precondition(!levels.snapshot(now: 1_100_010_000).hasSound)
            levels.set(running: false, status: "Stopped")
            precondition(!levels.snapshot(now: 10_000).hasSound)
            print("PASS: silent engines, paused metadata, stale Now Playing veto, true playback, signal threshold and silence expiry")
            return true
        }
        if args.contains("--diagnose-permissions") {
            let defaults: UserDefaults? = Bundle.main.bundleIdentifier == "local.notchbuddy.app" ? .standard : UserDefaults(suiteName: "local.notchbuddy.app")
            guard let report = defaults?.dictionary(forKey: "nb.liveAccessibilityStatus"),
                  let pid = report["pid"] as? Int, kill(pid_t(pid), 0) == 0 else {
                print("No live app permission report. Open /Applications/NotchBuddy.app first.")
                return true
            }
            print("GUI app: \(report["path"] ?? "unknown"), PID \(pid)")
            let micTap = defaults?.bool(forKey: "nb.liveMicKeyTapActive") ?? false
            print("Accessibility: \(report["trusted"] ?? false); media-key tap: \(report["mediaKeyTap"] ?? false); mic-key tap: \(micTap)")
            return true
        }
        if let idx = args.firstIndex(of: "--import-lapis-key"), args.count > idx + 1 {
            let data = try! Data(contentsOf: URL(fileURLWithPath: args[idx + 1]))
            let json = try! JSONSerialization.jsonObject(with: data) as! [String: String]
            guard let key = json["lapis"], !key.isEmpty, CredentialStore.importKey(key, account: "Lapis") else { fatalError("Could not import the Lapis key") }
            print("Lapis account saved in NotchBuddy's Keychain.")
            return true
        }
        if args.contains("--diagnose-lapis") {
            let prefs = BuddyPreferences(), scanner = LocalModelScanner(), accounts = AccountController()
            var done = false
            Task {
                await accounts.refreshLapis(prefs: prefs, scanner: scanner)
                print(accounts.lapisStatus)
                for provider in [AIProviderKind.lapis, .lapisCrew] {
                    print("\(provider.rawValue): \(scanner.discoveredModels.filter { $0.source == provider.rawValue }.count) models")
                }
                for error in accounts.catalogErrors { print(error) }
                done = true
            }
            while !done { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)) }
            return true
        }
        if args.contains("--diagnose-audio") {
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
            let audio = AudioController()
            let until = Date().addingTimeInterval(5)
            while Date() < until { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)) }
            for (pid, bundle) in CoreAudioHelper.activeOutputProcesses() { print("Output: \(pid) \(bundle)") }
            print("Detected: playing=\(audio.track.isPlaying) title=\(audio.track.title) source=\(audio.track.artist)")
            if args.contains("--expect-idle") { precondition(!audio.track.isPlaying, "Silent output engine was incorrectly classified as playing") }
            audio.stop()
            return true
        }
        if let idx = args.firstIndex(of: "--verify-ui"), args.count > idx + 1 {
            setenv("NOTCHBUDDY_VERIFY", "1", 1)
            render(to: args[idx + 1])
            return true
        }
        if args.contains("--diagnose-agents") {
            diagnoseAgents()
            return true
        }
        if args.contains("--verify-core") {
            verifyCore()
            return true
        }
        if args.contains("--scan-models") {
            let scanner = LocalModelScanner()
            scanner.scan(customEndpoint: "", provider: .local)
            while scanner.isScanning { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)) }
            print(scanner.scanMessage)
            for model in scanner.discoveredModels { print("\(model.source): \(model.name) · \(model.filePath ?? model.chatEndpoint)") }
            for binary in scanner.serverBinaries { print("Runtime: \(binary)") }
            return true
        }
        if let idx = args.firstIndex(of: "--verify-local"), args.count > idx + 2 {
            var done = false
            let requestedContext = (args.count > idx + 3 ? Int(args[idx + 3]) : nil) ?? 32768
            Task {
                do {
                    let start = Date()
                    let endpoint = try await LocalModelRuntime.shared.prepare(path: args[idx + 1], serverPath: args[idx + 2], context: requestedContext)
                    print("Cold load: \(Date().timeIntervalSince(start))s")
                    let propsURL = URL(string: endpoint.replacingOccurrences(of: "/v1/chat/completions", with: "/props"))!
                    let (propsData, _) = try await URLSession.shared.data(from: propsURL)
                    let props = try JSONSerialization.jsonObject(with: propsData) as? [String: Any]
                    let defaults = props?["default_generation_settings"] as? [String: Any]
                    let reportedContext = (defaults?["n_ctx"] as? Int) ?? (props?["n_ctx"] as? Int)
                    print("Server context: \(reportedContext.map(String.init) ?? "not exposed") (requested \(requestedContext))")
                    precondition(reportedContext == requestedContext, "Local server context did not match requested \(requestedContext)")
                    for round in 1...2 {
                        var request = URLRequest(url: URL(string: endpoint)!)
                        request.httpMethod = "POST"; request.timeoutInterval = 180
                        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                        request.httpBody = try JSONSerialization.data(withJSONObject: ["model": URL(fileURLWithPath: args[idx + 1]).deletingPathExtension().lastPathComponent, "messages": [["role": "user", "content": "Explain why the sky looks blue in a few sentences."]], "stream": false, "max_tokens": 96, "temperature": 0, "chat_template_kwargs": ["enable_thinking": false]])
                        let (data, response) = try await URLSession.shared.data(for: request)
                        precondition((response as? HTTPURLResponse)?.statusCode == 200)
                        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
                        print("Round \(round): \(json?["timings"] ?? "no timings")")
                        let choices = json?["choices"] as? [[String: Any]]
                        print((choices?.first?["message"] as? [String: Any])?["content"] ?? "No answer")
                        if round == 1 {
                            LocalModelRuntime.shared.finish(idleSeconds: 300)
                            let resume = Date()
                            _ = try await LocalModelRuntime.shared.prepare(path: args[idx + 1], serverPath: args[idx + 2], context: requestedContext)
                            print("Warm resume: \(Date().timeIntervalSince(resume))s")
                        }
                    }
                    LocalModelRuntime.shared.finish(idleSeconds: 300)
                    LocalModelRuntime.shared.unload()
                    precondition(LocalModelRuntime.shared.activeModelPath.isEmpty)
                    print("PASS: model start, \(requestedContext) context configuration, generation, resume, unload")
                } catch { print("FAIL: \(error.localizedDescription)") }
                done = true
            }
            while !done { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)) }
            return true
        }
        if let idx = args.firstIndex(of: "--verify-chats"), args.count > idx + 1 {
            setenv("NOTCHBUDDY_VERIFY", "1", 1)
            let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
            let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
            defer { UserDefaults.standard.setPersistentDomain(saved, forName: domain) }
            let prefs = BuddyPreferences()
            prefs.switchProvider(.local); prefs.localModelPath = ""; prefs.aiEndpoint = args[idx + 1]; prefs.aiModel = "fixture"
            let controller = AIChatController()
            let first = controller.newChat()
            controller.send(prompt: "alpha context", using: prefs, in: first)
            let second = controller.newChat()
            controller.send(prompt: "beta context", using: prefs, in: second)
            let deadline = Date().addingTimeInterval(30)
            while controller.anySending && Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)) }
            precondition(controller.session(withID: first)?.messages.last?.text == "Reply to alpha context")
            precondition(controller.session(withID: second)?.messages.last?.text == "Reply to beta context")
            precondition(controller.activeSessionID == second)
            print("PASS: concurrent chat isolation and context switching")
            return true
        }
        return false
    }

    static func verifyCore() {
        setenv("NOTCHBUDDY_VERIFY", "1", 1)
        do {
            let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
            let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
            defer { UserDefaults.standard.setPersistentDomain(saved, forName: domain) }
            let pageKeys = [
                "nb.audioShowArtwork", "nb.audioArtworkSize", "nb.audioShowEqualizer", "nb.audioShowTimeline",
                "nb.audioUseArtworkTint", "nb.audioShowOutputSwitcher", "nb.audioShowInputSwitcher",
                "nb.audioShowVolumeSlider", "nb.audioShowPlaybackControls", "nb.audioShowMuteButtons",
                "nb.calendarShowEvents", "nb.calendarShowReminders", "nb.calendarShowJoinButtons",
                "nb.calendarUse24Hour", "nb.calendarIncludeOngoing", "nb.calendarLookAheadHours",
                "nb.calendarDenseRows", "nb.calendarShowReminderDue", "nb.remindersFetchLimit",
                "nb.clipboardCaptureEnabled", "nb.clipboardMaxEntries", "nb.clipboardShowText",
                "nb.clipboardShowImages", "nb.clipboardColumns", "nb.clipboardCompactTiles",
                "nb.filesDefaultPane", "nb.filesShowCache", "nb.filesShowAirDrop", "nb.filesCompactCards",
                "nb.moreScratchFontSize", "nb.moreScratchMonospaced", "nb.moreTimerPresets", "nb.moreShowMirrorOnOpen"
            ]
            for key in pageKeys { UserDefaults.standard.removeObject(forKey: key) }
            let fresh = BuddyPreferences()
            precondition(fresh.audioShowArtwork && fresh.audioArtworkSize == .medium && fresh.audioShowEqualizer
                && fresh.audioShowTimeline && fresh.audioUseArtworkTint && fresh.audioShowOutputSwitcher
                && fresh.audioShowInputSwitcher && fresh.audioShowVolumeSlider && fresh.audioShowPlaybackControls
                && fresh.audioShowMuteButtons)
            precondition(fresh.calendarShowEvents && fresh.calendarShowReminders && fresh.calendarShowJoinButtons
                && !fresh.calendarUse24Hour && fresh.calendarIncludeOngoing && fresh.calendarLookAheadHours == 14
                && !fresh.calendarDenseRows && fresh.calendarShowReminderDue && fresh.remindersFetchLimit == 40)
            precondition(fresh.clipboardMaxEntries == 36 && fresh.clipboardShowText && fresh.clipboardShowImages
                && fresh.clipboardColumns == 2 && !fresh.clipboardCompactTiles)
            precondition(fresh.filesDefaultPane == .folders && fresh.filesShowCache && fresh.filesShowAirDrop && !fresh.filesCompactCards)
            precondition(fresh.moreScratchFontSize == 12 && !fresh.moreScratchMonospaced
                && fresh.moreTimerPresets == [5, 15, 25] && !fresh.moreShowMirrorOnOpen)

            fresh.audioShowArtwork = false
            fresh.audioArtworkSize = .large
            fresh.audioShowPlaybackControls = false
            fresh.calendarUse24Hour = true
            fresh.calendarLookAheadHours = 8
            fresh.calendarDenseRows = true
            fresh.remindersFetchLimit = 20
            fresh.clipboardColumns = 3
            fresh.clipboardMaxEntries = 72
            fresh.clipboardCompactTiles = true
            fresh.filesDefaultPane = .actions
            fresh.filesShowCache = false
            fresh.moreScratchFontSize = 15
            fresh.moreScratchMonospaced = true
            fresh.setMoreTimerPreset(at: 1, minutes: 45)
            fresh.moreShowMirrorOnOpen = true
            let reloaded = BuddyPreferences()
            precondition(!reloaded.audioShowArtwork && reloaded.audioArtworkSize == .large && !reloaded.audioShowPlaybackControls)
            precondition(reloaded.calendarUse24Hour && reloaded.calendarLookAheadHours == 8 && reloaded.calendarDenseRows && reloaded.remindersFetchLimit == 20)
            precondition(reloaded.clipboardColumns == 3 && reloaded.clipboardMaxEntries == 72 && reloaded.clipboardCompactTiles)
            precondition(reloaded.filesDefaultPane == .actions && !reloaded.filesShowCache)
            precondition(reloaded.moreScratchFontSize == 15 && reloaded.moreScratchMonospaced && reloaded.moreTimerPresets == [5, 45, 25] && reloaded.moreShowMirrorOnOpen)

            let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 14, minute: 5))!
            let meeting = UpcomingMeeting(id: "t", title: "T", startDate: start, endDate: start.addingTimeInterval(1800), calendarColorHex: "#FFFFFF", joinURL: nil, location: nil)
            UserDefaults.standard.set(true, forKey: "nb.calendarUse24Hour")
            precondition(meeting.formattedTimeRange().hasPrefix("14:05"))
            UserDefaults.standard.set(false, forKey: "nb.calendarUse24Hour")
            precondition(!meeting.formattedTimeRange().hasPrefix("14:05"))
            print("PASS: audio/calendar/clipboard/files/more settings defaults, persistence, reload and 24-hour time format")
        }
        precondition(LocalModelScanner.modelsURL(for: "https://lapis.im/api/crew/v1/chat/completions")?.path == "/api/crew/v1/models")
        precondition(LocalModelScanner.modelsURL(for: "https://proxy.example/custom/v1/chat/completions")?.path == "/custom/v1/models")
        let chat = AIChatController()
        let first = chat.newChat()
        chat.draft = "First draft"
        let second = chat.newChat()
        chat.draft = "Second draft"
        chat.selectChat(first)
        precondition(chat.draft == "First draft")
        chat.selectChat(second)
        precondition(chat.draft == "Second draft")
        let message = ChatMessage(role: .user, text: "persist me", attachmentName: nil, timestamp: Date())
        let decoded = try! JSONDecoder().decode(ChatMessage.self, from: JSONEncoder().encode(message))
        let zoomURL = CalendarMeetingController.extractMeetingURL(url: nil, location: "Room 4", notes: "Join at https://us02web.zoom.us/j/1234567890")
        precondition(zoomURL?.host?.contains("zoom.us") == true)
        let swatch = NSImage(size: NSSize(width: 24, height: 24), flipped: false) { r in
            NSColor(srgbRed: 0.12, green: 0.72, blue: 0.96, alpha: 1).setFill()
            r.fill()
            return true
        }
        precondition(AudioController.extractVibrantAccentColor(from: swatch) != nil)
        precondition(decoded == message)
        let defaultBrief = BuddyAutomation.defaultMorningBrief()
        precondition(defaultBrief.isBuiltInMorningBrief && defaultBrief.schedule == .daily(hour: 7, minute: 30, weekdaysOnly: false))
        precondition(defaultBrief.prompt == BuddyAutomation.morningBriefPrompt && !defaultBrief.speaksResult)
        precondition(defaultBrief.prompt.contains("weather") && defaultBrief.prompt.contains("due today"))
        // Automations saved before readAloud existed still decode, and an unedited built-in prompt upgrades.
        var legacyBrief = defaultBrief
        legacyBrief.prompt = BuddyAutomation.legacyMorningBriefPrompt
        legacyBrief.readAloud = nil
        let legacyJSON = String(data: try! JSONEncoder().encode([legacyBrief]), encoding: .utf8)!
        precondition(!legacyJSON.contains("readAloud"))
        let legacyDecoded = try! JSONDecoder().decode([BuddyAutomation].self, from: Data(legacyJSON.utf8))
        precondition(legacyDecoded[0].readAloud == nil && !legacyDecoded[0].speaksResult)
        var editedBrief = defaultBrief
        editedBrief.prompt = "My own brief prompt"
        let migratedBriefs = BuddyAutomationController.migrated(legacyDecoded + [editedBrief])
        precondition(migratedBriefs[0].prompt == BuddyAutomation.morningBriefPrompt)
        precondition(migratedBriefs[1].prompt == "My own brief prompt")
        // Weather: Open-Meteo parsing and the brief line.
        let geoFixture = Data(#"{"results":[{"name":"Portland","latitude":45.52,"longitude":-122.68,"country":"United States","country_code":"US","admin1":"Oregon"},{"name":"Portland","latitude":43.66,"longitude":-70.26,"country":"United States","country_code":"US","admin1":"Maine"}]}"#.utf8)
        precondition(WeatherService.parseGeocode(geoFixture, query: "Portland")?.latitude == 45.52)
        precondition(WeatherService.parseGeocode(geoFixture, query: "Portland, ME")?.latitude == 43.66)
        precondition(WeatherService.parseGeocode(geoFixture, query: "Portland, Maine")?.latitude == 43.66)
        precondition(WeatherService.parseGeocode(Data(#"{"generationtime_ms":0.5}"#.utf8), query: "Nowhere") == nil)
        let forecastFixture = Data(#"{"current":{"time":"2026-12-18T07:30","temperature_2m":3.4,"weather_code":3},"daily":{"time":["2026-12-18"],"weather_code":[61],"temperature_2m_max":[8.6],"temperature_2m_min":[1.2],"precipitation_probability_max":[70]}}"#.utf8)
        let weather = try! WeatherService.parseForecast(forecastFixture, place: "Portland", useFahrenheit: false)
        precondition(weather.conditions == "light rain" && weather.precipitationChance == 70)
        precondition(weather.briefLine == "Weather in Portland: light rain, 3°C now, high 9°C / low 1°C, 70% chance of rain or snow.")
        precondition((try? WeatherService.parseForecast(Data(#"{"daily":{"temperature_2m_max":[],"temperature_2m_min":[]}}"#.utf8), place: "X", useFahrenheit: true)) == nil)
        precondition(WeatherService.describe(weatherCode: 0) == "clear skies" && WeatherService.describe(weatherCode: 95) == "thunderstorms")
        print("PASS: Morning Brief — prompt upgrade, read-aloud setting, weather parsing")
        let mcpTool = MCPDiscoveredTool(serverID: UUID(), serverName: "Linear Workspace", name: "list-issues", description: "List issues", parametersJSON: "{}")
        precondition(mcpTool.buddyToolName == "mcp_linear_workspace_list_issues")
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("nb-discovery-\(UUID())")
        defer { try? FileManager.default.removeItem(at: temp) }
        let folder = temp.appendingPathComponent(".hidden/models/custom-llama")
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let model = folder.appendingPathComponent("Ornith-1.5-9B-Q4_K_M.gguf")
        try! Data(repeating: 0, count: 1_100_000).write(to: model)
        let alias = temp.appendingPathComponent("alias.gguf")
        try! FileManager.default.createSymbolicLink(at: alias, withDestinationURL: model)
        let inventory = ModelInventory.scan(roots: [temp])
        precondition(inventory.models.count == 1)
        precondition(inventory.models[0].filePath == model.path)
        precondition(BuddyPetKind.allCases.map(\.glyphName).count == Set(BuddyPetKind.allCases.map(\.glyphName)).count)
        print("PASS: custom endpoint paths, chat drafts, message persistence, hidden GGUF discovery, symlink deduplication, unique buddy icons")
        verifyAgentMonitor()
    }

    /// Regression tests for "Codex finished" firing while Codex was still working.
    static func verifyAgentMonitor() {
        let now = Date()
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func line(_ type: String, at t: Date, turn: String = "t1", extra: String = "") -> Substring {
            Substring("{\"timestamp\":\"\(iso.string(from: t))\",\"type\":\"event_msg\",\"payload\":{\"type\":\"\(type)\",\"turn_id\":\"\(turn)\"\(extra)}}")
        }
        let noise = Substring("{\"type\":\"response_item\",\"payload\":{\"type\":\"message\",\"text\":\"mentions task_complete and task_started in prose\"}}")

        // 1. Mid-turn is working, and never produces a finish event, no matter how quiet the log is.
        let started = CodingAgentMonitor.findCodexLifecycle(in: [line("task_started", at: now.addingTimeInterval(-300)), noise, noise])!
        precondition(started.kind == .started)
        var v = CodingAgentMonitor.evaluateCodex(lifecycle: started, goal: nil, project: "P", fileAge: 90, now: now)
        precondition(v.working && v.event == nil)
        // 2. A crashed/dead log (30+ min of silence) is not reported as working, and still not as finished.
        v = CodingAgentMonitor.evaluateCodex(lifecycle: started, goal: nil, project: "P", fileAge: 7200, now: now)
        precondition(!v.working && v.event == nil)
        // 3. A real task_complete (latest lifecycle wins over earlier ones) is a finish event with the true duration.
        let doneLines = [line("task_started", at: now.addingTimeInterval(-200)), line("task_complete", at: now.addingTimeInterval(-20), extra: ",\"duration_ms\":180000,\"last_agent_message\":\"All done\\nmore\""), noise]
        let done = CodingAgentMonitor.findCodexLifecycle(in: doneLines)!
        precondition(done.kind == .complete)
        v = CodingAgentMonitor.evaluateCodex(lifecycle: done, goal: nil, project: "P", fileAge: 20, now: now)
        precondition(!v.working && v.event?.outcome == .finished && v.event?.durationSeconds == 180 && v.event?.detail == "All done")
        // 4. A new turn starting after a completion supersedes it: working again, no event.
        let again = CodingAgentMonitor.findCodexLifecycle(in: doneLines + [line("task_started", at: now.addingTimeInterval(-5), turn: "t2")])!
        v = CodingAgentMonitor.evaluateCodex(lifecycle: again, goal: nil, project: "P", fileAge: 2, now: now)
        precondition(v.working && v.event == nil)
        // 5. THE BUG: a turn ends while a Codex goal is active. It is still working, not finished.
        let activeGoal = CodexGoal(goalID: "g", status: "active", updatedAt: now.addingTimeInterval(-60), timeUsedSeconds: 900)
        v = CodingAgentMonitor.evaluateCodex(lifecycle: done, goal: activeGoal, project: "P", fileAge: 20, now: now)
        precondition(v.working && v.event == nil)
        // 6. When that goal ends, we do announce it (once, keyed by goal+status).
        let doneGoal = CodexGoal(goalID: "g", status: "complete", updatedAt: now.addingTimeInterval(-15), timeUsedSeconds: 1200)
        v = CodingAgentMonitor.evaluateCodex(lifecycle: done, goal: doneGoal, project: "P", fileAge: 20, now: now)
        precondition(!v.working && v.event?.key == "goal-g-complete" && v.event?.outcome == .finished && v.event?.durationSeconds == 1200)
        let limited = CodexGoal(goalID: "g", status: "usage_limited", updatedAt: now.addingTimeInterval(-15), timeUsedSeconds: 50)
        v = CodingAgentMonitor.evaluateCodex(lifecycle: done, goal: limited, project: "P", fileAge: 20, now: now)
        precondition(v.event?.outcome == .stopped)
        // 7. An old finished goal must not hijack a later, ordinary turn.
        let oldGoal = CodexGoal(goalID: "old", status: "complete", updatedAt: now.addingTimeInterval(-86400), timeUsedSeconds: 5)
        v = CodingAgentMonitor.evaluateCodex(lifecycle: done, goal: oldGoal, project: "P", fileAge: 20, now: now)
        precondition(v.event?.key == "turn-t1")
        // 8. User interrupt is silent; an error completion is reported as stopped, not finished.
        let aborted = CodexLifecycle(kind: .aborted, turnID: "a", date: now.addingTimeInterval(-20), durationMs: 1000, error: nil, lastMessage: nil, abortReason: "interrupted")
        precondition(CodingAgentMonitor.evaluateCodex(lifecycle: aborted, goal: nil, project: "P", fileAge: 20, now: now).event == nil)
        let errored = CodexLifecycle(kind: .complete, turnID: "e", date: now.addingTimeInterval(-20), durationMs: 60000, error: "{'message': 'You\u{2019}ve hit your usage limit. Upgrade'}", lastMessage: nil, abortReason: nil)
        let ev = CodingAgentMonitor.evaluateCodex(lifecycle: errored, goal: nil, project: "P", fileAge: 20, now: now).event
        precondition(ev?.outcome == .stopped && ev?.detail?.contains("usage limit") == true)

        // 9. Claude Code: only end_turn finishes; tool calls and tool results are still working.
        func c(_ type: String, _ stop: String?, _ content: String, at t: Date) -> Substring {
            let sr = stop.map { "\"\($0)\"" } ?? "null"
            return Substring("{\"type\":\"\(type)\",\"timestamp\":\"\(iso.string(from: t))\",\"uuid\":\"u\(Int(t.timeIntervalSince1970))\",\"cwd\":\"/x/Proj\",\"message\":{\"stop_reason\":\(sr),\"content\":\(content)}}")
        }
        let prompt = c("user", nil, "\"do the thing\"", at: now.addingTimeInterval(-120))
        let toolUse = c("assistant", "tool_use", "[{\"type\":\"tool_use\",\"name\":\"Bash\"}]", at: now.addingTimeInterval(-100))
        let toolResult = c("user", nil, "[{\"type\":\"tool_result\",\"content\":\"ok\"}]", at: now.addingTimeInterval(-90))
        let end = c("assistant", "end_turn", "[{\"type\":\"text\",\"text\":\"Finished it\"}]", at: now.addingTimeInterval(-30))
        var cv = CodingAgentMonitor.evaluateClaude(lines: [prompt, toolUse], fileAge: 5, fallbackProject: "F")
        precondition(cv.working && cv.event == nil)
        cv = CodingAgentMonitor.evaluateClaude(lines: [prompt, toolUse, toolResult], fileAge: 5, fallbackProject: "F")
        precondition(cv.working && cv.event == nil)
        cv = CodingAgentMonitor.evaluateClaude(lines: [prompt, toolUse, toolResult, end], fileAge: 30, fallbackProject: "F")
        precondition(!cv.working && cv.event?.outcome == .finished && cv.event?.project == "Proj" && cv.event?.durationSeconds == 90 && cv.event?.detail == "Finished it")

        // 10. Estimated agents: a 40s pause never concludes anything; only 2 min of silence after a real run does.
        var est = QuietRunEstimator()
        let t0 = now
        precondition(est.update(active: true, now: t0) == .none)
        precondition(est.update(active: true, now: t0.addingTimeInterval(60)) == .none)
        precondition(est.update(active: false, now: t0.addingTimeInterval(100)) == .none && est.isWorking)
        precondition(est.update(active: true, now: t0.addingTimeInterval(110)) == .none)
        precondition(est.update(active: false, now: t0.addingTimeInterval(200)) == .none && est.isWorking)
        if case .quiet(let run) = est.update(active: false, now: t0.addingTimeInterval(240)) { precondition(run == 110) } else { preconditionFailure("expected quiet") }
        precondition(!est.isWorking)
        print("PASS: agent monitor — mid-turn/goal-continuation never reported as finished, exact finish/stop events, interrupts silent, estimator needs 2 min quiet")
    }

    /// `--diagnose-agents`: what NotchBuddy believes about each agent right now, from real files on this Mac.
    static func diagnoseAgents() {
        let now = Date()
        for r in CodingAgentMonitor.diagnose() {
            let last = r.lastActivity.map { "\(Int(now.timeIntervalSince($0)))s ago" } ?? "never"
            print("\(r.agent.rawValue): running=\(r.isAppRunning) working=\(r.working) detail=\(r.detail ?? "-") lastActivity=\(last) signal=\(r.agent.hasReliableFinishSignal ? "exact" : "estimated")")
            for e in r.events { print("   latest finish event: \(e.outcome) key=\(e.key) \(Int(now.timeIntervalSince(e.date)))s ago took=\(Int(e.durationSeconds))s project=\(e.project) detail=\(e.detail ?? "-")") }
        }
    }

    static func verifyCrewTransport() async {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nb-crew-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("requests.json")
        let journal = CrewRequestJournal(file: file)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CrewTransportFixture.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        for fixture in ["auto", "manual", "truncated", "done-only", "pending", "failed", "lost-id"] {
            do {
                let result = try await AIChatController.streamOpenAITurn(
                    url: URL(string: "https://lapis.im/api/crew/v1/chat/completions?fixture=\(fixture)")!,
                    model: fixture == "auto" ? "auto" : "specific-model", apiKey: "fixture-key",
                    messages: [["role": "user", "content": "Hello"]], includeTools: false,
                    temperature: 0, maxTokens: 128, session: session, journal: journal,
                    onThinking: {}, onVisibleText: { _ in })
                precondition(["auto", "manual"].contains(fixture), "Incomplete Crew response was accepted")
                precondition(result.rawContent == "OK")
            } catch {
                precondition(!["auto", "manual"].contains(fixture), "Valid Crew fixture failed: \(error)")
                precondition(error.localizedDescription.contains("req_") || error.localizedDescription.contains("HTTP"))
            }
        }
        let records = try! JSONDecoder().decode([CrewRequestJournal.Record].self, from: Data(contentsOf: file))
        precondition(records.count == 7 && records.filter { $0.state == "completed" }.count == 2)
        precondition(records.allSatisfy { !$0.key.isEmpty })
        let uncertain = records.filter { $0.requestID.isEmpty }
        precondition(uncertain.count == 1 && uncertain[0].state == "receipt_required")
        precondition(records.filter { $0.state == "interrupted" }.count == 2)
        // Reopening and adding preserves uncertain references across app launches.
        let reopened = CrewRequestJournal(file: file)
        try! await reopened.begin(key: "extra-reference", model: "auto")
        let restored = try! JSONDecoder().decode([CrewRequestJournal.Record].self, from: Data(contentsOf: file))
        precondition(restored.count == 8)
        let lt = "\u{003C}"
        let streamingCases: [(String, String)] = [
            ("Hello " + lt + "tool", "Hello"),
            ("Hello " + lt + "tool_call" + ">{\"name\":\"x\"}" + lt + "/tool_call" + "> Done", "Hello  Done"),
            ("A " + lt + " b", "A " + lt + " b"),
            (lt + "think" + ">secret" + lt + "/think" + ">Visible", "Visible"),
            (lt + "think" + ">still thinking", ""),
            ("Hi " + lt + "tool_call" + ">{\"name\":\"x\"}" + lt + "/tool_call" + "> " + lt + "think" + ">late", "Hi"),
            ("Hi " + lt + "think" + ">late " + lt + "tool_call" + ">{\"name\":\"x\"}", "Hi")
        ]
        for (raw, expected) in streamingCases {
            precondition(AgentTools.visibleStreamingText(from: raw) == expected, "Streaming visible text failed for \(raw)")
        }
        // Every partial prefix of a mixed thinking/tool stream must parse safely.
        for n in 0...streamingCases[6].0.count {
            _ = AgentTools.visibleStreamingText(from: String(streamingCases[6].0.prefix(n)))
        }

        // Context window: Local/Lapis bodies carry num_ctx; cloud OpenAI does not.
        let ctxConfig = URLSessionConfiguration.ephemeral
        ctxConfig.protocolClasses = [ContextWindowFixture.self]
        let ctxSession = URLSession(configuration: ctxConfig)
        defer { ctxSession.invalidateAndCancel() }
        let ctxCases: [(String, Int, Bool)] = [
            ("https://custom-lapis.example.test/v1/local/chat/completions?expect=8192", 8192, true),
            ("https://lapis.im/v1/local/chat/completions?expect=16384&stream=think", 16384, true),
            ("http://127.0.0.1:8080/v1/chat/completions?expect=32768", 32768, true),
            ("https://api.openai.example.test/v1/chat/completions?expect=none", 8192, false)
        ]
        for (urlString, tokens, applyContext) in ctxCases {
            let recorder = StreamChunkRecorder()
            let result: AIChatController.OpenAITurnResult
            do {
                result = try await AIChatController.streamOpenAITurn(
                    url: URL(string: urlString)!, model: "test", apiKey: "",
                    messages: [["role": "user", "content": "Hello"]], includeTools: false,
                    temperature: 0, maxTokens: 64, contextTokens: tokens, applyContextWindow: applyContext,
                    session: ctxSession, journal: journal,
                    onThinking: {}, onVisibleText: { await recorder.append($0) })
            } catch {
                preconditionFailure("Context window fixture failed: \(error)")
            }
            precondition(result.rawContent.hasPrefix("Hello") || result.rawContent == "OK")
            if urlString.contains("stream=think") {
                let visibleChunks = await recorder.all()
                precondition(visibleChunks.allSatisfy { !$0.contains("think") && !$0.contains("\u{003C}") })
            }
        }
        print("PASS: exact/Auto Crew request contracts, valid streams, truncated tool text, DONE without finish, pending/errors, durable recovery references, context window fields and mixed-tag stream safety")
    }

    static func verifyRouting() async {
        let prefs = BuddyPreferences()
        prefs.automaticBuddyRouting = true
        prefs.switchProvider(.local)
        prefs.aiModel = "my-local-model"
        prefs.aiEndpoint = "http://localhost:9000/v1/chat/completions"
        prefs.localModelPath = "/existing/model.gguf"
        let credentials = RoutingTestCredentials()
        let router = AutomaticBuddyRouter(keyReader: { credentials.key }, availability: { _ in true })
        router.updateConnection(online: true)
        await router.prepare(prefs: prefs)
        precondition(prefs.aiProvider == .lapisCrew && prefs.aiModel == "auto")
        router.updateConnection(online: false)
        await router.prepare(prefs: prefs)
        precondition(prefs.aiProvider == .local && prefs.aiModel == "my-local-model")
        precondition(prefs.aiEndpoint.contains(":9000") && prefs.localModelPath == "/existing/model.gguf")
        router.updateConnection(online: true)
        await router.prepare(prefs: prefs)
        precondition(prefs.aiProvider == .lapisCrew)
        credentials.key = ""
        await router.prepare(prefs: prefs)
        precondition(prefs.aiProvider == .local)
        router.stop()

        // Deferred checks exercise mutations while a real prepare call is suspended.
        credentials.key = "owner-key"
        let gate = RoutingAvailabilityGate()
        let deferred = AutomaticBuddyRouter(keyReader: { credentials.key }, availability: { await gate.check($0) })
        deferred.updateConnection(online: true)
        let offline = Task { await deferred.prepare(prefs: prefs) }
        await gate.waitForCalls(1)
        deferred.updateConnection(online: false)
        await gate.release(true)
        await offline.value
        precondition(prefs.aiProvider == .local)

        deferred.updateConnection(online: true)
        let manual = Task { await deferred.prepare(prefs: prefs) }
        await gate.waitForCalls(2)
        prefs.automaticBuddyRouting = false
        prefs.switchProvider(.anthropic)
        await gate.release(true)
        await manual.value
        precondition(prefs.aiProvider == .anthropic)

        prefs.automaticBuddyRouting = true
        deferred.updateConnection(online: true)
        let disconnected = Task { await deferred.prepare(prefs: prefs) }
        await gate.waitForCalls(3)
        credentials.key = ""
        await gate.release(true)
        await disconnected.value
        precondition(prefs.aiProvider == .local)

        credentials.key = "old-key"
        deferred.updateConnection(online: true)
        let old = Task { await deferred.prepare(prefs: prefs) }
        await gate.waitForCalls(4)
        credentials.key = "new-key"
        let fresh = Task { await deferred.prepare(prefs: prefs) }
        await gate.waitForCalls(5)
        await gate.release(true)
        await old.value; await fresh.value
        precondition(prefs.aiProvider == .lapisCrew)

        deferred.updateConnection(online: true)
        let cancelled = Task { await deferred.prepare(prefs: prefs) }
        await gate.waitForCalls(6)
        let surviving = Task { await deferred.prepare(prefs: prefs) }
        await Task.yield()
        cancelled.cancel()
        await gate.release(true)
        await cancelled.value; await surviving.value
        precondition(prefs.aiProvider == .lapisCrew)
        deferred.noteCrewFailure()
        await deferred.prepare(prefs: prefs)
        precondition(prefs.aiProvider == .local)
        deferred.stop()

        let unavailable = AutomaticBuddyRouter(keyReader: { credentials.key }, availability: { _ in false })
        unavailable.updateConnection(online: true)
        await unavailable.prepare(prefs: prefs)
        precondition(prefs.aiProvider == .local)
        unavailable.stop()
        print("PASS: online Crew, offline Local with saved model, reconnect, account removal/rotation, path/manual races, shared cancellation and unavailable service")
    }

    static func render(to path: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        let defaults = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        defer { UserDefaults.standard.setPersistentDomain(defaults, forName: domain) }
        let state = BuddyState()
        state.audio.stop()
        state.prefs.enableHUDs = false
        state.hud.enabled = false
        state.prefs.hasNamedBuddy = true
        state.prefs.buddyName = "Pip"
        state.prefs.aiProvider = .local
        state.prefs.aiModel = "Ornith-1.5-9B-Q4_K_M"
        state.isExpanded = true
        state.isPinned = true
        state.audio.track = AudioTrackInfo()
        let out = URL(fileURLWithPath: path, isDirectory: true)
        try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        func snapshot<V: View>(_ view: V, size: NSSize, name: String) {
            let hosting = NSHostingView(rootView: view.preferredColorScheme(.dark))
            hosting.frame = NSRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = hosting
            window.orderFront(nil)
            hosting.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
            if let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
                if let data = rep.representation(using: .png, properties: [:]) { try! data.write(to: out.appendingPathComponent(name)) }
            }
            window.orderOut(nil)
        }
        // NB_UI_ONLY=buddy: render just Home and the Buddy page (fast layout checks).
        if ProcessInfo.processInfo.environment["NB_UI_ONLY"] == "buddy" {
            state.aiChat.sessions = [ChatSession(title: "Weekend ideas")]
            state.aiChat.activeSessionID = state.aiChat.sessions[0].id
            state.aiChat.messages = [
                ChatMessage(role: .user, text: "My Coder chat keeps failing when I use a local model. Can you check what is wrong and fix it?", attachmentName: nil, timestamp: Date()),
                ChatMessage(role: .assistant, text: "I found the crash in the streaming parser. An unclosed thinking block built an invalid string range. I fixed the range check and added a prefix test so partial streams are safe.", attachmentName: nil, timestamp: Date()),
                ChatMessage(role: .user, text: "Great. Does the context size still change by mode?", attachmentName: nil, timestamp: Date()),
                ChatMessage(role: .assistant, text: "Yes. Assistant uses 8K to 32K, Concise uses 32K to 100K, and Coder uses 32K to 200K as effort rises.", attachmentName: nil, timestamp: Date())
            ]
            for preset in BuddyWidthPreset.allCases {
                state.prefs.widthPreset = preset
                state.selectedTab = .home
                snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "home-\(preset.rawValue).png")
                state.selectedTab = .buddy
                snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "buddy-chat-\(preset.rawValue).png")
                state.aiChat.persona = .coder
                snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "buddy-coder-\(preset.rawValue).png")
                state.aiChat.persona = .assistant
            }
            let pipCases: [(String, BuddyMood, PetExpression, CGVector)] = [
                ("Idle", .idle, .normal, .zero), ("Look right", .idle, .normal, CGVector(dx: 1, dy: 0.3)),
                ("Look down-left", .idle, .normal, CGVector(dx: -0.8, dy: -0.8)), ("Listening", .listening, .normal, .zero),
                ("Thinking", .thinking, .normal, .zero), ("Talking", .speaking, .normal, .zero),
                ("Happy", .happy, .normal, .zero), ("Wink", .idle, .wink, .zero),
                ("Surprised", .idle, .surprised, .zero), ("Dizzy", .idle, .dizzy, .zero),
                ("Yawn", .idle, .yawn, .zero), ("Asleep", .idle, .sleep, .zero)
            ]
            snapshot(
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(110)), count: 6), spacing: 10) {
                    ForEach(pipCases.indices, id: \.self) { i in
                        let c = pipCases[i]
                        VStack(spacing: 4) {
                            DefaultBuddyArtwork(kind: .orb, color: .purple, mood: c.1, blinking: false, time: 1.3, gaze: c.3, expression: c.2)
                                .frame(width: 90, height: 90)
                            Text(c.0).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                        }
                    }
                }
                .padding(14).background(.black),
                size: NSSize(width: 720, height: 250), name: "pip-expressions.png")
            let petMoods: [(BuddyMood, Double)] = [(.idle, 0.9), (.listening, 1.3), (.thinking, 1.7), (.searching, 2.1), (.speaking, 2.5), (.happy, 2.9)]
            snapshot(VStack(spacing: 6) {
                ForEach(BuddyPetKind.allCases) { kind in
                    HStack(spacing: 6) {
                        Text(kind.rawValue).font(.system(size: 11, weight: .bold)).foregroundStyle(.white).frame(width: 76, alignment: .leading)
                        ForEach(petMoods.indices, id: \.self) { i in
                            BuddyPetView(kind: kind, accessory: .none, color: .purple, mood: petMoods[i].0, size: 80, interactive: false, fixedTime: petMoods[i].1)
                        }
                    }
                }
            }.padding(14).background(.black), size: NSSize(width: 760, height: 900), name: "pets.png")
            return
        }
        for preset in BuddyWidthPreset.allCases {
            state.prefs.widthPreset = preset
            state.selectedTab = .home
            snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "home-\(preset.rawValue).png")
            for section in SettingsSection.allCases {
                state.settingsSection = section
                state.selectedTab = .settings
                snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "settings-\(section.rawValue)-\(preset.rawValue).png")
            }
        }
        state.aiChat.sessions = [ChatSession(title: "Weekend ideas")]
        state.aiChat.activeSessionID = state.aiChat.sessions[0].id
        state.prefs.widthPreset = .standard
        for tab in BuddyTab.allCases {
            state.selectedTab = tab
            snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "standard-page-\(tab.rawValue).png")
        }
        snapshot(HStack(spacing: 18) {
            ForEach(BuddyPetKind.allCases) { kind in
                VStack(spacing: 12) {
                    BuddyPetView(kind: kind, accessory: .none, color: kind == .drake ? BuddyPetColor.coral.resolvedColor(accent: .red) : .mint, mood: .idle, size: 84, interactive: false, fixedTime: 0.6)
                    HStack(spacing: 10) {
                        BuddyGlyph(name: kind.glyphName).frame(width: 14, height: 14)
                        BuddyGlyph(name: kind.glyphName).frame(width: 22, height: 22)
                    }
                    Text(kind.rawValue).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white)
                }
            }
        }.padding(22).background(.black), size: NSSize(width: 900, height: 220), name: "refined-avatars-icons.png")

        // Multi-mood showcase specifically for Unit-02 (with Asuka) & Mini Shinji
        let evaMoods: [(String, BuddyMood)] = [("Idle", .idle), ("Thinking", .thinking), ("Searching", .searching), ("Streaming", .speaking), ("Happy", .happy)]
        snapshot(VStack(alignment: .leading, spacing: 14) {
            ForEach([BuddyPetKind.drake, BuddyPetKind.owl]) { kind in
                HStack(spacing: 18) {
                    Text(kind.rawValue).font(.system(size: 13, weight: .bold)).foregroundStyle(.white).frame(width: 64, alignment: .leading)
                    ForEach(evaMoods, id: \.0) { label, mood in
                        VStack(spacing: 6) {
                            BuddyPetView(kind: kind, accessory: .none, color: kind == .drake ? BuddyPetColor.coral.resolvedColor(accent: .red) : BuddyPetColor.indigo.resolvedColor(accent: .blue), mood: mood, size: 78, interactive: false, fixedTime: 0.72)
                            Text(label).font(.system(size: 10)).foregroundStyle(.white.opacity(0.65))
                        }
                    }
                }
            }
        }.padding(22).background(.black), size: NSSize(width: 660, height: 290), name: "drake-owl-moods.png")
        let iconStyles = [
            CustomBuddyStyle.from(arguments: [
                "name": "Savanna Zebra",
                "body_shape": "long",
                "primary_hex": "#F8FAFC",
                "accent_hex": "#CBD5E1",
                "pattern": "zebra_stripes",
                "pattern_hex": "#121216",
                "top_feature": "mane",
                "side_feature": "tail",
                "muzzle": "snout",
                "eye_style": "round_bright",
                "motion": "bounce",
                "anim_speed": "lively",
                "aura": "glow",
                "icon_shape": "long",
                "icon_feature": "mane",
                "icon_pattern": "stripes",
                "icon_face": "snout"
            ]),
            CustomBuddyStyle.from(arguments: [
                "name": "Bamboo Panda",
                "body_shape": "round",
                "primary_hex": "#F8FAFC",
                "accent_hex": "#86EFAC",
                "pattern": "panda",
                "pattern_hex": "#141418",
                "top_feature": "bear_ears",
                "side_feature": "paws",
                "muzzle": "pup_nose",
                "eye_style": "kawaii",
                "motion": "wiggle",
                "anim_speed": "calm",
                "aura": "sparkles",
                "icon_shape": "round",
                "icon_feature": "bear_ears",
                "icon_pattern": "spots",
                "icon_face": "dots"
            ]),
            CustomBuddyStyle.from(arguments: [
                "name": "Snowy Owl",
                "body_shape": "pear",
                "primary_hex": "#E2E8F0",
                "accent_hex": "#FBBF24",
                "pattern": "belly",
                "pattern_hex": "#FFFFFF",
                "top_feature": "crest",
                "side_feature": "angel_wings",
                "muzzle": "beak",
                "eye_style": "round_bright",
                "motion": "float",
                "anim_speed": "calm",
                "aura": "sparkles",
                "icon_shape": "pear",
                "icon_feature": "crest",
                "icon_pattern": "none",
                "icon_face": "beak"
            ]),
            CustomBuddyStyle.from(arguments: [
                "name": "Tiger Cub",
                "body_shape": "squircle",
                "primary_hex": "#FB923C",
                "accent_hex": "#FEF08A",
                "pattern": "tiger_stripes",
                "pattern_hex": "#1C1410",
                "top_feature": "cat_ears",
                "side_feature": "whiskers",
                "muzzle": "cat_nose",
                "eye_style": "cat",
                "motion": "bounce",
                "anim_speed": "energetic",
                "aura": "embers",
                "icon_shape": "squircle",
                "icon_feature": "cat_ears",
                "icon_pattern": "stripes",
                "icon_face": "dots"
            ]),
            CustomBuddyStyle.from(arguments: [
                "name": "Royal Cat",
                "body_shape": "round",
                "primary_hex": "#A78BFA",
                "accent_hex": "#FDE047",
                "pattern": "bandana",
                "pattern_hex": "#EC4899",
                "top_feature": "crown",
                "side_feature": "cape",
                "muzzle": "cat_nose",
                "eye_style": "glasses",
                "motion": "float",
                "anim_speed": "lively",
                "aura": "sparkles",
                "icon_shape": "round",
                "icon_feature": "crown",
                "icon_pattern": "none",
                "icon_face": "dots",
                "custom_layers": "[{\"kind\":\"diamond\",\"x\":0,\"y\":0.32,\"w\":0.16,\"h\":0.12,\"hex\":\"#FDE047\",\"anim\":\"pulse\"}]"
            ])
        ]
        snapshot(HStack(spacing: 24) {
            ForEach(iconStyles) { style in
                VStack(spacing: 10) {
                    BuddyPetView(kind: .orb, accessory: .none, color: style.primaryColor, mood: .idle, customStyle: style, size: 78, interactive: false, fixedTime: 0.55)
                    HStack(spacing: 14) {
                        BuddyGlyph(name: "custom", customStyle: style).frame(width: 14, height: 14)
                        BuddyGlyph(name: "custom", customStyle: style).frame(width: 24, height: 24)
                    }
                    Text(style.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                }
            }
        }.padding(24).background(.black), size: NSSize(width: 720, height: 220), name: "custom-avatar-icons.png")
        state.selectedTab = .buddy
        state.aiChat.sessions = [ChatSession(title: "Weekend ideas"), ChatSession(title: "A different context")]
        state.aiChat.activeSessionID = state.aiChat.sessions[0].id
        state.aiChat.messages = [ChatMessage(role: .user, text: "Let's plan something for Saturday.", attachmentName: nil, timestamp: Date()), ChatMessage(role: .assistant, text: "How about a morning walk, then a relaxed afternoon at home?", attachmentName: nil, timestamp: Date())]
        snapshot(BuddyChatTabView(state: state).padding(18).background(.black), size: NSSize(width: 820, height: 520), name: "buddy-window.png")
        state.prefs.automaticBuddyRouting = true
        state.prefs.switchProvider(.lapisCrew)
        state.prefs.aiModel = "auto"
        state.buddyRouter.status = "Online · Crew chooses for speed and reliability"
        snapshot(BuddyChatTabView(state: state).padding(18).background(.black), size: NSSize(width: 820, height: 520), name: "buddy-crew-auto.png")
        state.settingsSection = .buddy
        state.selectedTab = .settings
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "settings-auto-crew.png")
        state.prefs.switchProvider(.local)
        state.buddyRouter.status = "Offline · Local Buddy"
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "settings-auto-local.png")
        state.selectedTab = .buddy

        state.aiChat.sessions[0].loadingStatus = "Waiting for Lapis to load the model…"
        state.aiChat.sessions[0].isSending = true
        for preset in BuddyWidthPreset.allCases {
            state.prefs.widthPreset = preset
            snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "buddy-loading-\(preset.rawValue).png")
        }
        state.prefs.widthPreset = .standard
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "buddy-loading.png")
        state.aiChat.sessions[0].isSending = false
        state.aiChat.sessions[0].loadingStatus = nil
        state.selectedTab = .home
        state.audio.track = AudioTrackInfo(app: .music, title: "Midnight City", artist: "M83", isPlaying: true, hasTrack: true, position: 84, duration: 243)
        for preset in BuddyWidthPreset.allCases {
            state.prefs.widthPreset = preset
            snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "home-music-split-\(preset.rawValue).png")
        }
        state.prefs.widthPreset = .standard
        state.audio.track = AudioTrackInfo(app: .browser, title: "A video playing in the background", artist: "YouTube · Safari", isPlaying: true, hasTrack: true)
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "home-audio.png")
        state.isExpanded = false
        state.isCaffeineActive = true
        state.audio.isMicMuted = true
        state.prefs.showTelemetry = false
        state.prefs.showWings = true
        state.audio.track = AudioTrackInfo()
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 100), name: "coffee-mic-wings.png")
        state.isCaffeineActive = false
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 100), name: "mic-muted-wing.png")
        state.audio.isMicMuted = false
        state.isCaffeineActive = true
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 100), name: "coffee-wing.png")
        state.audio.track = AudioTrackInfo(app: .browser, title: "A video playing", artist: "YouTube · Safari", isPlaying: true, hasTrack: true, sourceURLString: "https://www.youtube.com/watch?v=abcdefghijk")
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 100), name: "coffee-youtube-wings.png")
        state.isCaffeineActive = false
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 100), name: "youtube-wings.png")
        state.isExpanded = true
        state.selectedTab = .audio
        state.audio.track = AudioTrackInfo(app: .music, title: "Midnight City", artist: "M83", isPlaying: true, hasTrack: true, position: 84, duration: 243)
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "audio-page-Music.png")
        state.audio.track = AudioTrackInfo(app: .browser, title: "A video playing", artist: "YouTube · Safari", isPlaying: true, hasTrack: true, sourceURLString: "https://www.youtube.com/watch?v=abcdefghijk")
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "youtube-audio-page.png")
        snapshot(HStack(spacing: 16) { ForEach(BuddyPetKind.allCases) { BuddyGlyph(name: $0.glyphName, color: .white).frame(width: 28, height: 28) }; CoffeeWingIcon(animate: false).frame(width: 28, height: 28) }.padding(20).background(.black), size: NSSize(width: 440, height: 80), name: "icons.png")
        // v1.9.0 visual snapshots: animated Buddy left wing + live progress right wing + voice drop-down pill + Buddy attachment chip
        state.isExpanded = false
        state.isCaffeineActive = true
        state.audio.isMicMuted = true
        state.audio.track = AudioTrackInfo()
        state.prefs.showBuddyInLeftWing = true
        state.prefs.buddyPetKind = .drake
        state.aiChat.sessions[0].isSending = true
        state.aiChat.sessions[0].activeToolStatus = "Searching web…"
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 100), name: "buddy-wings-searching.png")
        state.isCaffeineActive = false
        state.audio.isMicMuted = false
        state.aiChat.sessions[0].activeToolStatus = nil
        state.aiChat.sessions[0].isStreamingText = true
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 100), name: "buddy-wings-replying.png")
        state.aiChat.sessions[0].isSending = false
        state.aiChat.sessions[0].isStreamingText = false
        state.aiChat.recentCompletionLabel = "Done"
        state.aiChat.recentCompletionSucceeded = true
        state.aiChat.recentHappyBurst = true
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 100), name: "buddy-wings-done.png")
        state.aiChat.recentCompletionLabel = nil
        state.aiChat.recentHappyBurst = false
        state.voice.phase = .listening
        state.voice.audioLevel = 0.72
        state.voice.liveTranscript = "Hey Buddy, summarize this PDF and check my calendar"
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 120), name: "voice-dropdown-listening.png")
        state.voice.phase = .idle
        state.isExpanded = true
        state.selectedTab = .buddy
        state.aiChat.pendingAttachment = ChatAttachment(name: "architecture.pdf +2", imagePNG: nil, textContent: "Sample PDF text")
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "buddy-tab-attachment-voice.png")
        state.aiChat.pendingAttachment = nil

        // v2.0.0 visual snapshots: Calendar Next-Up wing + Pre-Flight pill + Downloads pill + Notify pill + Selection Actions + Audio Glow & Mic Switcher
        let sampleMeeting = UpcomingMeeting(
            id: "verify-standup",
            title: "Engineering Standup",
            startDate: Date().addingTimeInterval(4 * 60),
            endDate: Date().addingTimeInterval(34 * 60),
            calendarColorHex: "#34C7FF",
            joinURL: URL(string: "https://us02web.zoom.us/j/1234567890"),
            location: "Zoom"
        )
        state.isExpanded = false
        state.calendar.imminentMeeting = sampleMeeting
        state.prefs.enableCalendarWing = true
        state.prefs.showBuddyInLeftWing = true
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 100), name: "v200-meeting-wing.png")

        state.calendar.showPreflightPill = true
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 140), name: "v200-meeting-preflight.png")
        state.calendar.showPreflightPill = false
        state.calendar.imminentMeeting = nil

        state.pills.activePill = .download(url: URL(fileURLWithPath: "/tmp/quarterly-report.pdf"), fileName: "quarterly-report.pdf", sizeText: "2.4 MB")
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 130), name: "v200-download-pill.png")

        state.pills.activePill = .customNotify(title: "Build Passed", subtitle: "0 errors · 42 tests green", icon: "checkmark.circle.fill", tintName: "green", actionURL: nil)
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 130), name: "v200-notify-pill.png")
        state.pills.activePill = nil

        state.selectionActions.sourceAppName = "Xcode"
        state.selectionActions.selectedText = "func computeLayout(width: CGFloat) -> CGFloat { return max(0, width - 24) }"
        state.selectionActions.isPresented = true
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()).background(Color(white: 0.14)), size: NSSize(width: 740, height: 260), name: "v200-selection-actions.png")
        state.selectionActions.isPresented = false

        state.isExpanded = true
        state.selectedTab = .audio
        let sampleArt = NSImage(size: NSSize(width: 120, height: 120), flipped: false) { r in
            NSGradient(colors: [NSColor(srgbRed: 0.14, green: 0.76, blue: 0.96, alpha: 1), NSColor(srgbRed: 0.45, green: 0.20, blue: 0.95, alpha: 1)])?.draw(in: r, angle: -45)
            return true
        }
        state.audio.applyArtwork(sampleArt)
        state.audio.track = AudioTrackInfo(app: .music, title: "Midnight City", artist: "M83", isPlaying: true, hasTrack: true, position: 84, duration: 243)
        state.audio.inputDevices = [AudioInputDevice(id: 1, name: "MacBook Pro Microphone", isDefault: true)]
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "v200-audio-glow-mic.png")

        // v2.1.0 High-resolution Buddy Artwork & Animation Contact Sheets
        let evaShinjiSheet = VStack(spacing: 16) {
            HStack(spacing: 18) {
                ForEach([(BuddyMood.idle, "Ember · Idle", 0.8), (.listening, "Ember · Listen", 1.2), (.searching, "Ember · Search", 1.6), (.speaking, "Ember · Talk", 2.2)], id: \.1) { mood, title, ft in
                    VStack(spacing: 6) {
                        BuddyPetView(kind: .drake, accessory: .none, color: .red, mood: mood, size: 128, interactive: false, fixedTime: ft)
                        Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                }
            }
            HStack(spacing: 18) {
                ForEach([(BuddyMood.idle, "Nox · Idle", 0.8), (.listening, "Nox · Listen", 1.2), (.thinking, "Nox · Think", 1.6), (.speaking, "Nox · Talk", 2.2)], id: \.1) { mood, title, ft in
                    VStack(spacing: 6) {
                        BuddyPetView(kind: .owl, accessory: .none, color: .blue, mood: mood, size: 128, interactive: false, fixedTime: ft)
                        Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .padding(20)
        .background(Color(red: 0.05, green: 0.05, blue: 0.07))
        snapshot(evaShinjiSheet, size: NSSize(width: 820, height: 460), name: "v210-drake-owl-closeup.png")

        // Motion strips: one PNG per style. Row 0 = idle across its 20 s clip cycle, other rows = each mood over ~3 s.
        for kind in BuddyPetKind.allCases {
            let stripMoods: [(String, BuddyMood, Double, Double)] = [("Idle", .idle, 0, 1.3), ("Listen", .listening, 100, 0.2), ("Think", .thinking, 100, 0.2),
                                                                      ("Search", .searching, 100, 0.2), ("Talk", .speaking, 100, 0.2), ("Happy", .happy, 100, 0.2)]
            snapshot(VStack(spacing: 2) {
                ForEach(stripMoods, id: \.0) { label, mood, start, step in
                    HStack(spacing: 0) {
                        Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(.white).frame(width: 40, alignment: .leading)
                        ForEach(0..<16, id: \.self) { i in
                            BuddyPetView(kind: kind, accessory: .none, color: Color(red: 0.68, green: 0.42, blue: 1.0), mood: mood, size: 78, interactive: false, fixedTime: start + Double(i) * step)
                        }
                    }
                }
            }.padding(6).background(Color(red: 0.05, green: 0.05, blue: 0.07)), size: NSSize(width: 16 * 78 + 52, height: 6 * 80 + 12), name: "strip-\(kind.glyphName).png")
        }

        // Polish sheet: every style across every mood, large
        let polishMoods: [(String, BuddyMood, Double)] = [("Idle", .idle, 0.9), ("Listen", .listening, 1.3), ("Think", .thinking, 1.7), ("Search", .searching, 2.1), ("Talk", .speaking, 2.5), ("Happy", .happy, 2.9)]
        snapshot(VStack(spacing: 6) {
            ForEach(BuddyPetKind.allCases) { kind in
                HStack(spacing: 6) {
                    Text(kind.rawValue).font(.system(size: 11, weight: .bold)).foregroundStyle(.white).frame(width: 76, alignment: .leading)
                    ForEach(polishMoods, id: \.0) { _, mood, ft in
                        BuddyPetView(kind: kind, accessory: .none, color: Color(red: 0.68, green: 0.42, blue: 1.0), mood: mood, size: 120, interactive: false, fixedTime: ft)
                    }
                }
            }
        }.padding(14).background(Color(red: 0.05, green: 0.05, blue: 0.07)), size: NSSize(width: 880, height: CGFloat(BuddyPetKind.allCases.count) * 126 + 28), name: "buddy-polish-sheet.png")

        let allSevenSheet = HStack(spacing: 12) {
            ForEach(BuddyPetKind.allCases) { pet in
                VStack(spacing: 6) {
                    BuddyPetView(kind: pet, accessory: .none, color: Color(red: 0.68, green: 0.42, blue: 1.0), mood: .idle, size: 84, interactive: false, fixedTime: 1.1)
                    Text(pet.rawValue).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                }
                .padding(8)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(18)
        .background(Color(red: 0.05, green: 0.05, blue: 0.07))
        snapshot(allSevenSheet, size: NSSize(width: 960, height: 190), name: "v210-all-seven-gallery.png")

        // v2.2.0 Home Live Tile Widgets (Calendar, Reminders, Gmail, GitHub)
        state.audio.track = AudioTrackInfo()
        state.isExpanded = true
        state.selectedTab = .home
        state.prefs.homeActions = [.calendar, .reminders, .gmail, .github]
        state.calendar.isAuthorized = true
        let demoMeeting = UpcomingMeeting(
            id: "demo-1",
            title: "Design Review",
            startDate: Date().addingTimeInterval(14 * 60),
            endDate: Date().addingTimeInterval(44 * 60),
            calendarColorHex: "#34C759",
            joinURL: URL(string: "https://meet.google.com/abc-defg-hij"),
            location: "Google Meet"
        )
        state.calendar.imminentMeeting = demoMeeting
        state.calendar.todayEvents = [demoMeeting]
        state.reminders.isAuthorized = true
        state.reminders.reminders = [
            ReminderItem(id: "r1", title: "Ship NotchBuddy v2.2.0", dueDate: Date().addingTimeInterval(3600), listName: "Work", listColorHex: "#FF9500", priority: 1, isCompleted: false),
            ReminderItem(id: "r2", title: "Review PRs", dueDate: Date().addingTimeInterval(7200), listName: "Personal", listColorHex: "#0A84FF", priority: 0, isCompleted: false)
        ]
        state.connections.gmailAccounts = [
            GmailAccountConfig(label: "Personal", email: "alex@gmail.com", enabled: true),
            GmailAccountConfig(label: "Work", email: "alex@company.com", enabled: true)
        ]
        state.connections.gmailUnreadCount = 4
        state.connections.gmailMessages = [
            GmailMessageSummary(id: "m1", accountLabel: "Work", accountEmail: "alex@company.com", from: "Maya Lin", subject: "Q2 Roadmap Deck Ready", dateText: "Today")
        ]
        state.connections.githubConnected = true
        state.connections.githubUsername = "jsmithc"
        state.connections.githubUnreadCount = 2
        state.connections.githubItems = [
            GitHubItemSummary(id: "gh1", kind: "PR", repo: "jsmithc/NotchBuddy", title: "Add Connections & Automations", url: URL(string: "https://github.com/jsmithc/NotchBuddy"), unread: true)
        ]
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 290), name: "v220-home-live-widgets.png")

        // v2.2.0 Settings → Connections
        state.selectedTab = .settings
        state.settingsSection = .connections
        state.agentMonitor.statuses = [
            AgentActivityStatus(agent: .antigravity, isAppRunning: true, isWorking: true, lastActivityAt: Date(), statusText: "Active"),
            AgentActivityStatus(agent: .codex, isAppRunning: true, isWorking: false, lastActivityAt: Date(), statusText: "Running"),
            AgentActivityStatus(agent: .freebuff, isAppRunning: true, isWorking: false, lastActivityAt: Date(), statusText: "Running"),
            AgentActivityStatus(agent: .claudeCode, isAppRunning: false, isWorking: false, lastActivityAt: nil, statusText: "Not running"),
            AgentActivityStatus(agent: .opencode, isAppRunning: false, isWorking: false, lastActivityAt: nil, statusText: "Not running")
        ]
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 390), name: "v220-settings-connections.png")

        // v2.2.0 Settings → Automations (7:30 AM Morning Brief default)
        state.settingsSection = .automations
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 390), name: "v220-settings-automations.png")

        // v2.2.3 Custom page settings + customized tabs
        state.prefs.widthPreset = .standard
        state.isExpanded = true
        state.selectedTab = .settings
        for section in [SettingsSection.calendar, .audio, .clipboard, .files, .more] {
            state.settingsSection = section
            snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 390), name: "v223-settings-\(section.rawValue.lowercased()).png")
        }

        state.audio.applyArtwork(sampleArt)
        state.audio.track = AudioTrackInfo(app: .music, title: "Midnight City", artist: "M83", isPlaying: true, hasTrack: true, position: 84, duration: 243)
        state.audio.outputDevices = [AudioOutputDevice(id: 1, name: "MacBook Pro Speakers", isDefault: true)]
        state.audio.inputDevices = [AudioInputDevice(id: 2, name: "MacBook Pro Microphone", isDefault: true)]
        state.prefs.audioShowArtwork = false
        state.prefs.audioShowEqualizer = false
        state.prefs.audioShowTimeline = false
        state.prefs.audioShowPlaybackControls = false
        state.prefs.audioShowOutputSwitcher = false
        state.prefs.audioShowInputSwitcher = false
        state.prefs.audioShowVolumeSlider = false
        state.prefs.audioShowMuteButtons = false
        state.selectedTab = .audio
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "v223-audio-custom-minimal.png")
        state.prefs.audioShowArtwork = true
        state.prefs.audioArtworkSize = .large
        state.prefs.audioShowEqualizer = true
        state.prefs.audioShowTimeline = true
        state.prefs.audioShowPlaybackControls = true
        state.prefs.audioShowOutputSwitcher = true
        state.prefs.audioShowInputSwitcher = true
        state.prefs.audioShowVolumeSlider = true
        state.prefs.audioShowMuteButtons = true
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "v223-audio-custom-large.png")
        state.prefs.audioArtworkSize = .medium

        state.clipboard.entries = [
            ClipboardEntry(payload: .text("https://lapis.im/notchbuddy"), timestamp: Date()),
            ClipboardEntry(payload: .text("func hello() { print(\"hi\") }"), timestamp: Date().addingTimeInterval(-30)),
            ClipboardEntry(payload: .text("Meeting notes for Tuesday standup and roadmap review"), timestamp: Date().addingTimeInterval(-90))
        ]
        state.prefs.clipboardColumns = 3
        state.prefs.clipboardCompactTiles = true
        state.prefs.clipboardShowImages = false
        state.selectedTab = .clipboard
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "v223-clipboard-custom.png")
        state.prefs.clipboardColumns = 2
        state.prefs.clipboardCompactTiles = false
        state.prefs.clipboardShowImages = true
        state.clipboard.entries = []

        state.prefs.filesDefaultPane = .actions
        state.prefs.filesShowCache = false
        state.prefs.filesCompactCards = true
        state.selectedTab = .files
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "v223-files-custom.png")
        state.prefs.filesDefaultPane = .folders
        state.prefs.filesShowCache = true
        state.prefs.filesCompactCards = false

        state.prefs.moreScratchFontSize = 15
        state.prefs.moreScratchMonospaced = true
        state.prefs.moreTimerPresets = [3, 20, 45]
        state.prefs.scratchpadText = "Ship notes\n- test settings pages\n- update release"
        state.selectedTab = .tools
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "v223-more-custom.png")
        state.prefs.moreScratchFontSize = 12
        state.prefs.moreScratchMonospaced = false
        state.prefs.moreTimerPresets = [5, 15, 25]
        state.prefs.scratchpadText = ""

        state.calendar.isAuthorized = true
        state.calendar.todayEvents = [demoMeeting]
        state.reminders.isAuthorized = true
        state.prefs.calendarDenseRows = true
        state.prefs.calendarShowJoinButtons = false
        state.prefs.calendarUse24Hour = true
        state.selectedTab = .calendar
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "v223-calendar-custom.png")
        state.prefs.calendarShowEvents = false
        state.prefs.calendarShowReminders = false
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "v223-calendar-hidden.png")
        state.prefs.calendarShowEvents = true
        state.prefs.calendarShowReminders = true
        state.prefs.calendarDenseRows = false
        state.prefs.calendarShowJoinButtons = true
        state.prefs.calendarUse24Hour = false

        // Buddy automation skill + Skill/MCP/Tool activity shown in chat
        state.prefs.widthPreset = .standard
        state.isExpanded = true
        state.selectedTab = .buddy
        state.aiChat.sessions = [ChatSession(title: "Automations")]
        state.aiChat.activeSessionID = state.aiChat.sessions[0].id
        state.aiChat.messages = [
            ChatMessage(role: .user, text: "Create a weekday 7:30 AM news briefing automation for me.", attachmentName: nil, timestamp: Date()),
            ChatMessage(
                role: .assistant,
                text: "I created the **Daily News** automation for 7:30 AM on weekdays. It runs while NotchBuddy is open.",
                attachmentName: nil,
                toolEvents: [
                    ToolEvent(toolName: "manage_automations", summary: "Created automation \"Daily News\" · Weekdays · 7:30 AM", succeeded: true),
                    ToolEvent(toolName: "mcp_linear_workspace_list_issues", summary: "linear_workspace_list_issues", succeeded: true),
                    ToolEvent(toolName: "web_search", summary: "Searched \"tech news\"", succeeded: true)
                ],
                timestamp: Date()
            )
        ]
        snapshot(BuddyChatTabView(state: state).padding(18).background(.black), size: NSSize(width: 820, height: 520), name: "v224-buddy-automation-skill.png")
        state.aiChat.sessions[0].isSending = true
        state.aiChat.sessions[0].activeToolStatus = "Update automation \"Daily News\"…"
        state.aiChat.sessions[0].activeToolKind = "Skill · manage_automations"
        state.aiChat.messages[0].text = "Change the Daily News briefing to 8:00 AM."
        state.aiChat.messages[1].text = ""
        snapshot(BuddyChatTabView(state: state).padding(18).background(.black), size: NSSize(width: 820, height: 520), name: "v224-buddy-skill-running.png")
        state.aiChat.sessions[0].isSending = false
        state.aiChat.sessions[0].activeToolStatus = nil
        state.aiChat.sessions[0].activeToolKind = nil

        // Home quick chat: animated buddy in the header + inline slash completion sample
        state.prefs.widthPreset = .standard
        state.isExpanded = true
        state.selectedTab = .home
        state.showMirror = false
        state.audio.track = AudioTrackInfo(app: .system, title: "", isPlaying: false, hasTrack: false)
        snapshot(HomeTabView(state: state).padding(14).background(.black), size: NSSize(width: 720, height: 320), name: "v224-home-quickchat-buddy.png")
        let demoOptions = SlashCommands.matches(for: "/c")
        snapshot(
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Quick chat inline completion").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                    HStack(spacing: 6) {
                        Image(systemName: "mic.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.62))
                        ZStack(alignment: .leading) {
                            Text("/c").font(.system(size: 12)).foregroundStyle(.white.opacity(0.95))
                            InlineSlashCompletionView(options: demoOptions, selectedIndex: 1, fontSize: 12, accent: .purple)
                                .padding(.leading, commandInputTextWidth("/c", fontSize: 12) + 5)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.circle.fill").foregroundStyle(.purple)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Full chat popup completion").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                    SlashCommandPopupView(options: demoOptions, selectedIndex: 0, accent: .purple)
                }
            }
            .padding(16)
            .background(.black),
            size: NSSize(width: 420, height: 310),
            name: "v224-slash-completion-styles.png"
        )

        // v2.3.2 Buddy chat spacing: pill row is separate from the scrolling conversation.
        state.isExpanded = true
        state.selectedTab = .buddy
        state.aiChat.sessions = [ChatSession(title: "Weekend ideas"), ChatSession(title: "A different context")]
        state.aiChat.activeSessionID = state.aiChat.sessions[0].id
        state.aiChat.messages = [
            ChatMessage(role: .user, text: "Let's plan something for Saturday.", attachmentName: nil, timestamp: Date()),
            ChatMessage(role: .assistant, text: "How about a morning walk, then a relaxed afternoon at home?", attachmentName: nil, timestamp: Date())
        ]
        for preset in BuddyWidthPreset.allCases {
            state.prefs.widthPreset = preset
            snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "buddy-chat-\(preset.rawValue).png")
        }
        state.prefs.widthPreset = .standard
        state.aiChat.messages = [
            ChatMessage(role: .user, text: "My Coder chat keeps failing when I use a local model. Can you check what is wrong and fix it?", attachmentName: nil, timestamp: Date()),
            ChatMessage(role: .assistant, text: "I found the crash in the streaming parser. An unclosed thinking block built an invalid string range. I fixed the range check and added a prefix test so partial streams are safe.", attachmentName: nil, timestamp: Date()),
            ChatMessage(role: .user, text: "Great. Does the context size still change by mode?", attachmentName: nil, timestamp: Date()),
            ChatMessage(role: .assistant, text: "Yes. Assistant uses 8K to 32K, Concise uses 32K to 100K, and Coder uses 32K to 200K as effort rises. /effort low, med, and high override it for Local and Lapis models.", attachmentName: nil, timestamp: Date())
        ]
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "buddy-chat-conversation.png")

        // v2.3.3 Assistant mode, organizer/app tool chips, and built-in calendar/reminders fallback UI.
        state.aiChat.sessions = [ChatSession(title: "Plan tomorrow")]
        state.aiChat.activeSessionID = state.aiChat.sessions[0].id
        state.aiChat.messages = [
            ChatMessage(role: .user, text: "Put dentist tomorrow at 2, remind me at 1 to leave, and open Calendar.", attachmentName: nil, timestamp: Date()),
            ChatMessage(
                role: .assistant,
                text: "Done. I added **Dentist** to the built-in calendar for tomorrow at 2:00 PM, added a built-in reminder to leave at 1:00 PM, and opened Calendar.",
                attachmentName: nil,
                toolEvents: [
                    ToolEvent(toolName: "manage_calendar", summary: "Added built-in event \"Dentist\"", succeeded: true),
                    ToolEvent(toolName: "manage_reminders", summary: "Added built-in reminder \"Leave for dentist\"", succeeded: true),
                    ToolEvent(toolName: "manage_app", summary: "Opened Calendar", succeeded: true)
                ],
                timestamp: Date()
            )
        ]
        snapshot(BuddyChatTabView(state: state).padding(18).background(.black), size: NSSize(width: 820, height: 520), name: "v233-assistant-tools.png")

        state.isExpanded = true
        state.selectedTab = .calendar
        state.calendar.isAuthorized = false
        let builtInMeeting = UpcomingMeeting(
            id: "builtin-demo",
            title: "Dentist",
            startDate: Date().addingTimeInterval(3 * 3600),
            endDate: Date().addingTimeInterval(3 * 3600 + 45 * 60),
            calendarColorHex: "#FF453A",
            joinURL: nil,
            location: "Downtown Clinic",
            notes: "Bring insurance card",
            isAllDay: false,
            calendarName: "Built-in"
        )
        state.calendar.todayEvents = [builtInMeeting]
        state.calendar.nextTodayMeeting = builtInMeeting
        state.reminders.isAuthorized = false
        state.reminders.reminders = [
            ReminderItem(id: "builtin-r1", title: "Leave for dentist", dueDate: Date().addingTimeInterval(2 * 3600), listName: "Reminders", listColorHex: "#FF9F0A", priority: 1, isCompleted: false),
            ReminderItem(id: "builtin-r2", title: "Water plants", dueDate: nil, listName: "Home", listColorHex: "#FF9F0A", priority: 0, isCompleted: false)
        ]
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 340), name: "v233-built-in-calendar.png")

        state.selectedTab = .home
        state.showMirror = false
        state.audio.track = AudioTrackInfo()
        state.prefs.homeActions = [.calendar, .reminders, .gmail, .github]
        snapshot(NotchBuddyView(state: state, geometry: NotchGeometry.current()), size: NSSize(width: 740, height: 290), name: "v233-home-built-in.png")

        state.stop()
        print("Rendered UI verification snapshots to \(path)")
    }

    // MARK: - Live Apple Reminders / Calendar tool verification

    private static func pumpRunLoop(_ seconds: TimeInterval) {
        CFRunLoopRunInMode(.defaultMode, seconds, false)
    }

    private static func appleAuthLabel(_ status: EKAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "notDetermined"
        case .restricted: return "restricted"
        case .denied: return "denied"
        case .fullAccess: return "fullAccess"
        case .authorized: return "authorized"
        case .writeOnly: return "writeOnly"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }

    private static func appleAccessGranted(_ status: EKAuthorizationStatus) -> Bool {
        status == .fullAccess || status == .authorized
    }

    private static func requestAppleRemindersAccess() async {
        let store = EKEventStore()
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            store.requestFullAccessToReminders { @Sendable granted, error in
                print("Apple Reminders access request: granted=\(granted), error=\(error?.localizedDescription ?? "none")")
                cont.resume()
            }
        }
    }

    private static func requestAppleCalendarAccess() async {
        let store = EKEventStore()
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            store.requestFullAccessToEvents { @Sendable granted, error in
                print("Apple Calendar access request: granted=\(granted), error=\(error?.localizedDescription ?? "none")")
                cont.resume()
            }
        }
    }

    private static func extractToolID(from output: String) -> String? {
        guard let range = output.range(of: "id: ") else { return nil }
        let rest = output[range.upperBound...]
        let end = rest.firstIndex(where: { $0 == "," || $0 == "\n" || $0 == " " }) ?? rest.endIndex
        let value = String(rest[..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func dayString(_ date: Date) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.calendar = .current
        df.timeZone = .current
        df.dateFormat = "yyyy-MM-dd"
        return df.string(from: date)
    }

    nonisolated private static func mapAppleReminders(_ rems: [EKReminder]?) -> [AppleReminderSnapshot] {
        (rems ?? []).map { rem in
            AppleReminderSnapshot(
                id: rem.calendarItemIdentifier,
                title: rem.title ?? "",
                completed: rem.isCompleted,
                list: rem.calendar.title
            )
        }
    }

    nonisolated private static func matchingAppleReminderIDs(_ rems: [EKReminder]?, marker: String) -> [String] {
        (rems ?? []).filter {
            ($0.title ?? "").contains(marker) || ($0.notes ?? "").contains(marker)
        }.map { $0.calendarItemIdentifier }
    }

    private static func fetchAllAppleReminders() async -> [AppleReminderSnapshot] {
        let store = EKEventStore()
        let pred = store.predicateForReminders(in: nil)
        return await withCheckedContinuation { cont in
            store.fetchReminders(matching: pred) { @Sendable rems in
                cont.resume(returning: mapAppleReminders(rems))
            }
        }
    }

    private static func fetchAppleEvents(start: Date, end: Date) -> [AppleEventSnapshot] {
        let store = EKEventStore()
        let events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
        return events.map { ev in
            AppleEventSnapshot(
                id: ev.eventIdentifier ?? "",
                title: ev.title ?? "",
                start: ev.startDate ?? Date.distantPast,
                end: ev.endDate ?? Date.distantPast,
                calendar: ev.calendar?.title ?? ""
            )
        }
    }

    private static func removeAppleTestItems(containing marker: String) async -> Int {
        let store = EKEventStore()
        let pred = store.predicateForReminders(in: nil)
        let matchedIDs: [String] = await withCheckedContinuation { cont in
            store.fetchReminders(matching: pred) { @Sendable rems in
                cont.resume(returning: matchingAppleReminderIDs(rems, marker: marker))
            }
        }
        var removed = 0
        for id in matchedIDs {
            if let rem = store.calendarItem(withIdentifier: id) as? EKReminder {
                do { try store.remove(rem, commit: true); removed += 1 } catch { print("Could not clean leftover reminder: \(error.localizedDescription)") }
            }
        }
        let now = Date()
        let events = store.events(matching: store.predicateForEvents(withStart: now.addingTimeInterval(-7 * 86400), end: now.addingTimeInterval(35 * 86400), calendars: nil))
            .filter { ($0.title ?? "").contains(marker) || ($0.notes ?? "").contains(marker) }
        for ev in events {
            do { try store.remove(ev, span: .thisEvent, commit: true); removed += 1 } catch { print("Could not clean leftover event: \(error.localizedDescription)") }
        }
        return removed
    }

    private static func verifyAppleOrganizersLive(requestAccess: Bool) async -> Bool {
        let initialReminder = EKEventStore.authorizationStatus(for: .reminder)
        let initialCalendar = EKEventStore.authorizationStatus(for: .event)
        print("Apple authorization before: Reminders=\(appleAuthLabel(initialReminder)), Calendar=\(appleAuthLabel(initialCalendar))")
        if requestAccess {
            if !appleAccessGranted(initialReminder) && (initialReminder == .notDetermined || initialReminder == .writeOnly) {
                print("Requesting Apple Reminders full access...")
                await requestAppleRemindersAccess()
                pumpRunLoop(0.5)
            }
            if !appleAccessGranted(initialCalendar) && (initialCalendar == .notDetermined || initialCalendar == .writeOnly) {
                print("Requesting Apple Calendar full access...")
                await requestAppleCalendarAccess()
                pumpRunLoop(0.5)
            }
        }
        let reminderStatus = EKEventStore.authorizationStatus(for: .reminder)
        let calendarStatus = EKEventStore.authorizationStatus(for: .event)
        print("Apple authorization after: Reminders=\(appleAuthLabel(reminderStatus)), Calendar=\(appleAuthLabel(calendarStatus))")
        guard appleAccessGranted(reminderStatus), appleAccessGranted(calendarStatus) else {
            print("BLOCKED: Apple access is not granted (Reminders=\(appleAuthLabel(reminderStatus)), Calendar=\(appleAuthLabel(calendarStatus))). Allow NotchBuddy in System Settings → Privacy & Security, or run with NOTCHBUDDY_APPLE_REQUEST_ACCESS=1.")
            let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("nb-apple-fallback-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: tempDir) }
            let builtinReminders = RemindersController(builtInFileURL: tempDir.appendingPathComponent("built-in-reminders.json"))
            if appleAccessGranted(reminderStatus) {
                print("Reminders fallback check skipped because Apple Reminders is authorized.")
                builtinReminders.stop()
            } else {
                let create = await builtinReminders.handleTool(arguments: ["action": "create", "title": "NotchBuddy Verify fallback reminder"], now: Date())
                let listed = await builtinReminders.handleTool(arguments: ["action": "list"], now: Date())
                let deleted = await builtinReminders.handleTool(arguments: ["action": "delete", "match": "NotchBuddy Verify fallback reminder"], now: Date())
                builtinReminders.stop()
                let ok = builtinReminders.usingBuiltIn && create.event.succeeded && create.output.localizedCaseInsensitiveContains("built-in") && listed.output.localizedCaseInsensitiveContains("built-in") && listed.output.contains("NotchBuddy Verify fallback reminder") && deleted.event.succeeded
                print(ok ? "PASS: Reminders fallback to built-in works while Apple access is unavailable." : "FAIL: Reminders fallback failed. usingBuiltIn=\(builtinReminders.usingBuiltIn) create=\(create.output) list=\(listed.output) delete=\(deleted.output) status=\(builtinReminders.statusMessage)")
            }
            let builtinCalendar = CalendarMeetingController(builtInFileURL: tempDir.appendingPathComponent("built-in-calendar.json"))
            if appleAccessGranted(calendarStatus) {
                print("Calendar fallback check skipped because Apple Calendar is authorized.")
                builtinCalendar.stop()
            } else {
                let now = Date()
                let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now)!
                let create = builtinCalendar.handleTool(arguments: ["action": "create", "title": "NotchBuddy Verify fallback event", "date": dayString(tomorrow), "time": "10:00", "duration_minutes": "30"], now: now)
                let listed = builtinCalendar.handleTool(arguments: ["action": "list"], now: now)
                let deleted = builtinCalendar.handleTool(arguments: ["action": "delete", "match": "NotchBuddy Verify fallback event"], now: now)
                builtinCalendar.stop()
                let ok = builtinCalendar.usingBuiltIn && create.event.succeeded && create.output.localizedCaseInsensitiveContains("built-in") && listed.output.localizedCaseInsensitiveContains("built-in") && listed.output.contains("NotchBuddy Verify fallback event") && deleted.event.succeeded
                print(ok ? "PASS: Calendar fallback to built-in works while Apple access is unavailable." : "FAIL: Calendar fallback failed. usingBuiltIn=\(builtinCalendar.usingBuiltIn) create=\(create.output) list=\(listed.output) delete=\(deleted.output) status=\(builtinCalendar.statusMessage)")
            }
            return false
        }

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("nb-apple-live-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let reminders = RemindersController(builtInFileURL: tempDir.appendingPathComponent("built-in-reminders.json"))
        defer { reminders.stop() }
        let calendar = CalendarMeetingController(builtInFileURL: tempDir.appendingPathComponent("built-in-calendar.json"))
        defer { calendar.stop() }
        guard reminders.isAuthorized && !reminders.usingBuiltIn else {
            print("FAIL: RemindersController did not use Apple Reminders: \(reminders.statusMessage)")
            return false
        }
        guard calendar.isAuthorized && !calendar.usingBuiltIn else {
            print("FAIL: CalendarMeetingController did not use Apple Calendar: \(calendar.statusMessage)")
            return false
        }
        print("Store check: \(reminders.statusMessage)")
        print("Store check: \(calendar.statusMessage)")

        let marker = "NotchBuddy Verify \(String(UUID().uuidString.prefix(8)))"
        let now = Date()
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!
        let tomorrowText = dayString(tomorrow)
        let eventWindowStart = now.addingTimeInterval(-7 * 86400)
        let eventWindowEnd = now.addingTimeInterval(35 * 86400)

        let remindersBefore = await fetchAllAppleReminders()
        let eventsBefore = fetchAppleEvents(start: eventWindowStart, end: eventWindowEnd)
        print("Apple baseline: \(remindersBefore.count) reminder(s), \(eventsBefore.count) calendar event(s) in check window.")

        var failure: String?
        var reminderID: String?
        var eventID: String?
        let reminderTitle = "\(marker) Reminder"
        let reminderTitleUpdated = "\(marker) Reminder Updated"
        let eventTitle = "\(marker) Event"
        let eventTitleUpdated = "\(marker) Event Updated"
        let eventLocation = "\(marker) Location"
        let eventLocationUpdated = "\(marker) Updated Location"
        let eventNotes = "\(marker) temporary event — safe to delete"
        let eventNotesUpdated = "\(marker) updated notes"

        // Reminders: create, list, modify, complete/reopen, list, delete, list.
        let remCreate = await reminders.handleTool(arguments: [
            "action": "create", "title": reminderTitle, "date": tomorrowText, "time": "09:15",
            "notes": "\(marker) temporary reminder — safe to delete", "priority": "high"
        ], now: now)
        print("Apple reminder create: \(remCreate.event.succeeded ? "OK" : "FAIL") — \(remCreate.output)")
        if remCreate.event.succeeded && remCreate.output.contains("Apple Reminders") && remCreate.output.contains("Verified receipt") {
            reminderID = extractToolID(from: remCreate.output)
        } else {
            failure = "Apple reminder create failed, lacked a verified receipt, or did not use Apple Reminders: \(remCreate.output)"
        }
        if failure == nil {
            let list = await reminders.handleTool(arguments: ["action": "list"], now: now)
            print("Apple reminder list: \(list.event.succeeded ? "OK" : "FAIL") — \(list.output.prefix(600))")
            if !(list.event.succeeded && list.output.contains("Apple Reminders") && list.output.contains(reminderTitle) && list.output.contains("9:15 AM") && list.output.contains("priority: high")) {
                failure = "Apple reminder list did not show the created reminder with title, time, and priority: \(list.output)"
            }
        }
        if failure == nil {
            let update = await reminders.handleTool(arguments: [
                "action": "update", "match": reminderTitle, "new_title": reminderTitleUpdated,
                "date": tomorrowText, "time": "10:45", "notes": "\(marker) updated notes", "priority": "low"
            ], now: now)
            print("Apple reminder update: \(update.event.succeeded ? "OK" : "FAIL") — \(update.output)")
            if !(update.event.succeeded && update.output.contains("Apple Reminders") && update.output.contains("Verified receipt") && update.output.contains(reminderTitleUpdated) && update.output.contains("10:45 AM") && update.output.contains("priority: low")) {
                failure = "Apple reminder update failed, lacked a verified receipt, or did not apply fields: \(update.output)"
            }
        }
        if failure == nil {
            let list = await reminders.handleTool(arguments: ["action": "list"], now: now)
            if !(list.event.succeeded && list.output.contains(reminderTitleUpdated) && list.output.contains("10:45 AM") && list.output.contains("priority: low")) {
                failure = "Apple reminder list after update did not show the new title, time, and priority: \(list.output)"
            } else {
                print("Apple reminder list after update: OK")
            }
        }
        if failure == nil {
            let complete = await reminders.handleTool(arguments: ["action": "complete", "match": reminderTitleUpdated], now: now)
            let list = await reminders.handleTool(arguments: ["action": "list"], now: now)
            if !(complete.event.succeeded && complete.output.contains("Apple Reminders") && !list.output.contains(reminderTitleUpdated)) {
                failure = "Apple reminder complete did not remove it from open list: \(complete.output)"
            } else {
                print("Apple reminder complete: OK")
            }
            let reopen = await reminders.handleTool(arguments: ["action": "uncomplete", "match": reminderTitleUpdated], now: now)
            let list2 = await reminders.handleTool(arguments: ["action": "list"], now: now)
            if failure == nil && !(reopen.event.succeeded && reopen.output.contains("Apple Reminders") && list2.output.contains(reminderTitleUpdated)) {
                failure = "Apple reminder uncomplete did not restore it to open list: \(reopen.output)"
            } else if failure == nil {
                print("Apple reminder uncomplete: OK")
            }
        }
        if failure == nil {
            let delete = await reminders.handleTool(arguments: ["action": "delete", "id": reminderID ?? "", "match": reminderTitleUpdated], now: now)
            print("Apple reminder delete: \(delete.event.succeeded ? "OK" : "FAIL") — \(delete.output)")
            if !(delete.event.succeeded && delete.output.contains("Apple Reminders") && delete.output.contains("Verified receipt")) {
                failure = "Apple reminder delete failed or lacked a verified receipt: \(delete.output)"
            }
        }
        if failure == nil {
            let list = await reminders.handleTool(arguments: ["action": "list"], now: now)
            if list.output.contains(marker) {
                failure = "Apple reminder was still present after delete: \(list.output)"
            } else {
                print("Apple reminder list after delete: OK (not present)")
            }
        }

        // Calendar: create, list, modify, list, delete, list.
        if failure == nil {
            let create = calendar.handleTool(arguments: [
                "action": "create", "title": eventTitle, "date": tomorrowText, "time": "11:00",
                "duration_minutes": "30", "notes": eventNotes, "location": eventLocation
            ], now: now)
            print("Apple calendar create: \(create.event.succeeded ? "OK" : "FAIL") — \(create.output)")
            if create.event.succeeded && create.output.contains("Apple Calendar") && create.output.contains("Verified receipt") {
                eventID = extractToolID(from: create.output)
            } else {
                failure = "Apple calendar create failed, lacked a verified receipt, or did not use Apple Calendar: \(create.output)"
            }
        }
        if failure == nil {
            let list = calendar.handleTool(arguments: ["action": "list"], now: now)
            print("Apple calendar list: \(list.event.succeeded ? "OK" : "FAIL") — \(list.output.prefix(600))")
            if !(list.event.succeeded && list.output.contains("Apple Calendar") && list.output.contains(eventTitle) && list.output.contains(eventLocation) && list.output.contains(marker)) {
                failure = "Apple calendar list did not show the created event with title, location, and notes: \(list.output)"
            }
        }
        if failure == nil {
            let update = calendar.handleTool(arguments: [
                "action": "update", "match": eventTitle, "new_title": eventTitleUpdated,
                "date": tomorrowText, "time": "12:15", "end_time": "13:00",
                "location": eventLocationUpdated, "notes": eventNotesUpdated
            ], now: now)
            print("Apple calendar update: \(update.event.succeeded ? "OK" : "FAIL") — \(update.output)")
            if !(update.event.succeeded && update.output.contains("Apple Calendar") && update.output.contains("Verified receipt") && update.output.contains(eventTitleUpdated) && update.output.contains(eventLocationUpdated) && update.output.contains(eventNotesUpdated)) {
                failure = "Apple calendar update failed, lacked a verified receipt, or did not apply fields: \(update.output)"
            }
        }
        if failure == nil {
            let list = calendar.handleTool(arguments: ["action": "list"], now: now)
            if !(list.event.succeeded && list.output.contains(eventTitleUpdated) && list.output.contains(eventLocationUpdated) && list.output.contains(eventNotesUpdated)) {
                failure = "Apple calendar list after update did not show new title, location, and notes: \(list.output)"
            } else {
                print("Apple calendar list after update: OK")
            }
        }
        if failure == nil, let eventID, !eventID.isEmpty {
            let store = EKEventStore()
            if let stored = store.event(withIdentifier: eventID) {
                let startComps = cal.dateComponents([.hour, .minute], from: stored.startDate ?? .distantPast)
                let endComps = cal.dateComponents([.hour, .minute], from: stored.endDate ?? .distantPast)
                if !(startComps.hour == 12 && startComps.minute == 15 && endComps.hour == 13 && endComps.minute == 0 && stored.title == eventTitleUpdated && stored.location == eventLocationUpdated && stored.notes == eventNotesUpdated) {
                    failure = "Stored Apple Calendar event fields did not match the update (start \(String(describing: startComps)), end \(String(describing: endComps)), title \(stored.title ?? "nil"), location \(stored.location ?? "nil"), notes \(stored.notes ?? "nil"))"
                } else {
                    print("Apple calendar stored fields after update: OK")
                }
            } else {
                failure = "Created Apple Calendar event id could not be read back: \(eventID)"
            }
        } else if failure == nil {
            failure = "Created Apple Calendar event id was missing: \(eventID ?? "nil")"
        }
        if failure == nil {
            let delete = calendar.handleTool(arguments: ["action": "delete", "id": eventID ?? "", "match": eventTitleUpdated], now: now)
            print("Apple calendar delete: \(delete.event.succeeded ? "OK" : "FAIL") — \(delete.output)")
            if !(delete.event.succeeded && delete.output.contains("Apple Calendar") && delete.output.contains("Verified receipt")) {
                failure = "Apple calendar delete failed or lacked a verified receipt: \(delete.output)"
            }
        }
        if failure == nil {
            let list = calendar.handleTool(arguments: ["action": "list"], now: now)
            if list.output.contains(marker) {
                failure = "Apple calendar event was still present after delete: \(list.output)"
            } else {
                print("Apple calendar list after delete: OK (not present)")
            }
        }

        // Always remove any test item left by an earlier failure before comparing snapshots.
        pumpRunLoop(0.3)
        let leftovers = await removeAppleTestItems(containing: marker)
        if leftovers > 0 { print("Safety cleanup removed \(leftovers) leftover test item(s).") }
        pumpRunLoop(0.4)

        let remindersAfter = await fetchAllAppleReminders()
        let eventsAfter = fetchAppleEvents(start: eventWindowStart, end: eventWindowEnd)
        let remindersMatch = Set(remindersBefore) == Set(remindersAfter)
        let eventsMatch = Set(eventsBefore) == Set(eventsAfter)
        if !remindersMatch {
            let added = Set(remindersAfter).subtracting(Set(remindersBefore))
            let missing = Set(remindersBefore).subtracting(Set(remindersAfter))
            print("Apple reminders changed: added=\(added.map(\.title)), missing=\(missing.map(\.title))")
        }
        if !eventsMatch {
            let added = Set(eventsAfter).subtracting(Set(eventsBefore))
            let missing = Set(eventsBefore).subtracting(Set(eventsAfter))
            print("Apple calendar changed: added=\(added.map(\.title)), missing=\(missing.map(\.title))")
        }
        if failure == nil && !remindersMatch { failure = "Apple Reminders did not return to its baseline after delete." }
        if failure == nil && !eventsMatch { failure = "Apple Calendar did not return to its baseline after delete." }
        if let failure {
            print("FAIL: \(failure)")
            return false
        }
        print("PASS: Apple Reminders and Apple Calendar real tool path — created, listed, modified, listed, deleted \(marker); databases match baseline (\(remindersAfter.count) reminders, \(eventsAfter.count) events in window).")
        return true
    }

    private static func configureLocalModel(prefs: BuddyPreferences) -> Bool {
        let modelPath = prefs.localModelPath
        let serverPath = prefs.localServerPath
        guard !modelPath.isEmpty, FileManager.default.fileExists(atPath: modelPath),
              !serverPath.isEmpty, FileManager.default.isExecutableFile(atPath: serverPath) else {
            print("FAIL: Local model or llama-server is not configured. model=\(modelPath) server=\(serverPath)")
            return false
        }
        prefs.aiProvider = .local
        prefs.aiEndpoint = "http://127.0.0.1:0/v1/chat/completions"
        prefs.aiModel = URL(fileURLWithPath: modelPath).deletingPathExtension().lastPathComponent
        prefs.localContext = AgentContextBudget.defaultMaximumTokens
        return true
    }

    private static func verifyAppleOrganizersChat() async -> Bool {
        let reminderStatus = EKEventStore.authorizationStatus(for: .reminder)
        let calendarStatus = EKEventStore.authorizationStatus(for: .event)
        print("Apple authorization before chat: Reminders=\(appleAuthLabel(reminderStatus)), Calendar=\(appleAuthLabel(calendarStatus))")
        guard appleAccessGranted(reminderStatus), appleAccessGranted(calendarStatus) else {
            print("FAIL: Apple access is not granted (Reminders=\(appleAuthLabel(reminderStatus)), Calendar=\(appleAuthLabel(calendarStatus))).")
            return false
        }
        let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        let marker = "NotchBuddy Chat Verify \(UUID().uuidString.prefix(8))"
        let reminderTitle = "\(marker) Reminder"
        let reminderTitleUpdated = "\(marker) Reminder Updated"
        let eventTitle = "\(marker) Event"
        let eventTitleUpdated = "\(marker) Event Updated"
        let now = Date()
        let eventWindowStart = now.addingTimeInterval(-7 * 86400)
        let eventWindowEnd = now.addingTimeInterval(35 * 86400)
        let remindersBefore = await fetchAllAppleReminders()
        let eventsBefore = fetchAppleEvents(start: eventWindowStart, end: eventWindowEnd)
        print("Baseline: \(remindersBefore.count) reminders, \(eventsBefore.count) calendar events in window.")

        let state = BuddyState()
        defer {
            state.stop()
            LocalModelRuntime.shared.shutdown()
            UserDefaults.standard.setPersistentDomain(saved, forName: domain)
        }
        let prefs = state.prefs
        guard configureLocalModel(prefs: prefs) else { return false }
        let sessionID = state.aiChat.newChat(persona: .assistant)
        if let idx = state.aiChat.sessions.firstIndex(where: { $0.id == sessionID }) {
            state.aiChat.sessions[idx].effort = nil
        }
        let modelLimit = AgentContextBudget.modelLimit(provider: prefs.aiProvider, localModelPath: prefs.localModelPath, modelName: prefs.aiModel)
        let context = AgentContextBudget.tokens(maximum: prefs.localContext, persona: .assistant, override: nil, modelLimit: modelLimit)
        print("Local model chat: provider=\(prefs.aiProvider.rawValue), model=\(prefs.aiModel), context=\(AgentContextBudget.label(tokens: context)), modelLimit=\(modelLimit.map { AgentContextBudget.label(tokens: $0) } ?? "none"), marker=\(marker)")
        print("Reminders status: \(state.reminders.statusMessage)")
        print("Calendar status: \(state.calendar.statusMessage)")

        func sendAndWait(_ prompt: String, label: String, timeout: TimeInterval = 300) async -> (text: String, events: [ToolEvent], error: String?)? {
            print("\n[\(label)] USER: \(prompt)")
            state.aiChat.send(prompt: prompt, using: prefs, in: sessionID)
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                if let pending = state.aiChat.pendingShellConfirmation, pending.sessionID == sessionID {
                    print("[\(label)] CONFIRM declined: \(pending.prompt.reason) — \(pending.prompt.command)")
                    state.aiChat.resolveShellConfirmation(false)
                }
                if let session = state.aiChat.session(withID: sessionID), !session.isSending { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard let session = state.aiChat.session(withID: sessionID), !session.isSending, let message = session.messages.last else {
                print("[\(label)] TIMEOUT after \(Int(timeout))s")
                state.aiChat.cancel(sessionID: sessionID)
                return nil
            }
            let role = message.role == .error ? "ERROR" : "BUDDY"
            print("[\(label)] \(role): \(message.text)")
            for event in message.toolEvents {
                print("[\(label)] TOOL: \(event.toolName) \(event.succeeded ? "OK" : "FAIL") — \(event.summary)")
            }
            return (message.text, message.toolEvents, message.role == .error ? message.text : nil)
        }

        func toolOK(_ events: [ToolEvent], _ name: String, _ keyword: String) -> Bool {
            events.contains { $0.toolName == name && $0.succeeded && $0.summary.localizedCaseInsensitiveContains(keyword) }
        }

        var failure: String? = nil
        if let reply = await sendAndWait("add a reminder called '\(reminderTitle)' for tomorrow at 9:15 AM and add '\(eventTitle)' to my calendar tomorrow at 11 AM for 30 minutes too. mark both as temporary test items safe to delete", label: "CREATE") {
            pumpRunLoop(0.6)
            let rems = await fetchAllAppleReminders()
            let evs = fetchAppleEvents(start: eventWindowStart, end: eventWindowEnd)
            let reminderTool = toolOK(reply.events, "manage_reminders", "added reminder")
            let calendarTool = toolOK(reply.events, "manage_calendar", "added event")
            let reminderSaved = rems.contains { $0.title == reminderTitle }
            let eventSaved = evs.contains { $0.title == eventTitle }
            if !(reminderTool && calendarTool && reminderSaved && eventSaved) {
                failure = "Create failed: reminderTool=\(reminderTool), calendarTool=\(calendarTool), appleReminder=\(reminderSaved), appleEvent=\(eventSaved), error=\(reply.error ?? "none")"
            } else {
                print("CREATE check: OK — compound prompt created both Apple items through real tools.")
            }
        } else { failure = "Create timed out." }

        if failure == nil {
            if let reply = await sendAndWait("actually rename those two test items to '\(reminderTitleUpdated)' and '\(eventTitleUpdated)'", label: "CHANGE") {
                pumpRunLoop(0.6)
                let rems = await fetchAllAppleReminders()
                let evs = fetchAppleEvents(start: eventWindowStart, end: eventWindowEnd)
                let reminderTool = toolOK(reply.events, "manage_reminders", "updated reminder")
                let calendarTool = toolOK(reply.events, "manage_calendar", "updated event")
                let reminderUpdated = rems.contains { $0.title == reminderTitleUpdated } && !rems.contains { $0.title == reminderTitle }
                let eventUpdated = evs.contains { $0.title == eventTitleUpdated } && !evs.contains { $0.title == eventTitle }
                if !(reminderTool && calendarTool && reminderUpdated && eventUpdated) {
                    failure = "Change failed: reminderTool=\(reminderTool), calendarTool=\(calendarTool), reminderUpdated=\(reminderUpdated), eventUpdated=\(eventUpdated), error=\(reply.error ?? "none")"
                } else {
                    print("CHANGE check: OK — follow-up prompt renamed both Apple items through real tools.")
                }
            } else { failure = "Change timed out." }
        }

        if failure == nil {
            if let reply = await sendAndWait("ok delete both of those test items now", label: "DELETE") {
                pumpRunLoop(0.6)
                let rems = await fetchAllAppleReminders()
                let evs = fetchAppleEvents(start: eventWindowStart, end: eventWindowEnd)
                let reminderTool = toolOK(reply.events, "manage_reminders", "deleted reminder")
                let calendarTool = toolOK(reply.events, "manage_calendar", "deleted event")
                let reminderGone = !rems.contains { $0.title.contains(marker) }
                let eventGone = !evs.contains { $0.title.contains(marker) }
                if !(reminderTool && calendarTool && reminderGone && eventGone) {
                    failure = "Delete failed: reminderTool=\(reminderTool), calendarTool=\(calendarTool), reminderGone=\(reminderGone), eventGone=\(eventGone), error=\(reply.error ?? "none")"
                } else {
                    print("DELETE check: OK — follow-up prompt deleted both Apple items through real tools.")
                }
            } else { failure = "Delete timed out." }
        }

        let leftovers = await removeAppleTestItems(containing: marker)
        if leftovers > 0 { print("Safety cleanup removed \(leftovers) leftover item(s).") }
        pumpRunLoop(0.4)
        let remindersAfter = await fetchAllAppleReminders()
        let eventsAfter = fetchAppleEvents(start: eventWindowStart, end: eventWindowEnd)
        let remindersMatch = Set(remindersBefore) == Set(remindersAfter)
        let eventsMatch = Set(eventsBefore) == Set(eventsAfter)
        if failure == nil && !remindersMatch { failure = "Apple Reminders did not return to baseline." }
        if failure == nil && !eventsMatch { failure = "Apple Calendar did not return to baseline." }
        if let failure {
            print("FAIL: Local model organizer chat — \(failure)")
            return false
        }
        print("PASS: Local model organizer chat — one Assistant chat with casual compound/follow-up prompts called real tools for create, change, delete \(marker); databases match baseline (\(remindersAfter.count) reminders, \(eventsAfter.count) events in window).")
        return true
    }

    private static func verifyCoderBenchmarks() async -> Bool {
        let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        let workspace = FileManager.default.temporaryDirectory.appendingPathComponent("nb-coder-bench-\(UUID().uuidString.prefix(8))")
        try? FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        let addFile = workspace.appendingPathComponent("add.py")
        try? "def add(a, b):\n    return a - b\n".write(to: addFile, atomically: true, encoding: .utf8)
        let state = BuddyState()
        defer {
            state.stop()
            LocalModelRuntime.shared.shutdown()
            UserDefaults.standard.setPersistentDomain(saved, forName: domain)
            try? FileManager.default.removeItem(at: workspace)
        }
        let prefs = state.prefs
        guard configureLocalModel(prefs: prefs) else { return false }
        let sessionID = state.aiChat.newChat(persona: .coder)
        if let idx = state.aiChat.sessions.firstIndex(where: { $0.id == sessionID }) {
            state.aiChat.sessions[idx].effort = nil
            state.aiChat.sessions[idx].projectFolder = workspace.path
        }
        let modelLimit = AgentContextBudget.modelLimit(provider: prefs.aiProvider, localModelPath: prefs.localModelPath, modelName: prefs.aiModel)
        let context = AgentContextBudget.tokens(maximum: prefs.localContext, persona: .coder, override: nil, modelLimit: modelLimit)
        print("Coder benchmark: provider=\(prefs.aiProvider.rawValue), model=\(prefs.aiModel), context=\(AgentContextBudget.label(tokens: context)), modelLimit=\(modelLimit.map { AgentContextBudget.label(tokens: $0) } ?? "none"), projectFolder=\(state.aiChat.projectFolder ?? "none"), workspace=\(workspace.path)")

        func sendAndWait(_ prompt: String, label: String, timeout: TimeInterval = 600) async -> (text: String, events: [ToolEvent], error: String?)? {
            print("\n[\(label)] USER: \(prompt)")
            state.aiChat.send(prompt: prompt, using: prefs, in: sessionID)
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                if let pending = state.aiChat.pendingShellConfirmation, pending.sessionID == sessionID {
                    print("[\(label)] CONFIRM declined: \(pending.prompt.reason) — \(pending.prompt.command)")
                    state.aiChat.resolveShellConfirmation(false)
                }
                if let session = state.aiChat.session(withID: sessionID), !session.isSending { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard let session = state.aiChat.session(withID: sessionID), !session.isSending, let message = session.messages.last else {
                print("[\(label)] TIMEOUT after \(Int(timeout))s")
                state.aiChat.cancel(sessionID: sessionID)
                return nil
            }
            let role = message.role == .error ? "ERROR" : "BUDDY"
            print("[\(label)] \(role): \(message.text)")
            for event in message.toolEvents {
                print("[\(label)] TOOL: \(event.toolName) \(event.succeeded ? "OK" : "FAIL") — \(event.summary)")
            }
            return (message.text, message.toolEvents, message.role == .error ? message.text : nil)
        }

        func hasOK(_ events: [ToolEvent], _ name: String) -> Bool {
            events.contains { $0.toolName == name && $0.succeeded }
        }
        func workspaceFiles() -> [URL] {
            ((try? FileManager.default.contentsOfDirectory(at: workspace, includingPropertiesForKeys: nil)) ?? []).filter { !$0.lastPathComponent.hasPrefix(".") }
        }

        var failure: String? = nil
        if let reply = await sendAndWait("make a tiny script that prints hello and run it", label: "BENCH HELLO") {
            pumpRunLoop(0.5)
            let files = workspaceFiles()
            let hasHelloFile = files.contains { url in
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { return false }
                return text.lowercased().contains("hello")
            }
            let shellHello = reply.events.contains { $0.toolName == "run_shell" && $0.succeeded && ($0.output ?? "").lowercased().contains("hello") }
            if !(hasHelloFile && shellHello) {
                failure = "Hello benchmark failed: file=\(hasHelloFile), shellHello=\(shellHello), files=\(files.map(\.lastPathComponent)), error=\(reply.error ?? "none")"
            } else {
                print("BENCH HELLO check: OK — wrote and ran a hello script.")
            }
        } else { failure = "Hello benchmark timed out." }

        if failure == nil {
            if let reply = await sendAndWait("fix add.py, it is giving wrong answers, and check it works", label: "BENCH FIX") {
                pumpRunLoop(0.5)
                let content = (try? String(contentsOf: addFile, encoding: .utf8)) ?? ""
                let normalized = content.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\t", with: "")
                let fixed = normalized.contains("returna+b")
                let edited = hasOK(reply.events, "edit_file") || hasOK(reply.events, "write_file")
                let verified = hasOK(reply.events, "run_shell")
                if !(fixed && edited && verified) {
                    failure = "Fix benchmark failed: fixed=\(fixed), edited=\(edited), verified=\(verified), content=\(content), events=\(reply.events.map { "\($0.toolName):\($0.succeeded)" }), error=\(reply.error ?? "none")"
                } else {
                    print("BENCH FIX check: OK — read/fixed add.py and ran a check.")
                }
            } else { failure = "Fix benchmark timed out." }
        }

        if failure == nil {
            if let reply = await sendAndWait("write a quick test for add.py and run it", label: "BENCH TEST") {
                pumpRunLoop(0.5)
                let files = workspaceFiles()
                let testFile = files.first { url in
                    let lower = url.lastPathComponent.lowercased()
                    guard lower.contains("test") && lower.hasSuffix(".py") else { return false }
                    let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
                    return text.contains("add")
                }
                let wroteTest = hasOK(reply.events, "write_file") || hasOK(reply.events, "edit_file")
                let ranTest = reply.events.contains { event in
                    guard event.toolName == "run_shell" && event.succeeded else { return false }
                    let output = (event.output ?? "").lowercased()
                    return output.contains("ok") || output.contains("pass") || output.contains("ran ")
                }
                if !(testFile != nil && wroteTest && ranTest) {
                    failure = "Test benchmark failed: testFile=\(testFile?.lastPathComponent ?? "none"), wrote=\(wroteTest), ran=\(ranTest), events=\(reply.events.map { "\($0.toolName):\($0.succeeded)" }), error=\(reply.error ?? "none")"
                } else {
                    print("BENCH TEST check: OK — wrote and ran a passing test for add.py.")
                }
            } else { failure = "Test benchmark timed out." }
        }

        if let failure {
            print("FAIL: Coder casual benchmark — \(failure)")
            return false
        }
        print("PASS: Coder casual benchmark — hello script, add.py fix, and add.py test all passed through local-model tool calls in one chat.")
        return true
    }
}

private actor RoutingAvailabilityGate {
    var calls = 0
    var pending: [CheckedContinuation<Bool, Never>] = []
    func check(_ key: String) async -> Bool {
        calls += 1
        return await withCheckedContinuation { pending.append($0) }
    }
    func waitForCalls(_ target: Int) async {
        let deadline = Date().addingTimeInterval(5)
        while calls < target && Date() < deadline { try? await Task.sleep(for: .milliseconds(5)) }
        precondition(calls >= target, "Availability probe did not start")
    }
    func release(_ value: Bool) {
        let continuations = pending; pending = []
        for continuation in continuations { continuation.resume(returning: value) }
    }
}

@MainActor private final class RoutingTestCredentials {
    var key = "owner-key"
}

private actor StreamChunkRecorder {
    private var chunks: [String] = []
    func append(_ chunk: String) { chunks.append(chunk) }
    func all() -> [String] { chunks }
}

private final class ContextWindowFixture: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let expect = items.first(where: { $0.name == "expect" })?.value ?? "none"
        let streamThink = items.first(where: { $0.name == "stream" })?.value == "think"
        var data = request.httpBody
        if data == nil, let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            var bytes = [UInt8](repeating: 0, count: 4096)
            var collected = Data()
            while stream.hasBytesAvailable {
                let count = stream.read(&bytes, maxLength: bytes.count)
                if count <= 0 { break }
                collected.append(contentsOf: bytes.prefix(count))
            }
            data = collected
        }
        let body = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        if expect == "none" {
            precondition(body["num_ctx"] == nil, "Cloud request must not carry num_ctx")
        } else if let expected = Int(expect) {
            precondition((body["num_ctx"] as? Int) == expected, "Request num_ctx was \(String(describing: body["num_ctx"])) instead of \(expected)")
        }
        var headers = ["Content-Type": "text/event-stream"]
        if let id = request.value(forHTTPHeaderField: "Idempotency-Key") {
            precondition(!id.isEmpty)
        }
        headers["X-Crew-Request-ID"] = "ctx-test"
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!
        let lt = "\u{003C}"
        let payload: String
        if streamThink {
            payload = "data: {\"choices\":[{\"delta\":{\"content\":\"Hello " + lt + "think>late\"}}]}\n\n" + "data: {\"choices\":[{\"delta\":{\"content\":\" still thinking\"},\"finish_reason\":\"stop\"}]}\n\ndata: [DONE]\n\n"
        } else {
            payload = "data: {\"choices\":[{\"delta\":{\"content\":\"OK\"},\"finish_reason\":\"stop\"}]}\n\ndata: [DONE]\n\n"
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(payload.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

private final class CrewTransportFixture: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let fixture = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first?.value ?? "manual"
        var data = request.httpBody
        if data == nil, let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            var bytes = [UInt8](repeating: 0, count: 4096)
            var collected = Data()
            while stream.hasBytesAvailable {
                let count = stream.read(&bytes, maxLength: bytes.count)
                if count <= 0 { break }
                collected.append(contentsOf: bytes.prefix(count))
            }
            data = collected
        }
        let body = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        precondition(request.value(forHTTPHeaderField: "Idempotency-Key")?.hasPrefix("nb-") == true)
        precondition(body["profile"] as? String == "interactive")
        precondition(body["project"] as? String == "lapis-ecosystem")
        precondition(body["feature"] as? String == "notchbuddy")
        if fixture == "auto" { precondition(body["minimum_tier"] as? String == "junior") }
        else { precondition(body["minimum_tier"] == nil) }
        let status = fixture == "pending" ? 202 : fixture == "lost-id" ? 502 : fixture == "failed" ? 503 : 200
        var headers = ["Content-Type": "text/event-stream"]
        if fixture != "lost-id" { headers["X-Crew-Request-ID"] = "req_00000000000000000000000000000001" }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        let payload: String
        switch fixture {
        case "truncated": payload = "data: {\"choices\":[{\"delta\":{\"content\":\"<tool_call>copy_text\"}}]}\n\n"
        case "done-only": payload = "data: [DONE]\n\n"
        case "pending": payload = "{\"state\":\"running\"}"
        case "lost-id": payload = "{\"error\":{\"code\":\"connection_uncertain\"}}"
        case "failed": payload = "{\"error\":{\"message\":\"Service unavailable\"}}"
        default: payload = "data: {\"choices\":[{\"delta\":{\"content\":\"OK\"},\"finish_reason\":\"stop\"}]}\n\ndata: [DONE]\n\n"
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(payload.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
