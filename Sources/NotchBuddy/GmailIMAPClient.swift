import Foundation
import Network

/// Minimal IMAP client for Gmail: the unread summary, reading one message, and the triage actions
/// the user taps in the notch (archive, mark read, save a reply draft).
///
/// Why not `/usr/bin/curl`: curl's IMAP URL fetch always sends `FETCH n BODY[...]`, and a
/// non-PEEK `BODY[...]` fetch sets `\Seen` (RFC 3501 §6.4.5). Every refresh marked the newest
/// unread mail as read in Gmail, then the next refresh took the next four, and so on through the
/// whole inbox. curl has no PEEK option, and its custom `-X` commands drop literal data, so the
/// headers can't be read through it without changing read state.
///
/// Read paths (`fetchUnread`, `fetchMessageText`) never change read state, twice over:
/// - the mailbox is opened with `EXAMINE` (read-only: the server may not change any flags), and
/// - everything is fetched with `BODY.PEEK[...]`, which never sets `\Seen` even on a writable mailbox.
/// They never send STORE, COPY, MOVE, APPEND, EXPUNGE or SELECT.
///
/// Write paths run only from an explicit user action, and each touches exactly one message:
/// - `markRead`: `SELECT INBOX` + `UID STORE <uid> +FLAGS.SILENT (\Seen)`.
/// - `archive`: `SELECT INBOX` + `UID STORE <uid> -X-GM-LABELS (\Inbox)`, Gmail's own archive: the
///   message keeps its read state and stays in All Mail.
/// - `saveDraft`: `APPEND` to the mailbox flagged `\Drafts`. Nothing is ever sent.
/// Every write checks `UIDVALIDITY` first, so a stale UID can never hit a different message.
/// No path sends EXPUNGE, DELETE, COPY or MOVE.
struct GmailIMAPClient: Sendable {
    struct HeaderBlock: Sendable {
        let uid: Int
        let raw: String
    }

    struct Summary: Sendable {
        let uidValidity: UInt32
        let unreadUIDs: [Int]
        let headers: [HeaderBlock]
    }

    enum Action: String, Sendable {
        case markRead
        case archive
    }

    enum IMAPError: Error, LocalizedError {
        case authenticationFailed(String)
        case commandFailed(String)
        case connection(String)
        case timedOut
        case mailboxChanged
        case messageNotFound
        case unsupported(String)

        var errorDescription: String? {
            switch self {
            case .authenticationFailed: return "Check Gmail App Password (2-Step Verification required)"
            case .commandFailed(let msg): return "IMAP error: \(msg)"
            case .connection(let msg): return msg.isEmpty ? "IMAP connection failed" : msg
            case .timedOut: return "IMAP connection timed out"
            case .mailboxChanged: return "Inbox changed since the last sync. Refresh and try again."
            case .messageNotFound: return "That email is no longer in the inbox."
            case .unsupported(let msg): return msg
            }
        }
    }

    var host: String = "imap.gmail.com"
    var port: UInt16 = 993
    var useTLS: Bool = true
    var timeout: TimeInterval = 12

    /// Count unread mail in INBOX and fetch the headers of the newest `headerLimit` unread messages.
    func fetchUnread(email: String, password: String, headerLimit: Int) async throws -> Summary {
        try await withSession(email: email, password: password) { session in
            try await session.fetchUnread(headerLimit: headerLimit)
        }
    }

    /// The readable text of one message (plain text preferred, HTML stripped otherwise), read with
    /// EXAMINE + BODY.PEEK so the message stays unread.
    func fetchMessageText(email: String, password: String, uid: Int, uidValidity: UInt32, maxBytes: Int = 60_000) async throws -> String {
        try await withSession(email: email, password: password) { session in
            try await session.fetchMessageText(uid: uid, uidValidity: uidValidity, maxBytes: maxBytes)
        }
    }

    /// Mark read or archive exactly one INBOX message. Only call this from an explicit user action.
    func perform(_ action: Action, email: String, password: String, uid: Int, uidValidity: UInt32) async throws {
        try await withSession(email: email, password: password) { session in
            try await session.perform(action, uid: uid, uidValidity: uidValidity)
        }
    }

    /// Save an RFC 5322 message to Gmail's Drafts mailbox. Never sends it.
    func saveDraft(email: String, password: String, rfc822: String) async throws {
        try await withSession(email: email, password: password) { session in
            try await session.saveDraft(rfc822: rfc822)
        }
    }

