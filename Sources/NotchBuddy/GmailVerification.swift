import Foundation
import Network

/// `--verify-gmail`: MIME helpers plus the IMAP client against a local scripted server, checking the
/// exact commands each path sends. Sync and reading must never send a write command; each triage
/// action must send exactly its one write, and nothing ever sends EXPUNGE.
@MainActor enum GmailVerification {
    static func run() -> Bool {
        verifyMIME()
        print("PASS: Gmail MIME — headers, encoded words, multipart/QP/base64 text, HTML strip, quoted history, reply draft")
        verifyParsing()
        print("PASS: Gmail IMAP parsing — UIDVALIDITY, SEARCH, FETCH literals by UID (before or after), Drafts mailbox")

        var done = false
        var ok = false
        Task { @MainActor in
            ok = await verifyClient()
            done = true
        }
        let deadline = Date().addingTimeInterval(60)
        while !done && Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
        precondition(done, "Gmail IMAP verification timed out")
        precondition(ok, "Gmail IMAP verification failed")
        print("PASS: Gmail IMAP client — sync and read are EXAMINE + PEEK only; mark read, archive and draft each send one write; stale UIDVALIDITY refuses; no EXPUNGE")
        return true
    }

    private static func verifyMIME() {
        let raw = "From: =?UTF-8?B?TWF5YSBMw61u?= <maya@example.com>\r\nSubject: =?UTF-8?Q?Q2_roadmap_=E2=80=94?=\r\n =?UTF-8?Q?_deck?=\r\nMessage-ID: <abc@mail.example.com>\r\nReply-To: team@example.com\r\n"
        let headers = GmailMIME.parseHeaders(raw)
        precondition(GmailMIME.decodeEncodedWords(headers["subject"] ?? "") == "Q2 roadmap — deck")
        let from = GmailMIME.parseAddress(headers["from"] ?? "")
        precondition(from.name == "Maya Lín" && from.address == "maya@example.com")
        precondition(GmailMIME.parseAddress(headers["reply-to"] ?? "").address == "team@example.com")
        precondition(headers["message-id"] == "<abc@mail.example.com>")

        let multipart = """
        --b1\r
        Content-Type: text/plain; charset="utf-8"\r
        Content-Transfer-Encoding: quoted-printable\r
        \r
        Hi Jack,\r
        Can we move the call to 3pm? Caf=C3=A9 on me.\r
        \r
        On Tue, Dec 16, 2026 at 9:00 AM Jack wrote:\r
        > old text\r
        --b1\r
        Content-Type: text/html; charset="utf-8"\r
        \r
        <p>HTML version</p>\r
        --b1--\r
        """
        let text = GmailMIME.readableText(headers: "Content-Type: multipart/alternative; boundary=\"b1\"\r\n", body: multipart)
        precondition(text.contains("Can we move the call to 3pm? Café on me."), text)
        precondition(!text.contains("old text") && !text.contains("HTML version"), text)

        let htmlOnly = GmailMIME.readableText(
            headers: "Content-Type: text/html; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n",
            body: Data("<html><style>p{}</style><p>Hello&nbsp;<b>there</b></p><br>Bye</html>".utf8).base64EncodedString(options: .lineLength76Characters)
        )
        precondition(htmlOnly == "Hello there\n\nBye", htmlOnly)
        let latin1 = GmailMIME.readableText(headers: "Content-Type: text/plain; charset=iso-8859-1\r\nContent-Transfer-Encoding: quoted-printable\r\n", body: "Gr=FC=DFe")
        precondition(latin1 == "Grüße", latin1)

        let ctx = GmailMIME.ReplyContext(fromAccount: "jack@gmail.com", to: "maya@example.com\r\nBcc: evil@example.com", subject: "Café plans", messageID: "<abc@mail.example.com>", references: "<root@mail.example.com>")
        let draft = GmailMIME.buildReplyDraft(ctx, body: "Sounds good,\nsee you then.")
        let draftHead = String(draft[..<draft.range(of: "\r\n\r\n")!.lowerBound])
        precondition(!draftHead.contains("\r\nBcc:"), "header injection")
        precondition(draftHead.contains("In-Reply-To: <abc@mail.example.com>"))
        precondition(draftHead.contains("References: <root@mail.example.com> <abc@mail.example.com>"))
        precondition(draftHead.contains("Subject: =?UTF-8?B?"))
        let draftBody = String(draft[draft.range(of: "\r\n\r\n")!.upperBound...])
        precondition(String(data: GmailMIME.decodeBase64(draftBody) ?? Data(), encoding: .utf8) == "Sounds good,\r\nsee you then.")
        precondition(GmailMIME.replySubject("RE: hi") == "RE: hi" && GmailMIME.replySubject("hi") == "Re: hi")
    }

