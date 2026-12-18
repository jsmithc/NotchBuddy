import Foundation
import Network

/// Minimal, strictly read-only IMAP client for the Gmail unread summary.
///
/// Why not `/usr/bin/curl`: curl's IMAP URL fetch always sends `FETCH n BODY[...]`, and a
/// non-PEEK `BODY[...]` fetch sets `\Seen` (RFC 3501 §6.4.5). Every refresh marked the newest
/// unread mail as read in Gmail, then the next refresh took the next four, and so on through the
/// whole inbox. curl has no PEEK option, and its custom `-X` commands drop literal data, so the
/// headers can't be read through it without changing read state.
///
/// This client never changes read state, twice over:
/// - the mailbox is opened with `EXAMINE` (read-only: the server may not change any flags), and
/// - headers are fetched with `BODY.PEEK[...]`, which never sets `\Seen` even on a writable mailbox.
/// It never sends STORE, COPY, MOVE, EXPUNGE or SELECT.
struct GmailIMAPClient: Sendable {
    struct HeaderBlock: Sendable {
        let sequence: Int
        let raw: String
    }

    struct Summary: Sendable {
        let unreadSequenceNumbers: [Int]
        let headers: [HeaderBlock]
    }

    enum IMAPError: Error, LocalizedError {
        case authenticationFailed(String)
        case commandFailed(String)
        case connection(String)
        case timedOut

        var errorDescription: String? {
            switch self {
            case .authenticationFailed: return "Check Gmail App Password (2-Step Verification required)"
            case .commandFailed(let msg): return "IMAP error: \(msg)"
            case .connection(let msg): return msg.isEmpty ? "IMAP connection failed" : msg
            case .timedOut: return "IMAP connection timed out"
            }
        }
    }

    var host: String = "imap.gmail.com"
    var port: UInt16 = 993
    var useTLS: Bool = true
    var timeout: TimeInterval = 12

    /// Count unread mail in INBOX and fetch From/Subject/Date of the newest `headerLimit` unread messages.
    func fetchUnread(email: String, password: String, headerLimit: Int) async throws -> Summary {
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
            return try await session.run(email: email, password: password, headerLimit: headerLimit)
        } catch {
            if session.didTimeOut { throw IMAPError.timedOut }
            throw error
        }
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

    func run(email: String, password: String, headerLimit: Int) async throws -> GmailIMAPClient.Summary {
        try await start()
        let greeting = try await readResponseLine()
        guard greeting.uppercased().hasPrefix("* OK") || greeting.uppercased().hasPrefix("* PREAUTH") else {
            throw GmailIMAPClient.IMAPError.connection("Unexpected IMAP greeting")
        }

        do {
            _ = try await command("LOGIN \(quote(email)) \(quote(password))")
        } catch GmailIMAPClient.IMAPError.commandFailed(let msg) {
            throw GmailIMAPClient.IMAPError.authenticationFailed(msg)
        }

        // EXAMINE, never SELECT: a read-only open, so no fetch can touch \Seen.
        _ = try await command("EXAMINE INBOX")

        let searchLines = try await command("SEARCH UNSEEN")
        let unread = searchLines
            .filter { $0.uppercased().hasPrefix("* SEARCH") }
            .flatMap { $0.dropFirst(8).split(separator: " ").compactMap { Int($0) } }
            .sorted()

        var headers: [GmailIMAPClient.HeaderBlock] = []
        let newest = Array(unread.suffix(max(0, headerLimit)).reversed())
        if !newest.isEmpty {
            let set = newest.map(String.init).joined(separator: ",")
            let fetchLines = try await command("FETCH \(set) BODY.PEEK[HEADER.FIELDS (FROM SUBJECT DATE)]")
            var bySeq: [Int: String] = [:]
            for line in fetchLines {
                // `* 12 FETCH (BODY[HEADER.FIELDS (FROM SUBJECT DATE)] {85}\r\n<headers>)`
                let parts = line.split(separator: " ", maxSplits: 3)
                guard parts.count >= 3, parts[0] == "*", parts[2].uppercased() == "FETCH",
                      let seq = Int(parts[1]) else { continue }
                if let start = line.range(of: "}\r\n") {
                    bySeq[seq] = String(line[start.upperBound...])
                }
            }
            headers = newest.compactMap { seq in bySeq[seq].map { .init(sequence: seq, raw: $0) } }
        }

        _ = try? await command("LOGOUT")
        return .init(unreadSequenceNumbers: unread, headers: headers)
    }

    // MARK: Protocol

    /// Sends a tagged command and returns its untagged responses, literals inlined.
    private func command(_ text: String) async throws -> [String] {
        tagCounter += 1
        let tag = String(format: "N%03d", tagCounter)
        try await send(Data("\(tag) \(text)\r\n".utf8))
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

    private func quote(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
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