    private func withSession<T: Sendable>(
        email: String,
        password: String,
        _ body: @Sendable (Session) async throws -> T
    ) async throws -> T {
        let session = Session(host: host, port: port, useTLS: useTLS)
        let watchdog = Task { [timeout] in
            try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
            if !Task.isCancelled { session.timeOut() }
        }
        defer {
            watchdog.cancel()
            session.close()
        }
        do {
            try await session.open(email: email, password: password)
            let result = try await body(session)
            _ = try? await session.command("LOGOUT")
            return result
        } catch {
            if session.didTimeOut { throw IMAPError.timedOut }
            throw error
        }
    }
}

// MARK: - Response parsing (pure, verified in --verify-gmail)

enum GmailIMAPParsing {
    /// `* OK [UIDVALIDITY 3857529045] UIDs valid` → 3857529045
    static func uidValidity(in lines: [String]) -> UInt32? {
        for line in lines {
            guard let range = line.range(of: "[UIDVALIDITY ", options: .caseInsensitive) else { continue }
            let digits = line[range.upperBound...].prefix { $0.isNumber }
            if let value = UInt32(digits) { return value }
        }
        return nil
    }

    /// `* SEARCH 4 9 12` → [4, 9, 12]
    static func searchResults(in lines: [String]) -> [Int] {
        lines
            .filter { $0.uppercased().hasPrefix("* SEARCH") }
            .flatMap { $0.dropFirst(8).split(separator: " ").compactMap { Int($0) } }
            .sorted()
    }

    /// `* 12 FETCH (UID 345 BODY[...] {85}\r\n<data>)` → [345: "<data>"]. The UID is looked for
    /// only outside the literal (before it, or after it as some servers order it), so message
    /// content can never be mistaken for it.
    static func fetchLiteralsByUID(in lines: [String]) -> [Int: String] {
        var out: [Int: String] = [:]
        for line in lines {
            let parts = line.split(separator: " ", maxSplits: 3)
            guard parts.count >= 3, parts[0] == "*", parts[2].uppercased() == "FETCH" else { continue }
            let bytes = Array(line.utf8)
            guard let marker = line.range(of: "}\r\n"),
                  let open = line[..<marker.lowerBound].lastIndex(of: "{"),
                  let length = Int(line[line.index(after: open)..<marker.lowerBound]) else { continue }
            let prefix = String(line[..<open])
            let start = line.utf8.distance(from: line.startIndex, to: marker.upperBound)
            let end = min(bytes.count, start + max(0, length))
            let literal = String(decoding: bytes[start..<end], as: UTF8.self)
            let trailer = String(decoding: bytes[end...], as: UTF8.self)
            guard let uid = uidItem(in: prefix) ?? uidItem(in: trailer) else { continue }
            out[uid] = literal
        }
        return out
    }

    private static func uidItem(in text: String) -> Int? {
        let upper = text.uppercased()
        var search = upper.startIndex..<upper.endIndex
        while let r = upper.range(of: "UID ", range: search) {
            // Must be a whole item: preceded by `(` or a space, not e.g. `XUID `.
            let okBefore = r.lowerBound == upper.startIndex || " (".contains(upper[upper.index(before: r.lowerBound)])
            let digits = upper[r.upperBound...].prefix { $0.isNumber }
            if okBefore, let uid = Int(digits) { return uid }
            search = r.upperBound..<upper.endIndex
        }
        return nil
    }

    /// Finds the mailbox name flagged `\Drafts` in `LIST` output (special-use, RFC 6154). Gmail
    /// localizes the name (`[Gmail]/Drafts`, `[Google Mail]/Entwürfe`…), so never hard-code it.
    static func draftsMailbox(in lines: [String]) -> String? {
        for line in lines where line.uppercased().hasPrefix("* LIST") && line.range(of: "\\Drafts", options: .caseInsensitive) != nil {
            // `* LIST (\HasNoChildren \Drafts) "/" "[Gmail]/Drafts"`
            if line.hasSuffix("\""), let open = line.dropLast().lastIndex(of: "\"") {
                let name = String(line[line.index(after: open)..<line.index(before: line.endIndex)])
                return name.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\\\", with: "\\")
            }
            if let last = line.split(separator: " ").last { return String(last) }
        }
        return nil
    }

    static func quote(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}

// MARK: - Session

private final class Session: @unchecked Sendable {
    private let connection: NWConnection
    private var buffer = Data()
    private var tagCounter = 0
    private let lock = NSLock()
    private var timedOut = false

    var didTimeOut: Bool { lock.withLock { timedOut } }

