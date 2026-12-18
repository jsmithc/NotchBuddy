import AppKit
import Foundation
import Observation

// MARK: - Multi-Account Gmail Models

struct GmailAccountConfig: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var label: String
    var email: String
    var enabled: Bool = true

    var keychainKey: String { "Gmail.\(email.lowercased())" }
}

struct GmailMessageSummary: Identifiable, Equatable, Sendable {
    let id: String
    let accountLabel: String
    let accountEmail: String
    let from: String
    let subject: String
    let dateText: String
    /// IMAP identity for triage actions. 0 means unknown (demo data): actions are refused.
    var uid: Int = 0
    var uidValidity: UInt32 = 0
    var fromAddress: String = ""
    var replyTo: String = ""
    var messageID: String = ""
    var references: String = ""

    var canTriage: Bool { uid > 0 && uidValidity > 0 }

    /// Opens this exact message in Gmail on the web, in the right account.
    var webURL: URL? {
        var comps = URLComponents(string: "https://mail.google.com/mail/")
        comps?.queryItems = [URLQueryItem(name: "authuser", value: accountEmail)]
        let id = messageID.trimmingCharacters(in: CharacterSet(charactersIn: "<> "))
        if !id.isEmpty {
            let encoded = "rfc822msgid:\(id)".addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            comps?.fragment = "search/\(encoded)"
        }
        return comps?.url
    }
}

// MARK: - GitHub Models

struct GitHubItemSummary: Identifiable, Equatable, Sendable {
    let id: String
    let kind: String // "Notification" or "PR"
    let repo: String
    let title: String
    let url: URL?
    let unread: Bool
}

// MARK: - MCP (Model Context Protocol) Models

enum MCPTransportKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case stdio = "Stdio"
    case http = "HTTP"
    var id: String { rawValue }
}

struct MCPDiscoveredTool: Identifiable, Codable, Equatable, Sendable {
    var id: String { "\(serverID.uuidString)::\(name)" }
    let serverID: UUID
    let serverName: String
    let name: String
    let description: String
    let parametersJSON: String

    var buddyToolName: String {
        let sClean = serverName.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "_", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        let tClean = name.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "_", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return "mcp_\(sClean.prefix(16))_\(tClean.prefix(32))"
    }
}

struct MCPServerConfig: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var name: String
    var transport: MCPTransportKind = .stdio
    var command: String = ""
    var args: [String] = []
    var endpointURL: String = ""
    var enabled: Bool = true
    var discoveredTools: [MCPDiscoveredTool] = []
    var lastStatus: String = "Not tested"

    var keychainKey: String { "MCP.\(id.uuidString)" }
}

/// Manages external account connections (multiple Gmail accounts, GitHub, and MCP servers)
/// cleanly using macOS Keychain for secrets and zero third-party dependencies.
@MainActor
@Observable
final class ExternalConnectionsController {
    // Gmail (multiple accounts supported)
    var gmailAccounts: [GmailAccountConfig] = []
    var gmailUnreadCount: Int = 0
    var gmailMessages: [GmailMessageSummary] = []
    var gmailLastError: String?
    var gmailStatus: String = "Add one or more Gmail accounts with a Google App Password."
    var isRefreshingGmail: Bool = false
    /// Message ids with a triage action in flight, so their buttons show progress.
    var gmailBusyMessageIDs: Set<String> = []
    /// Result of the last triage tap, shown in the Gmail tile ("Archived: …", or why it failed).
    var gmailActionNote: String?
    /// Messages Buddy was asked to draft a reply to, by id, so `save_gmail_draft` still finds them
    /// after a refresh drops them from `gmailMessages`.
    @ObservationIgnored private var gmailDraftTargets: [String: GmailMessageSummary] = [:]

    // GitHub
    var githubConnected: Bool = false
    var githubUsername: String = ""
    var githubItems: [GitHubItemSummary] = []
    var githubUnreadCount: Int = 0
    var githubStatus: String = "Connect GitHub via PAT or `gh` CLI for live notifications, PRs, and Morning Brief."
    var isRefreshingGitHub: Bool = false

    // MCP Servers (Notion, Linear, Slack, Obsidian, Custom)
    var mcpServers: [MCPServerConfig] = []
    var isTestingMCP: Bool = false

