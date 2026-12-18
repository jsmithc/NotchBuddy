import AppKit
import SwiftUI

// MARK: - Settings → Connections

struct ConnectionsSettingsView: View {
    let state: BuddyState
    @FocusState private var fieldFocused: Bool

    // Gmail form
    @State private var showAddGmail = false
    @State private var gmailLabel = ""
    @State private var gmailEmail = ""
    @State private var gmailPassword = ""

    // GitHub form
    @State private var githubTokenInput = ""

    // MCP form
    @State private var showAddMCP = false
    @State private var mcpName = ""
    @State private var mcpTransport: MCPTransportKind = .stdio
    @State private var mcpCommand = "npx"
    @State private var mcpArgs = ""
    @State private var mcpURL = ""
    @State private var mcpToken = ""

    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            note("Connect Apple Calendar, Reminders, multiple Gmail accounts, GitHub, MCP servers, and coding agents. Connected data powers live Home tiles, Buddy tools, and your Morning Brief.")

            appleCalendarCard
            appleRemindersCard
            gmailCard
            githubCard
            codingAgentsCard
            mcpHubCard
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .onChange(of: fieldFocused) { _, focused in
            state.isTypingFieldActive = focused
            if focused { state.onRequestKeyFocus?() }
        }
    }

    // MARK: - Apple Calendar

    private var appleCalendarCard: some View {
        let isPinned = state.prefs.homeActions.contains(.calendar)
        return sectionCard(title: "Apple Calendar", icon: "calendar", tint: .red, badge: state.calendar.isAuthorized ? "\(state.calendar.todayEvents.count) today" : "Off") {
            note(state.calendar.statusMessage)
            note("Until connected, Buddy and the Calendar page use the built-in calendar. Apple Calendar is used after you connect.")
            HStack(spacing: 6) {
                if !state.calendar.isAuthorized {
                    Button("Connect Calendar") { state.calendar.requestAccess() }
                    Button("Settings") { state.calendar.openCalendarSettings() }
                } else {
                    Button("Refresh") { state.calendar.refresh() }
                }
                Spacer(minLength: 0)
                Button(isPinned ? "Pinned on Home" : "Pin to Home") {
                    state.pinHomeWidget(.calendar)
                }
                .disabled(isPinned)
            }
        }
    }

    // MARK: - Apple Reminders

    private var appleRemindersCard: some View {
        let isPinned = state.prefs.homeActions.contains(.reminders)
        return sectionCard(title: "Apple Reminders", icon: "checklist", tint: .orange, badge: state.reminders.isAuthorized ? "\(state.reminders.incompleteCount) open" : "Off") {
            note(state.reminders.statusMessage)
            note("Until connected, Buddy and the Reminders page use built-in reminders. Apple Reminders is used after you connect.")
            HStack(spacing: 6) {
                if !state.reminders.isAuthorized {
                    Button("Connect Reminders") { state.reminders.requestAccess() }
                    Button("Settings") { state.reminders.openRemindersSettings() }
                } else {
                    Button("Refresh") { state.reminders.refresh() }
                }
                Spacer(minLength: 0)
                Button(isPinned ? "Pinned on Home" : "Pin to Home") {
                    state.pinHomeWidget(.reminders)
                }
                .disabled(isPinned)
            }
        }
    }

    // MARK: - Multiple Gmail Accounts

    private var gmailCard: some View {
        let isPinned = state.prefs.homeActions.contains(.gmail)
        let badge = state.connections.gmailAccounts.isEmpty
            ? "0 accounts"
            : "\(state.connections.gmailAccounts.count) acct · \(state.connections.gmailUnreadCount) unread"
        return sectionCard(title: "Gmail (Multi-Account)", icon: "envelope.fill", tint: Color(red: 0.94, green: 0.34, blue: 0.32), badge: badge) {
            note(state.connections.gmailStatus)

            ForEach(state.connections.gmailAccounts) { account in
                HStack(spacing: 7) {
                    Toggle("", isOn: Binding(
                        get: { account.enabled },
                        set: { _ in state.connections.toggleGmailAccount(account) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(account.label).font(.system(size: 11, weight: .semibold))
                        Text(account.email).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer(minLength: 0)
                    Button("Remove") { state.connections.removeGmailAccount(account) }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
            }

            HStack(spacing: 6) {
                Button(showAddGmail ? "Cancel" : "Add Gmail Account") {
                    withAnimation(.easeInOut(duration: 0.16)) { showAddGmail.toggle() }
                }
                if !state.connections.gmailAccounts.isEmpty {
                    Button(state.connections.isRefreshingGmail ? "Syncing…" : "Refresh") {
                        Task { await state.connections.refreshAllGmail() }
                    }
                    .disabled(state.connections.isRefreshingGmail)
                }
                Spacer(minLength: 0)
                Button(isPinned ? "Pinned on Home" : "Pin to Home") {
                    state.pinHomeWidget(.gmail)
                }
                .disabled(isPinned)
            }

            if showAddGmail {
                VStack(alignment: .leading, spacing: 6) {
                    inputField("Label (e.g. Personal, Work)", text: $gmailLabel)
                    inputField("Gmail address (you@gmail.com)", text: $gmailEmail)
                    SecureField("16-character Google App Password", text: $gmailPassword)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .padding(7)
                        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                        .focused($fieldFocused)
                    HStack(spacing: 8) {
                        Link("Create App Password", destination: URL(string: "https://myaccount.google.com/apppasswords")!)
                            .font(.system(size: 10.5))
                        Spacer()
                        Button("Save & Sync") {
                            state.connections.addGmailAccount(label: gmailLabel, email: gmailEmail, appPassword: gmailPassword)
                            gmailLabel = ""; gmailEmail = ""; gmailPassword = ""
                            showAddGmail = false
                        }
                        .disabled(gmailEmail.trimmingCharacters(in: .whitespaces).isEmpty || gmailPassword.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .padding(8)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    // MARK: - GitHub

    private var githubCard: some View {
        let isPinned = state.prefs.homeActions.contains(.github)
        let badge = state.connections.githubConnected
            ? (state.connections.githubUsername.isEmpty ? "Connected" : "@\(state.connections.githubUsername)")
            : "Off"
        return sectionCard(title: "GitHub", icon: "chevron.left.forwardslash.chevron.right", tint: .purple, badge: badge) {
            note(state.connections.githubStatus)

            if state.connections.githubConnected {
                HStack(spacing: 6) {
                    Button(state.connections.isRefreshingGitHub ? "Syncing…" : "Refresh") {
                        Task { await state.connections.refreshGitHub() }
                    }
                    .disabled(state.connections.isRefreshingGitHub)
                    Button("Disconnect") { state.connections.disconnectGitHub() }
                    Spacer(minLength: 0)
                    Button(isPinned ? "Pinned on Home" : "Pin to Home") {
                        state.pinHomeWidget(.github)
                    }
                    .disabled(isPinned)
                }
            } else {
                SecureField("GitHub Personal Access Token (ghp_…)", text: $githubTokenInput)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(7)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                    .focused($fieldFocused)
                HStack(spacing: 6) {
                    Button("Connect Token") {
                        state.connections.connectGitHub(token: githubTokenInput)
                        githubTokenInput = ""
                    }
                    .disabled(githubTokenInput.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Auto-detect `gh`") { state.connections.detectGHCLI() }
                    Link("Create Token", destination: URL(string: "https://github.com/settings/tokens/new?scopes=notifications,repo&description=NotchBuddy")!)
                        .font(.system(size: 10.5))
                }
            }
        }
    }

    // MARK: - Coding Agent Monitor (Antigravity, Codex, Freebuff, Claude Code, OpenCode)

    private var codingAgentsCard: some View {
        let workingCount = state.agentMonitor.statuses.filter(\.isWorking).count
        let badge = !state.agentMonitor.enabled ? "Off" : (workingCount > 0 ? "\(workingCount) working" : "Idle")
        return sectionCard(title: "Coding Agent Monitor", icon: "terminal.fill", tint: .cyan, badge: badge) {
            Toggle("Monitor Codex, Claude Code, Antigravity, Freebuff & OpenCode", isOn: Binding(
                get: { state.agentMonitor.enabled },
                set: { state.agentMonitor.enabled = $0 }
            ))
            .toggleStyle(.switch)
            .controlSize(.mini)
            .font(.system(size: 11))

            Toggle("Notch pill when an agent finishes", isOn: Binding(
                get: { state.agentMonitor.notifyOnFinish },
                set: { state.agentMonitor.notifyOnFinish = $0 }
            ))
            .toggleStyle(.switch)
            .controlSize(.mini)
            .font(.system(size: 11))
            .disabled(!state.agentMonitor.enabled)

            Picker("Only if the run took longer than", selection: Binding(
                get: { state.agentMonitor.notifyMinSeconds },
                set: { state.agentMonitor.notifyMinSeconds = $0 }
            )) {
                Text("15 seconds").tag(15)
                Text("30 seconds").tag(30)
                Text("1 minute").tag(60)
                Text("3 minutes").tag(180)
            }
            .font(.system(size: 11))
            .disabled(!state.agentMonitor.enabled || !state.agentMonitor.notifyOnFinish)

            note("Codex and Claude Code report exact start and finish events, so their alerts are exact. A Codex turn that ends while a goal is still active counts as working, not finished. Antigravity, Freebuff and OpenCode give no finish signal, so alerts there are estimates (“went quiet after 2 min”) and are off by default. Use the bell to choose which agents can alert.")

            VStack(spacing: 4) {
                ForEach(state.agentMonitor.statuses) { item in
                    HStack(spacing: 7) {
                        Circle()
                            .fill(item.isWorking ? Color.green : (item.isAppRunning ? Color.cyan : Color.white.opacity(0.22)))
                            .frame(width: 6, height: 6)
                        Image(systemName: item.agent.icon)
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.8))
                            .frame(width: 14)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 4) {
                                Text(item.agent.rawValue)
                                    .font(.system(size: 11, weight: .medium))
                                if !item.agent.hasReliableFinishSignal {
                                    Text("estimated")
                                        .font(.system(size: 8, weight: .semibold))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(Color.white.opacity(0.1), in: Capsule())
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                            }
                            if let detail = item.detail, item.isWorking {
                                Text(detail)
                                    .font(.system(size: 9))
                                    .foregroundStyle(.white.opacity(0.45))
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                        Text(item.statusText)
                            .font(.system(size: 9.5))
                            .foregroundStyle(item.isWorking ? .green : .white.opacity(0.5))
                        Button {
                            state.agentMonitor.setNotifying(item.agent, !state.agentMonitor.isNotifying(item.agent))
                        } label: {
                            Image(systemName: state.agentMonitor.isNotifying(item.agent) ? "bell.fill" : "bell.slash")
                                .font(.system(size: 10))
                                .foregroundStyle(state.agentMonitor.isNotifying(item.agent) ? Color.cyan : Color.white.opacity(0.4))
                        }
                        .buttonStyle(.plain)
                        .help(state.agentMonitor.isNotifying(item.agent) ? "Alerts on for \(item.agent.rawValue)" : "Alerts off for \(item.agent.rawValue)")
                        if item.isAppRunning {
                            Button("Focus") { state.agentMonitor.focusApp(for: item.agent) }
                        }
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
                }
            }

            HStack(spacing: 6) {
                Button("Test Agent Pill") {
                    state.isExpanded = false
                    state.agentMonitor.showTestPill()
                }
                Button("Copy Agent Hook") {
                    let cmd = #"open "notchbuddy://agent?tool=codex&state=done&title=Task+Finished&repo=NotchBuddy""#
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(cmd, forType: .string)
                }
            }
        }
    }

    // MARK: - MCP Client Hub & Other Connectors

    private var mcpHubCard: some View {
        let toolCount = state.connections.allEnabledMCPTools.count
        return sectionCard(title: "MCP Servers & Other Connectors", icon: "puzzlepiece.extension.fill", tint: .mint, badge: "\(toolCount) tools") {
            note("Connect Notion, Linear, Slack, Obsidian, or any local/remote MCP server. Discovered tools are automatically exposed to Buddy.")

            // Quick preset buttons
            HStack(spacing: 5) {
                presetChip("Notion") {
                    mcpName = "Notion"; mcpTransport = .http
                    mcpURL = "https://mcp.notion.com/mcp"; mcpCommand = ""; mcpArgs = ""
                    showAddMCP = true
                }
                presetChip("Linear") {
                    mcpName = "Linear"; mcpTransport = .http
                    mcpURL = "https://mcp.linear.app/sse"; mcpCommand = ""; mcpArgs = ""
                    showAddMCP = true
                }
                presetChip("Slack") {
                    mcpName = "Slack"; mcpTransport = .stdio
                    mcpCommand = "npx"; mcpArgs = "-y @modelcontextprotocol/server-slack"; mcpURL = ""
                    showAddMCP = true
                }
                presetChip("Obsidian") {
                    mcpName = "Obsidian"; mcpTransport = .stdio
                    mcpCommand = "npx"; mcpArgs = "-y @modelcontextprotocol/server-filesystem ~/Documents"; mcpURL = ""
                    showAddMCP = true
                }
                presetChip("Custom") {
                    mcpName = ""; mcpTransport = .stdio
                    mcpCommand = "npx"; mcpArgs = ""; mcpURL = ""
                    showAddMCP = true
                }
            }

            ForEach(state.connections.mcpServers) { server in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Toggle("", isOn: Binding(
                            get: { server.enabled },
                            set: { _ in state.connections.toggleMCPServer(server) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(server.name) · \(server.transport.rawValue)")
                                .font(.system(size: 11, weight: .semibold))
                            Text(server.lastStatus)
                                .font(.system(size: 9.5))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                        Spacer(minLength: 0)
                        Button("Discover") {
                            Task { await state.connections.discoverMCPTools(for: server.id) }
                        }
                        .disabled(state.connections.isTestingMCP)
                        Button("Remove") { state.connections.removeMCPServer(server) }
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
            }

            if showAddMCP {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        inputField("Server name (e.g. Notion, Linear)", text: $mcpName)
                        Picker("", selection: $mcpTransport) {
                            ForEach(MCPTransportKind.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 78)
                    }
                    if mcpTransport == .stdio {
                        inputField("Command (e.g. npx or /opt/homebrew/bin/uvx)", text: $mcpCommand)
                        inputField("Arguments (space-separated)", text: $mcpArgs)
                    } else {
                        inputField("MCP JSON-RPC Endpoint URL (https://…)", text: $mcpURL)
                        SecureField("Optional Bearer Token", text: $mcpToken)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11))
                            .padding(7)
                            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                            .focused($fieldFocused)
                    }
                    HStack {
                        Button("Cancel") { showAddMCP = false }
                        Spacer()
                        Button("Add & Discover Tools") {
                            state.connections.addMCPServer(
                                name: mcpName,
                                transport: mcpTransport,
                                command: mcpCommand,
                                argsText: mcpArgs,
                                endpointURL: mcpURL,
                                bearerToken: mcpToken
                            )
                            mcpName = ""; mcpArgs = ""; mcpURL = ""; mcpToken = ""
                            showAddMCP = false
                        }
                        .disabled(mcpName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .padding(8)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    // MARK: - Helpers

    private func presetChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 10, weight: .medium))
    }

    private func sectionCard<Content: View>(
        title: String,
        icon: String,
        tint: Color,
        badge: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                Text(badge)
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(tint.opacity(0.20), in: Capsule())
                    .foregroundStyle(tint)
            }
            content()
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 0.7))
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
    }

    private func inputField(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.plain)
            .font(.system(size: 11))
            .padding(7)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
            .focused($fieldFocused)
    }
}

// MARK: - Settings → Automations

struct AutomationsSettingsView: View {
    let state: BuddyState
    @FocusState private var fieldFocused: Bool

    @State private var editingID: UUID?
    @State private var showNewForm = false
    @State private var newTitle = ""
    @State private var newIsDaily = true
    @State private var newHour = 9
    @State private var newMinute = 0
    @State private var newWeekdaysOnly = true
    @State private var newIntervalMinutes = 60
    @State private var newIncludeContext = true
    @State private var newPrompt = ""

    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            note("Scheduled automations run Buddy automatically at your chosen time (with 3-hour wake-from-sleep catch-up), deliver a Notch Pill alert, and save the full result in the Buddy conversation.")

            ForEach(state.automations.automations) { item in
                automationCard(item)
            }

            if showNewForm {
                newAutomationCard
            } else {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { showNewForm = true }
                } label: {
                    Label("New Scheduled Automation", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .onChange(of: fieldFocused) { _, focused in
            state.isTypingFieldActive = focused
            if focused { state.onRequestKeyFocus?() }
        }
    }

    private func automationCard(_ item: BuddyAutomation) -> some View {
        let isRunning = (state.automations.runningAutomationID == item.id)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Toggle("", isOn: Binding(
                    get: { item.enabled },
                    set: { _ in state.automations.toggle(item) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(item.title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                        if item.isBuiltInMorningBrief {
                            Text("Default")
                                .font(.system(size: 8.5, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(accent.opacity(0.24), in: Capsule())
                                .foregroundStyle(accent)
                        }
                    }
                    Text(item.schedule.displayLabel)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(accent)
                }

                Spacer(minLength: 0)

                Button(isRunning ? "Running…" : "Run Now") {
                    state.automations.runNow(item)
                }
                .disabled(isRunning)
            }

            Text(item.prompt)
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.62))
                .lineLimit(2)

            HStack(spacing: 6) {
                if item.includeLiveContext {
                    Label(item.isBuiltInMorningBrief ? "Calendar · Reminders · Gmail · GitHub · Weather" : "Calendar · Reminders · Gmail · GitHub", systemImage: "bolt.horizontal.circle.fill")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer(minLength: 0)
                if case .daily = item.schedule {
                    Button(editingID == item.id ? "Done" : "Edit Time") {
                        editingID = (editingID == item.id) ? nil : item.id
                    }
                }
                if let sid = item.lastSessionID {
                    Button("Open Last") {
                        state.aiChat.selectChat(sid)
                        state.openBuddyWindow()
                    }
                }
                if !item.isBuiltInMorningBrief {
                    Button("Delete") { state.automations.delete(item) }
                }
            }

            if item.isBuiltInMorningBrief {
                HStack(spacing: 8) {
                    Image(systemName: "cloud.sun.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(accent)
                    TextField("City for weather (e.g. Austin, TX)", text: Binding(
                        get: { state.prefs.briefWeatherCity },
                        set: { state.prefs.briefWeatherCity = $0 }
                    ))
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(6)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                    .focused($fieldFocused)

                    Toggle("Read aloud", isOn: Binding(
                        get: { item.speaksResult },
                        set: { state.automations.setReadAloud(id: item.id, $0) }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .font(.system(size: 10.5))
                    .fixedSize()
                }
            }

            if editingID == item.id, case .daily(let hr, let mn, let wd) = item.schedule {
                HStack(spacing: 8) {
                    Picker("Hour", selection: Binding(
                        get: { hr },
                        set: { state.automations.updateDailyTime(id: item.id, hour: $0, minute: mn, weekdaysOnly: wd) }
                    )) {
                        ForEach(0..<24, id: \.self) { h in
                            Text(String(format: "%02d", h)).tag(h)
                        }
                    }
                    .frame(width: 92)

                    Picker("Min", selection: Binding(
                        get: { mn },
                        set: { state.automations.updateDailyTime(id: item.id, hour: hr, minute: $0, weekdaysOnly: wd) }
                    )) {
                        ForEach([0, 15, 30, 45], id: \.self) { m in
                            Text(String(format: ":%02d", m)).tag(m)
                        }
                    }
                    .frame(width: 82)

                    Toggle("Weekdays only", isOn: Binding(
                        get: { wd },
                        set: { state.automations.updateDailyTime(id: item.id, hour: hr, minute: mn, weekdaysOnly: $0) }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .font(.system(size: 10.5))
                }
                .font(.system(size: 10.5))
                .padding(.top, 2)
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 0.7))
    }

    private var newAutomationCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("New Scheduled Automation")
                .font(.system(size: 12, weight: .semibold))
            TextField("Title (e.g. EOD Wrap-Up, Inbox Digest)", text: $newTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .padding(7)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                .focused($fieldFocused)

            Picker("Schedule", selection: $newIsDaily) {
                Text("Daily time").tag(true)
                Text("Repeating interval").tag(false)
            }
            .pickerStyle(.segmented)
            .controlSize(.small)

            if newIsDaily {
                HStack(spacing: 8) {
                    Picker("Hour", selection: $newHour) {
                        ForEach(0..<24, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                    }
                    .frame(width: 92)
                    Picker("Min", selection: $newMinute) {
                        ForEach([0, 15, 30, 45], id: \.self) { Text(String(format: ":%02d", $0)).tag($0) }
                    }
                    .frame(width: 82)
                    Toggle("Weekdays", isOn: $newWeekdaysOnly)
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                }
                .font(.system(size: 10.5))
            } else {
                Picker("Every", selection: $newIntervalMinutes) {
                    Text("30 minutes").tag(30)
                    Text("1 hour").tag(60)
                    Text("2 hours").tag(120)
                    Text("4 hours").tag(240)
                }
                .font(.system(size: 11))
            }

            Toggle("Include connected Calendar, Reminders, Gmail & GitHub data", isOn: $newIncludeContext)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .font(.system(size: 10.5))

            TextField("Prompt for Buddy (e.g. Summarize my unread PRs and urgent emails…)", text: $newPrompt)
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .padding(7)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                .focused($fieldFocused)

            HStack {
                Button("Cancel") { showNewForm = false }
                Spacer()
                Button("Create Automation") {
                    let schedule: AutomationSchedule = newIsDaily
                        ? .daily(hour: newHour, minute: newMinute, weekdaysOnly: newWeekdaysOnly)
                        : .interval(minutes: newIntervalMinutes)
                    state.automations.addAutomation(
                        title: newTitle,
                        schedule: schedule,
                        prompt: newPrompt,
                        includeLiveContext: newIncludeContext
                    )
                    newTitle = ""; newPrompt = ""; showNewForm = false
                }
                .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty || newPrompt.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(9)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(0.35), lineWidth: 0.8))
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
    }
}