    init(host: String, port: UInt16, useTLS: Bool) {
        let params: NWParameters = useTLS ? .tls : .tcp
        connection = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port) ?? 993, using: params)
    }

    func timeOut() {
        lock.withLock { timedOut = true }
        connection.cancel()
    }

    func close() {
        connection.cancel()
    }

    func open(email: String, password: String) async throws {
        try await start()
        let greeting = try await readResponseLine()
        guard greeting.uppercased().hasPrefix("* OK") || greeting.uppercased().hasPrefix("* PREAUTH") else {
            throw GmailIMAPClient.IMAPError.connection("Unexpected IMAP greeting")
        }
        do {
            _ = try await command("LOGIN \(GmailIMAPParsing.quote(email)) \(GmailIMAPParsing.quote(password))")
        } catch GmailIMAPClient.IMAPError.commandFailed(let msg) {
            throw GmailIMAPClient.IMAPError.authenticationFailed(msg)
        }
    }

    // MARK: Read-only

    /// EXAMINE, never SELECT: a read-only open, so no fetch can touch \Seen.
    private func examineInbox() async throws -> UInt32 {
        let lines = try await command("EXAMINE INBOX")
        return GmailIMAPParsing.uidValidity(in: lines) ?? 0
    }

    func fetchUnread(headerLimit: Int) async throws -> GmailIMAPClient.Summary {
        let validity = try await examineInbox()
        let unread = GmailIMAPParsing.searchResults(in: try await command("UID SEARCH UNSEEN"))

        var headers: [GmailIMAPClient.HeaderBlock] = []
        let newest = Array(unread.suffix(max(0, headerLimit)).reversed())
        if !newest.isEmpty {
            let set = newest.map(String.init).joined(separator: ",")
            let lines = try await command("UID FETCH \(set) (UID BODY.PEEK[HEADER.FIELDS (FROM REPLY-TO SUBJECT DATE MESSAGE-ID REFERENCES)])")
            let byUID = GmailIMAPParsing.fetchLiteralsByUID(in: lines)
            headers = newest.compactMap { uid in byUID[uid].map { .init(uid: uid, raw: $0) } }
        }
        return .init(uidValidity: validity, unreadUIDs: unread, headers: headers)
    }

    func fetchMessageText(uid: Int, uidValidity: UInt32, maxBytes: Int) async throws -> String {
        let validity = try await examineInbox()
        guard validity == uidValidity else { throw GmailIMAPClient.IMAPError.mailboxChanged }
        let headLines = try await command("UID FETCH \(uid) (UID BODY.PEEK[HEADER.FIELDS (CONTENT-TYPE CONTENT-TRANSFER-ENCODING)])")
        guard let head = GmailIMAPParsing.fetchLiteralsByUID(in: headLines)[uid] else {
            throw GmailIMAPClient.IMAPError.messageNotFound
        }
        let bodyLines = try await command("UID FETCH \(uid) (UID BODY.PEEK[TEXT]<0.\(max(1, maxBytes))>)")
        let body = GmailIMAPParsing.fetchLiteralsByUID(in: bodyLines)[uid] ?? ""
        return GmailMIME.readableText(headers: head, body: body)
    }

    // MARK: Writes (explicit user actions only)

    func perform(_ action: GmailIMAPClient.Action, uid: Int, uidValidity: UInt32) async throws {
        let selectLines = try await command("SELECT INBOX")
        guard GmailIMAPParsing.uidValidity(in: selectLines) == uidValidity else {
            throw GmailIMAPClient.IMAPError.mailboxChanged
        }
        // Make sure the UID is still in INBOX before touching it.
        guard GmailIMAPParsing.searchResults(in: try await command("UID SEARCH UID \(uid)")).contains(uid) else {
            throw GmailIMAPClient.IMAPError.messageNotFound
        }
        switch action {
        case .markRead:
            _ = try await command("UID STORE \(uid) +FLAGS.SILENT (\\Seen)")
        case .archive:
            let caps = try await command("CAPABILITY").joined(separator: " ").uppercased()
            guard caps.contains("X-GM-EXT-1") else {
                throw GmailIMAPClient.IMAPError.unsupported("Archive needs a Gmail account")
            }
            _ = try await command("UID STORE \(uid) -X-GM-LABELS (\\Inbox)")
        }
    }

    func saveDraft(rfc822: String) async throws {
        let listLines = try await command("LIST \"\" \"*\"")
        guard let drafts = GmailIMAPParsing.draftsMailbox(in: listLines) else {
            throw GmailIMAPClient.IMAPError.unsupported("Couldn't find the Gmail Drafts folder")
        }
        _ = try await commandWithLiteral("APPEND \(GmailIMAPParsing.quote(drafts)) (\\Draft \\Seen)", literal: Data(rfc822.utf8))
    }

    // MARK: Protocol

    /// Sends a tagged command and returns its untagged responses, literals inlined.
    func command(_ text: String) async throws -> [String] {
        let tag = nextTag()
        try await send(Data("\(tag) \(text)\r\n".utf8))
        return try await readUntilTagged(tag)
    }

    /// Sends `<command> {n}`, waits for the server's `+` continuation, then sends the literal.
    private func commandWithLiteral(_ text: String, literal: Data) async throws -> [String] {
        let tag = nextTag()
        try await send(Data("\(tag) \(text) {\(literal.count)}\r\n".utf8))
        while true {
            let line = try await readResponseLine()
            if line.hasPrefix("+") { break }
            if line.hasPrefix("\(tag) ") {
                throw GmailIMAPClient.IMAPError.commandFailed(String(line.dropFirst(tag.count + 1)))
            }
        }
        var payload = literal
        payload.append(contentsOf: [0x0D, 0x0A])
        try await send(payload)
        return try await readUntilTagged(tag)
    }

    private func nextTag() -> String {
        tagCounter += 1
        return String(format: "N%03d", tagCounter)
    }

    private func readUntilTagged(_ tag: String) async throws -> [String] {
        var untagged: [String] = []
        while true {
            let line = try await readResponseLine()
            if line.hasPrefix("\(tag) ") {
                let status = line.dropFirst(tag.count + 1)
                if status.uppercased().hasPrefix("OK") { return untagged }
                throw GmailIMAPClient.IMAPError.commandFailed(String(status))
            }
            if line.hasPrefix("+") { continue }
            untagged.append(line)
        }
    }

    /// Reads one logical IMAP response line: a CRLF-terminated line, plus any `{n}` literal and the
    /// rest of the line after it.
    private func readResponseLine() async throws -> String {
        var result = Data()
        while true {
            let line = try await readLine()
            result.append(line)
            guard let literal = literalLength(of: line) else { break }
            result.append(contentsOf: [0x0D, 0x0A])
            result.append(try await readBytes(literal))
        }
        return String(decoding: result, as: UTF8.self)
    }

    private func literalLength(of line: Data) -> Int? {
        guard line.last == UInt8(ascii: "}"), let open = line.lastIndex(of: UInt8(ascii: "{")) else { return nil }
        let digits = line[line.index(after: open)..<line.index(before: line.endIndex)]
        return Int(String(decoding: digits, as: UTF8.self))
    }

    private func readLine() async throws -> Data {
        while true {
            if let crlf = buffer.firstRange(of: Data([0x0D, 0x0A])) {
                let line = buffer[buffer.startIndex..<crlf.lowerBound]
                buffer.removeSubrange(buffer.startIndex..<crlf.upperBound)
                return Data(line)
            }
            try await receiveMore()
        }
    }

    private func readBytes(_ count: Int) async throws -> Data {
        while buffer.count < count { try await receiveMore() }
        let chunk = buffer.prefix(count)
        buffer.removeFirst(count)
        return Data(chunk)
    }

    // MARK: Transport

    private func start() async throws {
        let once = ResumeOnce()
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    once.run { cont.resume() }
                case .failed(let err):
                    once.run { cont.resume(throwing: GmailIMAPClient.IMAPError.connection(err.localizedDescription)) }
                case .waiting(let err):
                    once.run { cont.resume(throwing: GmailIMAPClient.IMAPError.connection(err.localizedDescription)) }
                case .cancelled:
                    once.run { cont.resume(throwing: GmailIMAPClient.IMAPError.connection("IMAP connection cancelled")) }
                default:
                    break
                }
            }
            connection.start(queue: .global(qos: .utility))
        }
    }

    private func send(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            connection.send(content: data, completion: .contentProcessed { err in
                if let err { cont.resume(throwing: GmailIMAPClient.IMAPError.connection(err.localizedDescription)) }
                else { cont.resume() }
            })
        }
    }

    private func receiveMore() async throws {
        let chunk: Data = try await withCheckedThrowingContinuation { cont in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, isComplete, err in
                if let data, !data.isEmpty { cont.resume(returning: data) }
                else if let err { cont.resume(throwing: GmailIMAPClient.IMAPError.connection(err.localizedDescription)) }
                else if isComplete { cont.resume(throwing: GmailIMAPClient.IMAPError.connection("IMAP server closed the connection")) }
                else { cont.resume(returning: Data()) }
            }
        }
        buffer.append(chunk)
    }
}

private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    func run(_ body: () -> Void) {
        let first = lock.withLock { () -> Bool in
            if done { return false }
            done = true
            return true
        }
        if first { body() }
    }
}