    var allEnabledMCPTools: [MCPDiscoveredTool] {
        mcpServers.filter(\.enabled).flatMap(\.discoveredTools)
    }

    @ObservationIgnored private var pollTimer: Timer?

    private var configDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchBuddy", isDirectory: true)
    }
    private var gmailStoreURL: URL { configDir.appendingPathComponent("gmail_accounts.json") }
    private var mcpStoreURL: URL { configDir.appendingPathComponent("mcp_servers.json") }

    init() {
        loadSavedConfigs()
        let savedGH = (CredentialStore.read("GitHub") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        githubConnected = !savedGH.isEmpty
        if githubConnected {
            githubStatus = "GitHub connected"
        }

        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return }
        if !gmailAccounts.isEmpty {
            Task { await refreshAllGmail() }
        }
        if githubConnected {
            Task { await refreshGitHub() }
        } else {
            detectGHCLI()
        }

        pollTimer = Timer.scheduledTimer(withTimeInterval: 300.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if !self.gmailAccounts.isEmpty { await self.refreshAllGmail() }
                if self.githubConnected { await self.refreshGitHub() }
            }
        }
        if let pollTimer { RunLoop.main.add(pollTimer, forMode: .common) }
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: - Persistence

    private func loadSavedConfigs() {
        if let data = try? Data(contentsOf: gmailStoreURL),
           let decoded = try? JSONDecoder().decode([GmailAccountConfig].self, from: data) {
            gmailAccounts = decoded
        }
        if let data = try? Data(contentsOf: mcpStoreURL),
           let decoded = try? JSONDecoder().decode([MCPServerConfig].self, from: data) {
            mcpServers = decoded
        }
    }

    private func saveGmailConfigs() {
        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return }
        try? FileManager.default.createDirectory(at: configDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if let data = try? JSONEncoder().encode(gmailAccounts) {
            try? data.write(to: gmailStoreURL, options: .atomic)
        }
    }

    private func saveMCPConfigs() {
        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return }
        try? FileManager.default.createDirectory(at: configDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if let data = try? JSONEncoder().encode(mcpServers) {
            try? data.write(to: mcpStoreURL, options: .atomic)
        }
    }

    // MARK: - Multi-Account Gmail

    func addGmailAccount(label: String, email: String, appPassword: String) {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanPass = appPassword.replacingOccurrences(of: " ", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanEmail.isEmpty, cleanEmail.contains("@"), !cleanPass.isEmpty else {
            gmailStatus = "Enter a valid Gmail address and App Password."
            return
        }
        let cleanLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalLabel = cleanLabel.isEmpty ? (cleanEmail.components(separatedBy: "@").first ?? "Gmail") : cleanLabel

        let config = GmailAccountConfig(label: finalLabel, email: cleanEmail, enabled: true)
        CredentialStore.write(cleanPass, account: config.keychainKey)
        gmailAccounts.removeAll { $0.email.lowercased() == cleanEmail }
        gmailAccounts.append(config)
        saveGmailConfigs()
        gmailStatus = "Added \(finalLabel) (\(cleanEmail)) · syncing…"
        Task { await refreshAllGmail() }
    }

    func removeGmailAccount(_ account: GmailAccountConfig) {
        CredentialStore.write("", account: account.keychainKey)
        gmailAccounts.removeAll { $0.id == account.id }
        saveGmailConfigs()
        gmailMessages.removeAll { $0.accountEmail.lowercased() == account.email.lowercased() }
        if gmailAccounts.isEmpty {
            gmailUnreadCount = 0
            gmailStatus = "Add one or more Gmail accounts with a Google App Password."
        } else {
            Task { await refreshAllGmail() }
        }
    }

    func toggleGmailAccount(_ account: GmailAccountConfig) {
        guard let idx = gmailAccounts.firstIndex(where: { $0.id == account.id }) else { return }
        gmailAccounts[idx].enabled.toggle()
        saveGmailConfigs()
        Task { await refreshAllGmail() }
    }

    func refreshAllGmail() async {
        let active = gmailAccounts.filter(\.enabled)
        guard !active.isEmpty else {
            gmailUnreadCount = 0
            gmailMessages = []
            gmailLastError = nil
            gmailStatus = gmailAccounts.isEmpty ? "No Gmail accounts connected." : "All Gmail accounts paused."
            return
        }
        isRefreshingGmail = true
        defer { isRefreshingGmail = false }

        var totalUnread = 0
        var collected: [GmailMessageSummary] = []
        var errors: [String] = []

        for acc in active {
            let secret = (CredentialStore.read(acc.keychainKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !secret.isEmpty else {
                errors.append("\(acc.label): missing password")
                continue
            }
            let result = await Self.fetchGmailUnreadIMAP(account: acc, password: secret)
            if let err = result.error {
                errors.append("\(acc.label): \(err)")
            } else {
                totalUnread += result.unreadCount
                collected.append(contentsOf: result.messages)
            }
        }

        gmailUnreadCount = totalUnread
        gmailMessages = Array(collected.prefix(12))
        if errors.isEmpty {
            gmailLastError = nil
            gmailStatus = "\(active.count) account\(active.count == 1 ? "" : "s") synced · \(totalUnread) unread"
        } else {
            gmailLastError = errors.joined(separator: " · ")
            gmailStatus = errors.joined(separator: " · ")
        }
    }

    /// Unread count + top unread message headers over IMAPS. Strictly read-only: see `GmailIMAPClient`
    /// (EXAMINE + BODY.PEEK), so syncing never marks mail as read in Gmail.
    nonisolated private static func fetchGmailUnreadIMAP(
        account: GmailAccountConfig,
        password: String
    ) async -> (unreadCount: Int, messages: [GmailMessageSummary], error: String?) {
        do {
            let result = try await GmailIMAPClient().fetchUnread(email: account.email, password: password, headerLimit: 4)
            let summaries = result.headers.map { block in
                summary(from: block, account: account, uidValidity: result.uidValidity)
            }
            return (result.unreadUIDs.count, summaries, nil)
        } catch {
            return (0, [], error.localizedDescription)
        }
    }

    nonisolated static func summary(from block: GmailIMAPClient.HeaderBlock, account: GmailAccountConfig, uidValidity: UInt32) -> GmailMessageSummary {
        let headers = GmailMIME.parseHeaders(block.raw)
        let from = GmailMIME.parseAddress(headers["from"] ?? "")
        let replyTo = GmailMIME.parseAddress(headers["reply-to"] ?? "")
        let subject = GmailMIME.decodeEncodedWords(headers["subject"] ?? "").trimmingCharacters(in: .whitespaces)
        return GmailMessageSummary(
            id: "\(account.email)#\(uidValidity)#\(block.uid)",
            accountLabel: account.label,
            accountEmail: account.email,
            from: from.name.isEmpty ? "Unknown Sender" : from.name,
            subject: subject.isEmpty ? "(No subject)" : subject,
            dateText: headers["date"] ?? "",
            uid: block.uid,
            uidValidity: uidValidity,
            fromAddress: from.address,
            replyTo: replyTo.address,
            messageID: headers["message-id"] ?? "",
            references: headers["references"] ?? ""
        )
    }

    // MARK: - Gmail triage (explicit user actions only)

    /// Archive (remove from Inbox) one message. Read state is left alone.
    func archiveGmail(_ message: GmailMessageSummary) async {
        await runGmailAction(.archive, on: message, done: "Archived")
    }

    /// Mark one message read. This is the only path that marks mail read, and only on a tap.
    func markGmailRead(_ message: GmailMessageSummary) async {
        await runGmailAction(.markRead, on: message, done: "Marked read")
    }

    private func runGmailAction(_ action: GmailIMAPClient.Action, on message: GmailMessageSummary, done: String) async {
        guard message.canTriage, !gmailBusyMessageIDs.contains(message.id) else { return }
        guard let account = gmailAccounts.first(where: { $0.email.lowercased() == message.accountEmail.lowercased() }) else { return }
        let secret = (CredentialStore.read(account.keychainKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !secret.isEmpty else {
            gmailActionNote = "\(account.label): missing password"
            return
        }
        gmailBusyMessageIDs.insert(message.id)
        defer { gmailBusyMessageIDs.remove(message.id) }
        do {
            try await GmailIMAPClient().perform(action, email: account.email, password: secret, uid: message.uid, uidValidity: message.uidValidity)
            // Every listed message is unread, and both actions take it off the unread list.
            gmailMessages.removeAll { $0.id == message.id }
            gmailUnreadCount = max(0, gmailUnreadCount - 1)
            gmailActionNote = "\(done): \(message.subject)"
            DiagnosticsLog.append("Gmail \(action.rawValue) uid \(message.uid) in \(account.label)")
        } catch {
            gmailActionNote = "Couldn't \(action == .archive ? "archive" : "mark read"): \(error.localizedDescription)"
            if case GmailIMAPClient.IMAPError.mailboxChanged = error { Task { await refreshAllGmail() } }
            if case GmailIMAPClient.IMAPError.messageNotFound = error { Task { await refreshAllGmail() } }
        }
    }

    /// The readable text of one message. Read-only (EXAMINE + BODY.PEEK): the message stays unread.
    func gmailMessageText(_ message: GmailMessageSummary) async throws -> String {
        guard message.canTriage else { return "" }
        let (account, secret) = try gmailCredentials(for: message)
        return try await GmailIMAPClient().fetchMessageText(email: account.email, password: secret, uid: message.uid, uidValidity: message.uidValidity)
    }

    func rememberDraftTarget(_ message: GmailMessageSummary) {
        gmailDraftTargets[message.id] = message
    }

    func gmailDraftTarget(ref: String) -> GmailMessageSummary? {
        let clean = ref.trimmingCharacters(in: .whitespacesAndNewlines)
        return gmailDraftTargets[clean] ?? gmailMessages.first { $0.id == clean }
    }

    /// Saves a reply to Gmail Drafts, threaded under the original. Never sends.
    func saveGmailReplyDraft(to message: GmailMessageSummary, body: String) async throws {
        let (account, secret) = try gmailCredentials(for: message)
        let ctx = GmailMIME.ReplyContext(
            fromAccount: account.email,
            to: message.replyTo.isEmpty ? message.fromAddress : message.replyTo,
            subject: message.subject,
            messageID: message.messageID,
            references: message.references
        )
        guard !ctx.to.isEmpty else { throw GmailIMAPClient.IMAPError.unsupported("No reply address on that email") }
        try await GmailIMAPClient().saveDraft(email: account.email, password: secret, rfc822: GmailMIME.buildReplyDraft(ctx, body: body))
        DiagnosticsLog.append("Gmail draft saved in \(account.label)")
    }

    private func gmailCredentials(for message: GmailMessageSummary) throws -> (GmailAccountConfig, String) {
        guard let account = gmailAccounts.first(where: { $0.email.lowercased() == message.accountEmail.lowercased() }) else {
            throw GmailIMAPClient.IMAPError.unsupported("That Gmail account is no longer connected")
        }
        let secret = (CredentialStore.read(account.keychainKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !secret.isEmpty else { throw GmailIMAPClient.IMAPError.authenticationFailed("missing password") }
        return (account, secret)
    }

    func gmailSummaryForBrief() -> String {
        guard !gmailAccounts.filter(\.enabled).isEmpty else { return "" }
        if let err = gmailLastError, gmailUnreadCount == 0 {
            return "Gmail check failed: \(err)"
        }
        if gmailUnreadCount == 0 { return "Gmail (\(gmailAccounts.filter(\.enabled).count) connected): Inbox zero (0 unread)." }
        let lines = gmailMessages.prefix(8).map { msg in
            "- [\(msg.accountLabel)] \(msg.from): \(msg.subject)"
        }
        return "Gmail (\(gmailUnreadCount) unread across \(gmailAccounts.filter(\.enabled).count) account(s)):\n" + lines.joined(separator: "\n")
    }

    // MARK: - GitHub Connection

    func detectGHCLI() {
        Task.detached(priority: .utility) {
            for candidate in ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"] where FileManager.default.isExecutableFile(atPath: candidate) {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: candidate)
                proc.arguments = ["auth", "token"]
                let pipe = Pipe()
                proc.standardOutput = pipe
                proc.standardError = FileHandle.nullDevice
                if (try? proc.run()) != nil {
                    proc.waitUntilExit()
                    let token = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    if proc.terminationStatus == 0 && !token.isEmpty {
                        await MainActor.run { [weak self] in
                            self?.connectGitHub(token: token)
                        }
                        return
                    }
                }
            }
        }
    }

    func connectGitHub(token: String) {
        let clean = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        CredentialStore.write(clean, account: "GitHub")
        githubConnected = true
        githubStatus = "Connecting to GitHub…"
        Task { await refreshGitHub() }
    }

    func disconnectGitHub() {
        CredentialStore.write("", account: "GitHub")
        githubConnected = false
        githubUsername = ""
        githubItems = []
        githubUnreadCount = 0
        githubStatus = "GitHub disconnected."
    }

    func refreshGitHub() async {
        let token = (CredentialStore.read("GitHub") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else {
            githubConnected = false
            return
        }
        isRefreshingGitHub = true
        defer { isRefreshingGitHub = false }

        do {
            let userObj = try await Self.githubGET("https://api.github.com/user", token: token) as? [String: Any]
            let login = (userObj?["login"] as? String) ?? ""
            githubUsername = login

            var items: [GitHubItemSummary] = []
            if let notifs = try? await Self.githubGET("https://api.github.com/notifications?per_page=8", token: token) as? [[String: Any]] {
                for n in notifs {
                    let id = (n["id"] as? String) ?? UUID().uuidString
                    let unread = (n["unread"] as? Bool) ?? true
                    let repo = ((n["repository"] as? [String: Any])?["full_name"] as? String) ?? "GitHub"
                    let subj = n["subject"] as? [String: Any]
                    let title = (subj?["title"] as? String) ?? "Notification"
                    let html = URL(string: "https://github.com/\(repo)")
                    items.append(GitHubItemSummary(id: "notif-\(id)", kind: "Notification", repo: repo, title: title, url: html, unread: unread))
                }
            }

            if !login.isEmpty,
               let q = "is:open is:pr involves:\(login)".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let prSearch = try? await Self.githubGET("https://api.github.com/search/issues?q=\(q)&per_page=6", token: token) as? [String: Any],
               let prList = prSearch["items"] as? [[String: Any]] {
                for pr in prList {
                    let id = "\(pr["id"] ?? UUID().uuidString)"
                    let title = (pr["title"] as? String) ?? "Pull Request"
                    let htmlURL = (pr["html_url"] as? String).flatMap(URL.init(string:))
                    let repoURL = (pr["repository_url"] as? String) ?? ""
                    let repoShort = repoURL.components(separatedBy: "/repos/").last ?? "PR"
                    items.append(GitHubItemSummary(id: "pr-\(id)", kind: "PR", repo: repoShort, title: title, url: htmlURL, unread: false))
                }
            }

            githubItems = items
            githubUnreadCount = items.filter(\.unread).count
            githubConnected = true
            let prCount = items.filter { $0.kind == "PR" }.count
            githubStatus = "@\(login.isEmpty ? "connected" : login) · \(githubUnreadCount) unread · \(prCount) open PRs"
        } catch {
            githubStatus = "GitHub error: \(error.localizedDescription)"
        }
    }

    nonisolated private static func githubGET(_ urlStr: String, token: String) async throws -> Any {
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("NotchBuddy", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "NotchBuddyGitHub", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
        }
        return try JSONSerialization.jsonObject(with: data)
    }

    func githubSummaryForBrief() -> String {
        guard githubConnected else { return "" }
        if githubItems.isEmpty { return "GitHub (@\(githubUsername)): 0 unread notifications or open PRs." }
        let lines = githubItems.prefix(8).map { item in
            "- [\(item.kind)] \(item.repo): \(item.title)"
        }
        return "GitHub (@\(githubUsername), \(githubUnreadCount) unread):\n" + lines.joined(separator: "\n")
    }

    // MARK: - MCP (Model Context Protocol) Client Hub

    func addMCPServer(name: String, transport: MCPTransportKind, command: String, argsText: String, endpointURL: String, bearerToken: String) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return }
        let parsedArgs = argsText.split(whereSeparator: \.isWhitespace).map(String.init)
        let server = MCPServerConfig(
            name: cleanName,
            transport: transport,
            command: command.trimmingCharacters(in: .whitespacesAndNewlines),
            args: parsedArgs,
            endpointURL: endpointURL.trimmingCharacters(in: .whitespacesAndNewlines),
            enabled: true
        )
        let cleanToken = bearerToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanToken.isEmpty {
            CredentialStore.write(cleanToken, account: server.keychainKey)
        }
        mcpServers.append(server)
        saveMCPConfigs()
        Task { await discoverMCPTools(for: server.id) }
    }

    func removeMCPServer(_ server: MCPServerConfig) {
        CredentialStore.write("", account: server.keychainKey)
        mcpServers.removeAll { $0.id == server.id }
        saveMCPConfigs()
    }

    func toggleMCPServer(_ server: MCPServerConfig) {
        guard let idx = mcpServers.firstIndex(where: { $0.id == server.id }) else { return }
        mcpServers[idx].enabled.toggle()
        saveMCPConfigs()
    }

    func discoverMCPTools(for serverID: UUID) async {
        guard let idx = mcpServers.firstIndex(where: { $0.id == serverID }) else { return }
        let server = mcpServers[idx]
        let token = CredentialStore.read(server.keychainKey) ?? ""
        isTestingMCP = true
        mcpServers[idx].lastStatus = "Discovering tools…"
        defer { isTestingMCP = false }

        do {
            let tools = try await Self.mcpListTools(server: server, bearerToken: token)
            if let cur = mcpServers.firstIndex(where: { $0.id == serverID }) {
                mcpServers[cur].discoveredTools = tools
                mcpServers[cur].lastStatus = "\(tools.count) tool\(tools.count == 1 ? "" : "s") ready"
                saveMCPConfigs()
            }
        } catch {
            if let cur = mcpServers.firstIndex(where: { $0.id == serverID }) {
                mcpServers[cur].lastStatus = "Error: \(error.localizedDescription)"
                saveMCPConfigs()
            }
        }
    }

    func callMCPTool(buddyToolName: String, arguments: [String: Any]) async -> (output: String, succeeded: Bool) {
        guard let tool = allEnabledMCPTools.first(where: { $0.buddyToolName == buddyToolName }),
              let server = mcpServers.first(where: { $0.id == tool.serverID }) else {
            return ("MCP tool '\(buddyToolName)' not found or disabled.", false)
        }
        let token = CredentialStore.read(server.keychainKey) ?? ""
        let argsData = (try? JSONSerialization.data(withJSONObject: arguments)) ?? Data("{}".utf8)
        do {
            let result = try await Self.mcpCallTool(server: server, toolName: tool.name, argumentsJSONData: argsData, bearerToken: token)
            return (result, true)
        } catch {
            return ("MCP error (\(server.name)/\(tool.name)): \(error.localizedDescription)", false)
        }
    }

    nonisolated private static func mcpListTools(server: MCPServerConfig, bearerToken: String) async throws -> [MCPDiscoveredTool] {
        let resp: [String: Any]
        if server.transport == .http {
            resp = try await mcpHTTPRequest(urlStr: server.endpointURL, method: "tools/list", params: [:], bearerToken: bearerToken)
        } else {
            resp = try await mcpStdioRequest(command: server.command, args: server.args, method: "tools/list", params: [:])
        }
        let result = (resp["result"] as? [String: Any]) ?? resp
        let rawTools = (result["tools"] as? [[String: Any]]) ?? []
        return rawTools.compactMap { t in
            guard let name = t["name"] as? String else { return nil }
            let desc = (t["description"] as? String) ?? "MCP tool \(name)"
            let schemaObj = (t["inputSchema"] as? [String: Any]) ?? ["type": "object", "properties": [:]]
            let schemaData = (try? JSONSerialization.data(withJSONObject: schemaObj)) ?? Data("{\"type\":\"object\",\"properties\":{}}".utf8)
            let schemaStr = String(data: schemaData, encoding: .utf8) ?? "{}"
            return MCPDiscoveredTool(serverID: server.id, serverName: server.name, name: name, description: desc, parametersJSON: schemaStr)
        }
    }

    nonisolated private static func mcpCallTool(
        server: MCPServerConfig,
        toolName: String,
        argumentsJSONData: Data,
        bearerToken: String
    ) async throws -> String {
        let parsedArgs = (try? JSONSerialization.jsonObject(with: argumentsJSONData) as? [String: Any]) ?? [:]
        let params: [String: Any] = ["name": toolName, "arguments": parsedArgs]
        let resp: [String: Any]
        if server.transport == .http {
            resp = try await mcpHTTPRequest(urlStr: server.endpointURL, method: "tools/call", params: params, bearerToken: bearerToken)
        } else {
            resp = try await mcpStdioRequest(command: server.command, args: server.args, method: "tools/call", params: params)
        }
        if let err = resp["error"] as? [String: Any], let msg = err["message"] as? String {
            throw NSError(domain: "NotchBuddyMCP", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        if let result = resp["result"] as? [String: Any], let content = result["content"] as? [[String: Any]] {
            let texts = content.compactMap { $0["text"] as? String }
            if !texts.isEmpty { return String(texts.joined(separator: "\n").prefix(6000)) }
        }
        let data = try JSONSerialization.data(withJSONObject: resp)
        return String((String(data: data, encoding: .utf8) ?? "{}").prefix(6000))
    }

    nonisolated private static func mcpHTTPRequest(
        urlStr: String,
        method: String,
        params: [String: Any],
        bearerToken: String
    ) async throws -> [String: Any] {
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        if !bearerToken.isEmpty {
            req.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }
        let body: [String: Any] = ["jsonrpc": "2.0", "id": 1, "method": method, "params": params]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "NotchBuddyMCP", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return json
        }
        // Handle SSE-wrapped JSON-RPC response (`data: {...}`)
        let text = String(data: data, encoding: .utf8) ?? ""
        for line in text.components(separatedBy: .newlines) where line.hasPrefix("data:") {
            let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if let d = payload.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                return obj
            }
        }
        throw NSError(domain: "NotchBuddyMCP", code: 2, userInfo: [NSLocalizedDescriptionKey: "Invalid MCP JSON-RPC response"])
    }

    nonisolated private static func mcpStdioRequest(
        command: String,
        args: [String],
        method: String,
        params: [String: Any]
    ) async throws -> [String: Any] {
        let initReq: [String: Any] = [
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": ["protocolVersion": "2024-11-05", "capabilities": [:], "clientInfo": ["name": "NotchBuddy", "version": "2.2.0"]]
        ]
        let callReq: [String: Any] = ["jsonrpc": "2.0", "id": 2, "method": method, "params": params]
        let initLine = String(data: try JSONSerialization.data(withJSONObject: initReq), encoding: .utf8)!
        let callLine = String(data: try JSONSerialization.data(withJSONObject: callReq), encoding: .utf8)!
        let stdinPayload = Data("\(initLine)\n{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}\n\(callLine)\n".utf8)

        let responseData: Data = try await Task.detached(priority: .utility) {
            let proc = Process()
            let resolvedCmd: String = {
                if command.hasPrefix("/") { return command }
                for dir in ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "\(NSHomeDirectory())/.local/bin"] {
                    let full = "\(dir)/\(command)"
                    if FileManager.default.isExecutableFile(atPath: full) { return full }
                }
                return "/usr/bin/env"
            }()
            proc.executableURL = URL(fileURLWithPath: resolvedCmd)
            proc.arguments = (resolvedCmd == "/usr/bin/env") ? ([command] + args) : args
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:\(NSHomeDirectory())/.local/bin:\(env["PATH"] ?? "")"
            proc.environment = env

            let inPipe = Pipe()
            let outPipe = Pipe()
            proc.standardInput = inPipe
            proc.standardOutput = outPipe
            proc.standardError = FileHandle.nullDevice

            try proc.run()
            inPipe.fileHandleForWriting.write(stdinPayload)
            try? inPipe.fileHandleForWriting.close()

            let deadline = Date().addingTimeInterval(15)
            while proc.isRunning && Date() < deadline {
                try? await Task.sleep(for: .milliseconds(50))
            }
            if proc.isRunning { proc.terminate() }

            return outPipe.fileHandleForReading.readDataToEndOfFile()
        }.value

        let raw = String(data: responseData, encoding: .utf8) ?? ""
        for line in raw.components(separatedBy: .newlines) {
            let clean = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard clean.hasPrefix("{"),
                  let d = clean.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let id = obj["id"] as? Int, id == 2 else { continue }
            return obj
        }
        throw NSError(domain: "NotchBuddyMCP", code: 3, userInfo: [NSLocalizedDescriptionKey: "No JSON-RPC response from stdio MCP server"])
    }
}