    private static func verifyParsing() {
        precondition(GmailIMAPParsing.uidValidity(in: ["* 3 EXISTS", "* OK [UIDVALIDITY 3857529045] UIDs valid"]) == 3857529045)
        precondition(GmailIMAPParsing.searchResults(in: ["* SEARCH 12 4 9"]) == [4, 9, 12])
        precondition(GmailIMAPParsing.searchResults(in: ["* SEARCH"]).isEmpty)
        let before = "* 2 FETCH (UID 345 BODY[HEADER.FIELDS (FROM)] {13}\r\nFrom: a@b.c\r\n)"
        let after = "* 3 FETCH (BODY[HEADER.FIELDS (FROM)] {20}\r\nSubject: UID 999\r\n\r\n UID 346)"
        let parsed = GmailIMAPParsing.fetchLiteralsByUID(in: [before, after])
        precondition(parsed[345] == "From: a@b.c\r\n", "\(parsed)")
        precondition(parsed[346] == "Subject: UID 999\r\n\r\n" && parsed[999] == nil, "\(parsed)")
        let list = [
            #"* LIST (\HasNoChildren) "/" "INBOX""#,
            #"* LIST (\All \HasNoChildren) "/" "[Gmail]/All Mail""#,
            #"* LIST (\Drafts \HasNoChildren) "/" "[Google Mail]/Entwürfe""#
        ]
        precondition(GmailIMAPParsing.draftsMailbox(in: list) == "[Google Mail]/Entwürfe")
    }

