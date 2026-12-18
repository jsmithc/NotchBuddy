import Foundation

/// Small, dependency-free MIME helpers for Gmail triage: header parsing, RFC 2047 decoding,
/// pulling readable text out of a message body, and building a reply draft.
enum GmailMIME {
    // MARK: Headers

    /// Parses a raw header block into lowercased-name → value, unfolding continuation lines.
    /// The first occurrence of a header wins.
    static func parseHeaders(_ raw: String) -> [String: String] {
        var out: [String: String] = [:]
        var currentName: String?
        var currentValue = ""
        func flush() {
            if let name = currentName, out[name] == nil {
                out[name] = currentValue.trimmingCharacters(in: .whitespaces)
            }
        }
        for line in raw.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            if line.isEmpty { continue }
            if let first = line.first, first == " " || first == "\t" {
                currentValue += " " + line.trimmingCharacters(in: .whitespaces)
                continue
            }
            flush()
            guard let colon = line.firstIndex(of: ":") else { currentName = nil; continue }
            currentName = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            currentValue = String(line[line.index(after: colon)...])
        }
        flush()
        return out
    }

    /// Splits `"Maya Lin" <maya@example.com>` into display name and address.
    static func parseAddress(_ value: String) -> (name: String, address: String) {
        let decoded = decodeEncodedWords(value).trimmingCharacters(in: .whitespaces)
        if let lt = decoded.lastIndex(of: "<"), let gt = decoded.lastIndex(of: ">"), lt < gt {
            let address = decoded[decoded.index(after: lt)..<gt].trimmingCharacters(in: .whitespaces)
            var name = decoded[..<lt].trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
            if name.isEmpty { name = address }
            return (name, address)
        }
        let bare = decoded.trimmingCharacters(in: CharacterSet(charactersIn: " <>\"'"))
        return (bare, bare.contains("@") ? bare : "")
    }

    /// Decodes RFC 2047 encoded words (`=?UTF-8?B?...?=`, `=?iso-8859-1?Q?...?=`).
    static func decodeEncodedWords(_ value: String) -> String {
        guard value.contains("=?") else { return value }
        let pattern = #"=\?([^?]+)\?([BbQq])\?([^?]*)\?="#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return value }
        let ns = value as NSString
        var result = ""
        var cursor = 0
        var lastWasEncoded = false
        for match in regex.matches(in: value, range: NSRange(location: 0, length: ns.length)) {
            let between = ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            // Whitespace between two adjacent encoded words is dropped (RFC 2047 §6.2).
            if !(lastWasEncoded && between.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                result += between
            }
            let charset = ns.substring(with: match.range(at: 1))
            let mode = ns.substring(with: match.range(at: 2)).uppercased()
            let text = ns.substring(with: match.range(at: 3))
            let bytes: Data?
            if mode == "B" {
                bytes = decodeBase64(text)
            } else {
                bytes = decodeQuotedPrintable(text.replacingOccurrences(of: "_", with: " "), isHeader: true)
            }
            if let bytes, let decoded = string(from: bytes, charset: charset) {
                result += decoded
            } else {
                result += ns.substring(with: match.range)
            }
            cursor = match.range.location + match.range.length
            lastWasEncoded = true
        }
        result += ns.substring(from: cursor)
        return result
    }

    // MARK: Body

    /// Readable text from a message: the first text/plain part, else text/html with tags stripped.
    /// `headers` holds at least Content-Type and Content-Transfer-Encoding of the message.
    static func readableText(headers: String, body: String) -> String {
        let parsed = parseHeaders(headers)
        let text = extractText(contentType: parsed["content-type"] ?? "text/plain", encoding: parsed["content-transfer-encoding"] ?? "7bit", body: body, depth: 0)
        return tidy(text ?? "")
    }

    private static func extractText(contentType: String, encoding: String, body: String, depth: Int) -> String? {
        let type = contentType.lowercased()
        if type.hasPrefix("multipart/"), depth < 6, let boundary = parameter("boundary", in: contentType) {
            var plain: String?
            var html: String?
            for part in splitMultipart(body, boundary: boundary) {
                let (rawHead, partBody) = splitHeadAndBody(part)
                let head = parseHeaders(rawHead)
                let partType = head["content-type"] ?? "text/plain"
                if (head["content-disposition"] ?? "").lowercased().hasPrefix("attachment") { continue }
                guard let text = extractText(contentType: partType, encoding: head["content-transfer-encoding"] ?? "7bit", body: partBody, depth: depth + 1) else { continue }
                if partType.lowercased().hasPrefix("text/html") {
                    if html == nil { html = text }
                } else if plain == nil {
                    plain = text
                }
            }
            return plain ?? html
        }
        guard type.hasPrefix("text/") || !type.contains("/") else { return nil }
        let charset = parameter("charset", in: contentType) ?? "utf-8"
        let data: Data
        switch encoding.lowercased().trimmingCharacters(in: .whitespaces) {
        case "base64": data = decodeBase64(body) ?? Data()
        case "quoted-printable": data = decodeQuotedPrintable(body, isHeader: false) ?? Data(body.utf8)
        default: data = Data(body.utf8)
        }
        let text = string(from: data, charset: charset) ?? String(decoding: data, as: UTF8.self)
        return type.hasPrefix("text/html") ? stripHTML(text) : text
    }

    static func parameter(_ name: String, in headerValue: String) -> String? {
        for piece in headerValue.split(separator: ";").dropFirst() {
            let kv = piece.split(separator: "=", maxSplits: 1)
            guard kv.count == 2, kv[0].trimmingCharacters(in: .whitespaces).lowercased() == name else { continue }
            return kv[1].trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
        }
        return nil
    }

    private static func splitMultipart(_ body: String, boundary: String) -> [String] {
        let normalized = body.replacingOccurrences(of: "\r\n", with: "\n")
        var parts: [String] = []
        var current: [String]?
        for line in normalized.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "--\(boundary)--" {
                if let current { parts.append(current.joined(separator: "\n")) }
                return parts
            }
            if trimmed == "--\(boundary)" {
                if let current { parts.append(current.joined(separator: "\n")) }
                current = []
                continue
            }
            current?.append(line)
        }
        // A body cut short by the fetch size limit still yields its finished parts and the partial one.
        if let current { parts.append(current.joined(separator: "\n")) }
        return parts
    }

    private static func splitHeadAndBody(_ part: String) -> (String, String) {
        if let range = part.range(of: "\n\n") {
            return (String(part[..<range.lowerBound]), String(part[range.upperBound...]))
        }
        return (part, "")
    }

    static func decodeBase64(_ text: String) -> Data? {
        var clean = text.filter { $0.isLetter || $0.isNumber || $0 == "+" || $0 == "/" || $0 == "=" }
        clean = String(clean.prefix(clean.count - clean.count % 4))
        return Data(base64Encoded: clean)
    }

    static func decodeQuotedPrintable(_ text: String, isHeader: Bool) -> Data? {
        var out = Data()
        let bytes = Array(text.replacingOccurrences(of: "\r\n", with: "\n").utf8)
        var i = 0
        while i < bytes.count {
            let b = bytes[i]
            if b == UInt8(ascii: "=") {
                if i + 1 < bytes.count, bytes[i + 1] == UInt8(ascii: "\n") { i += 2; continue } // soft break
                if i + 2 < bytes.count, let hex = UInt8(String(decoding: bytes[(i + 1)...(i + 2)], as: UTF8.self), radix: 16) {
                    out.append(hex)
                    i += 3
                    continue
                }
            }
            out.append(b)
            i += 1
        }
        return out
    }

    static func string(from data: Data, charset: String) -> String? {
        let name = charset.trimmingCharacters(in: CharacterSet(charactersIn: " \"'")).lowercased()
        if name == "utf-8" || name == "utf8" || name == "us-ascii" { return String(data: data, encoding: .utf8) }
        let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
        guard cf != kCFStringEncodingInvalidId else { return String(data: data, encoding: .utf8) }
        return String(data: data, encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf)))
    }

    static func stripHTML(_ html: String) -> String {
        var text = html
        for (pattern, replacement) in [
            (#"(?is)<(script|style|head)[^>]*>.*?</\1>"#, ""),
            (#"(?i)<br\s*/?>"#, "\n"),
            (#"(?i)</(p|div|tr|li|h[1-6])>"#, "\n"),
            (#"(?s)<[^>]+>"#, "")
        ] {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        for (entity, char) in [("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&#x27;", "'")] {
            text = text.replacingOccurrences(of: entity, with: char)
        }
        return text
    }

    /// Collapses blank-line runs, drops the quoted history of earlier replies, trims.
    static func tidy(_ text: String) -> String {
        var lines: [String] = []
        for line in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            // Stop at the "On <date>, <name> wrote:" line that starts quoted history.
            if trimmed.hasPrefix("On "), trimmed.hasSuffix("wrote:") { break }
            if trimmed.hasPrefix(">") { continue }
            if trimmed.isEmpty, lines.last?.isEmpty ?? true { continue }
            lines.append(trimmed)
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Reply draft

    struct ReplyContext: Equatable, Sendable {
        var fromAccount: String
        var to: String
        var subject: String
        var messageID: String
        var references: String
    }

    static func replySubject(_ subject: String) -> String {
        let clean = subject.trimmingCharacters(in: .whitespaces)
        if clean.lowercased().hasPrefix("re:") { return clean }
        return clean.isEmpty ? "Re:" : "Re: \(clean)"
    }

    /// An RFC 5322 reply, threaded with In-Reply-To/References, UTF-8 body in base64.
    static func buildReplyDraft(_ ctx: ReplyContext, body: String, date: Date = Date()) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        var headers: [String] = [
            "From: \(ctx.fromAccount)",
            "To: \(sanitizeHeader(ctx.to))",
            "Subject: \(encodeHeader(replySubject(ctx.subject)))",
            "Date: \(dateFormatter.string(from: date))",
            "MIME-Version: 1.0",
            "Content-Type: text/plain; charset=UTF-8",
            "Content-Transfer-Encoding: base64"
        ]
        let messageID = sanitizeHeader(ctx.messageID)
        if !messageID.isEmpty {
            headers.append("In-Reply-To: \(messageID)")
            let refs = sanitizeHeader(ctx.references)
            headers.append("References: \(refs.isEmpty ? messageID : refs + " " + messageID)")
        }
        let normalizedBody = body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\r\n")
        let encoded = Data(normalizedBody.utf8).base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed])
        return headers.joined(separator: "\r\n") + "\r\n\r\n" + encoded + "\r\n"
    }

    /// Header values may never carry a line break (header injection).
    static func sanitizeHeader(_ value: String) -> String {
        value.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    /// Leaves ASCII as is (including existing encoded words); encodes anything else as one UTF-8 B word.
    static func encodeHeader(_ value: String) -> String {
        let clean = sanitizeHeader(value)
        if clean.unicodeScalars.allSatisfy({ $0.isASCII }) { return clean }
        return "=?UTF-8?B?\(Data(clean.utf8).base64EncodedString())?="
    }
}