    private static func verifyClient() async -> Bool {
        let server = FakeIMAPServer()
        guard let port = await server.start() else { print("FAIL: fake IMAP server did not start"); return false }
        defer { server.stop() }
        let client = GmailIMAPClient(host: "127.0.0.1", port: port, useTLS: false, timeout: 10)
        let writes = ["STORE", "SELECT", "APPEND", "EXPUNGE", "COPY", "MOVE", "DELETE", "CLOSE"]
        func sent(_ word: String, in cmds: [String]) -> Bool {
            cmds.contains { $0.uppercased().split(separator: " ").dropFirst().contains { $0 == Substring(word) } }
        }

        do {
            // Sync: read-only.
            server.reset()
            let summary = try await client.fetchUnread(email: "jack@gmail.com", password: "app pass", headerLimit: 4)
            precondition(summary.uidValidity == 777 && summary.unreadUIDs == [340, 345])
            precondition(summary.headers.map(\.uid) == [345, 340], "\(summary.headers.map(\.uid))")
            let account = GmailAccountConfig(label: "Personal", email: "jack@gmail.com")
            let first = ExternalConnectionsController.summary(from: summary.headers[0], account: account, uidValidity: summary.uidValidity)
            precondition(first.subject == "Lunch?" && first.from == "Maya Lin" && first.fromAddress == "maya@example.com")
            precondition(first.messageID == "<m345@example.com>" && first.canTriage && first.id == "jack@gmail.com#777#345")
            var cmds = server.commands
            precondition(cmds.contains { $0.contains("EXAMINE INBOX") } && cmds.contains { $0.contains("BODY.PEEK[HEADER.FIELDS") })
            precondition(!writes.contains { sent($0, in: cmds) }, "sync sent a write: \(cmds)")

            // Reading one email for a draft: read-only.
            server.reset()
            let text = try await client.fetchMessageText(email: "jack@gmail.com", password: "app pass", uid: 345, uidValidity: 777)
            precondition(text == "Want to grab lunch tomorrow?", text)
            cmds = server.commands
            precondition(cmds.contains { $0.contains("BODY.PEEK[TEXT]") })
            precondition(!writes.contains { sent($0, in: cmds) }, "read sent a write: \(cmds)")

            // Mark read: one STORE +FLAGS \Seen on that UID.
            server.reset()
            try await client.perform(.markRead, email: "jack@gmail.com", password: "app pass", uid: 345, uidValidity: 777)
            cmds = server.commands
            precondition(cmds.filter { $0.contains("STORE") }.count == 1)
            precondition(cmds.contains { $0.hasSuffix("UID STORE 345 +FLAGS.SILENT (\\Seen)") }, "\(cmds)")
            precondition(!sent("EXPUNGE", in: cmds) && !sent("CLOSE", in: cmds))

            // Archive: remove the Inbox label only; read state untouched.
            server.reset()
            try await client.perform(.archive, email: "jack@gmail.com", password: "app pass", uid: 345, uidValidity: 777)
            cmds = server.commands
            precondition(cmds.filter { $0.contains("STORE") }.count == 1)
            precondition(cmds.contains { $0.hasSuffix("UID STORE 345 -X-GM-LABELS (\\Inbox)") }, "\(cmds)")
            precondition(!cmds.contains { $0.contains("\\Seen") } && !sent("EXPUNGE", in: cmds))

            // A stale UIDVALIDITY refuses before any STORE.
            server.reset()
            do {
                try await client.perform(.archive, email: "jack@gmail.com", password: "app pass", uid: 345, uidValidity: 111)
                preconditionFailure("stale UIDVALIDITY should fail")
            } catch GmailIMAPClient.IMAPError.mailboxChanged {}
            precondition(!server.commands.contains { $0.contains("STORE") })

            // A UID that left the inbox refuses before any STORE.
            server.reset()
            do {
                try await client.perform(.markRead, email: "jack@gmail.com", password: "app pass", uid: 999, uidValidity: 777)
                preconditionFailure("missing UID should fail")
            } catch GmailIMAPClient.IMAPError.messageNotFound {}
            precondition(!server.commands.contains { $0.contains("STORE") })

            // Draft: APPEND to the special-use Drafts mailbox, nothing sent.
            server.reset()
            let draft = GmailMIME.buildReplyDraft(.init(fromAccount: "jack@gmail.com", to: "maya@example.com", subject: "Lunch?", messageID: "<m345@example.com>", references: ""), body: "Yes!")
            try await client.saveDraft(email: "jack@gmail.com", password: "app pass", rfc822: draft)
            cmds = server.commands
            precondition(cmds.contains { $0.contains(#"APPEND "[Gmail]/Drafts" (\Draft \Seen) {"#) }, "\(cmds)")
            precondition(server.lastLiteral == draft)
            precondition(!sent("STORE", in: cmds) && !sent("EXPUNGE", in: cmds))
        } catch {
            print("FAIL: \(error.localizedDescription) · commands: \(server.commands)")
            return false
        }
        return true
    }
}

/// A tiny scripted IMAP server on localhost, recording every command it receives.
private final class FakeIMAPServer: @unchecked Sendable {
    private let lock = NSLock()
    private var listener: NWListener?
    private var received: [String] = []
    private var literal: String?
    private let queue = DispatchQueue(label: "fake-imap")

    var commands: [String] { lock.withLock { received } }
    var lastLiteral: String? { lock.withLock { literal } }
    func reset() { lock.withLock { received = []; literal = nil } }

    func start() async -> UInt16? {
        guard let listener = try? NWListener(using: .tcp, on: .any) else { return nil }
        self.listener = listener
        listener.newConnectionHandler = { [weak self] conn in self?.serve(conn) }
        return await withCheckedContinuation { cont in
            let once = OnceFlag()
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready: if once.take() { cont.resume(returning: self.listener?.port?.rawValue) }
                case .failed, .cancelled: if once.take() { cont.resume(returning: nil) }
                default: break
                }
            }
            listener.start(queue: queue)
        }
    }

    func stop() { listener?.cancel() }

    private func serve(_ conn: NWConnection) {
        conn.start(queue: queue)
        let state = ConnState()
        send(conn, "* OK [CAPABILITY IMAP4rev1 X-GM-EXT-1] Fake ready\r\n")
        receive(conn, state)
    }

    private final class ConnState: @unchecked Sendable {
        var buffer = Data()
        var pendingLiteral: (tag: String, command: String, bytes: Int)?
        var selected = false
    }

    private func receive(_ conn: NWConnection, _ state: ConnState) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, done, err in
            guard let self else { return }
            if let data { state.buffer.append(data) }
            self.process(conn, state)
            if !done && err == nil { self.receive(conn, state) }
        }
    }

    private func process(_ conn: NWConnection, _ state: ConnState) {
        while true {
            if let pending = state.pendingLiteral {
                guard state.buffer.count >= pending.bytes + 2 else { return }
                let lit = String(decoding: state.buffer.prefix(pending.bytes), as: UTF8.self)
                state.buffer.removeFirst(pending.bytes + 2)
                state.pendingLiteral = nil
                lock.withLock { literal = lit }
                send(conn, "\(pending.tag) OK APPEND completed\r\n")
                continue
            }
            guard let crlf = state.buffer.firstRange(of: Data([0x0D, 0x0A])) else { return }
            let line = String(decoding: state.buffer[state.buffer.startIndex..<crlf.lowerBound], as: UTF8.self)
            state.buffer.removeSubrange(state.buffer.startIndex..<crlf.upperBound)
            lock.withLock { received.append(line) }
            let parts = line.split(separator: " ", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let tag = String(parts[0])
            let cmd = String(parts[1])
            if line.hasSuffix("}"), let open = line.lastIndex(of: "{"), let n = Int(line[line.index(after: open)..<line.index(before: line.endIndex)]) {
                state.pendingLiteral = (tag, cmd, n)
                send(conn, "+ Ready for literal data\r\n")
                continue
            }
            send(conn, respond(tag: tag, command: cmd, state: state))
        }
    }

    private func literalFetch(seq: Int, uid: Int, item: String, data: String) -> String {
        "* \(seq) FETCH (UID \(uid) \(item) {\(data.utf8.count)}\r\n\(data))\r\n"
    }

    private func respond(tag: String, command: String, state: ConnState) -> String {
        let upper = command.uppercased()
        let headers: [Int: String] = [
            345: "From: Maya Lin <maya@example.com>\r\nSubject: Lunch?\r\nDate: Thu, 17 Dec 2026 10:00:00 -0500\r\nMessage-ID: <m345@example.com>\r\n\r\n",
            340: "From: news@example.com\r\nSubject: Weekly digest\r\n\r\n"
        ]
        if upper.hasPrefix("LOGIN") { return "\(tag) OK LOGIN completed\r\n" }
        if upper.hasPrefix("LOGOUT") { return "* BYE\r\n\(tag) OK LOGOUT completed\r\n" }
        if upper.hasPrefix("CAPABILITY") { return "* CAPABILITY IMAP4rev1 X-GM-EXT-1 UIDPLUS\r\n\(tag) OK\r\n" }
        if upper.hasPrefix("EXAMINE INBOX") || upper.hasPrefix("SELECT INBOX") {
            state.selected = true
            return "* 3 EXISTS\r\n* OK [UIDVALIDITY 777] UIDs valid\r\n\(tag) OK [\(upper.hasPrefix("EXAMINE") ? "READ-ONLY" : "READ-WRITE")] done\r\n"
        }
        if upper == "UID SEARCH UNSEEN" { return "* SEARCH 345 340\r\n\(tag) OK SEARCH completed\r\n" }
        if upper.hasPrefix("UID SEARCH UID ") {
            let uid = Int(upper.dropFirst("UID SEARCH UID ".count)) ?? 0
            return (headers[uid] != nil ? "* SEARCH \(uid)\r\n" : "* SEARCH\r\n") + "\(tag) OK SEARCH completed\r\n"
        }
        if upper.hasPrefix("UID FETCH 345,340 ") {
            return literalFetch(seq: 3, uid: 345, item: "BODY[HEADER.FIELDS (FROM REPLY-TO SUBJECT DATE MESSAGE-ID REFERENCES)]", data: headers[345]!)
                + literalFetch(seq: 2, uid: 340, item: "BODY[HEADER.FIELDS (FROM REPLY-TO SUBJECT DATE MESSAGE-ID REFERENCES)]", data: headers[340]!)
                + "\(tag) OK FETCH completed\r\n"
        }
        if upper.hasPrefix("UID FETCH 345 (UID BODY.PEEK[HEADER.FIELDS (CONTENT-TYPE") {
            return literalFetch(seq: 3, uid: 345, item: "BODY[HEADER.FIELDS (CONTENT-TYPE CONTENT-TRANSFER-ENCODING)]", data: "Content-Type: text/plain; charset=utf-8\r\n\r\n")
                + "\(tag) OK FETCH completed\r\n"
        }
        if upper.hasPrefix("UID FETCH 345 (UID BODY.PEEK[TEXT]") {
            return literalFetch(seq: 3, uid: 345, item: "BODY[TEXT]<0>", data: "Want to grab lunch tomorrow?\r\n")
                + "\(tag) OK FETCH completed\r\n"
        }
        if upper.hasPrefix("UID STORE 345 ") { return "\(tag) OK STORE completed\r\n" }
        if upper.hasPrefix("LIST") {
            return #"* LIST (\HasNoChildren) "/" "INBOX""# + "\r\n"
                + #"* LIST (\HasNoChildren \Drafts) "/" "[Gmail]/Drafts""# + "\r\n"
                + "\(tag) OK LIST completed\r\n"
        }
        return "\(tag) BAD unexpected command\r\n"
    }

    private func send(_ conn: NWConnection, _ text: String) {
        conn.send(content: Data(text.utf8), completion: .contentProcessed { _ in })
    }
}

private final class OnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false
    func take() -> Bool { lock.withLock { if used { return false }; used = true; return true } }
}
