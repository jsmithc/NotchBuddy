import AppKit
import CryptoKit
import Darwin
import Foundation
import Observation
import Security

private struct ChatGPTCredentials: Codable {
    var clientID: String
    var subject: String
    var email: String
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var scopes: String
}

private final class OAuthLoopback: @unchecked Sendable {
    let fd: Int32
    let port: UInt16
    init() throws {
        let socketFD = socket(AF_INET, SOCK_STREAM, 0)
        fd = socketFD
        guard socketFD >= 0 else { throw URLError(.cannotConnectToHost) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(socketFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        guard bound == 0, listen(socketFD, 4) == 0 else { close(fd); throw URLError(.cannotConnectToHost) }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(socketFD, $0, &length) } }
        port = UInt16(bigEndian: address.sin_port)
    }
    deinit { close(fd) }
    func cancel() { shutdown(fd, SHUT_RDWR) }
    func wait(state: String) throws -> [String: String] {
        let deadline = Date().addingTimeInterval(300)
        while Date() < deadline {
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&p, 1, 500)
            if ready < 0 || (p.revents & Int16(POLLHUP | POLLERR)) != 0 { throw CancellationError() }
            guard ready > 0 else { continue }
            let connection = accept(fd, nil, nil)
            guard connection >= 0 else { throw CancellationError() }
            defer { close(connection) }
            var noSignal: Int32 = 1
            setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size))
            var timeout = timeval(tv_sec: 2, tv_usec: 0)
            setsockopt(connection, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            var buffer = [UInt8](repeating: 0, count: 8193)
            let count = recv(connection, &buffer, 8192, 0)
            let request = count > 0 ? String(decoding: buffer.prefix(count), as: UTF8.self) : ""
            let lines = request.components(separatedBy: "\r\n")
            let target = lines.first?.split(separator: " ").map(String.init) ?? []
            let url = target.count == 3 ? URLComponents(string: "http://127.0.0.1:\(port)" + target[1]) : nil
            let items = url?.queryItems ?? []
            var values: [String: String] = [:]
            var duplicate = false
            for item in items { if values[item.name] != nil { duplicate = true }; values[item.name] = item.value ?? "" }
            let hostOK = lines.contains { $0.lowercased() == "host: 127.0.0.1:\(port)" }
            let valid = target.first == "GET" && url?.path == "/auth/callback" && values["state"] == state && hostOK && !duplicate
            let body = valid ? "You can return to NotchBuddy." : "Invalid sign-in callback."
            let response = "HTTP/1.1 \(valid ? "200 OK" : "400 Bad Request")\r\nContent-Type: text/plain\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\nContent-Length: \(body.utf8.count)\r\n\r\n\(body)"
            _ = response.withCString { send(connection, $0, strlen($0), 0) }
            if valid { return values }
        }
        throw URLError(.timedOut)
    }
}

@MainActor @Observable
final class OpenAIAccount {
    var status = CredentialStore.read("OpenAI.oauth") == nil ? "Not connected" : "ChatGPT connected"
    var isConnecting = false
    private var listener: OAuthLoopback?
    private var task: Task<Void, Never>?
    static var isConnected: Bool { CredentialStore.read("OpenAI.oauth") != nil }
    func disconnect() {
        listener?.cancel(); task?.cancel()
        CredentialStore.write("", account: "OpenAI.oauth")
        status = "Not connected"
    }
    func connect() {
        guard !isConnecting else { return }
        isConnecting = true
        status = "Continue in your browser…"
        task = Task {
            defer { isConnecting = false; listener = nil }
            do {
                let loopback = try OAuthLoopback()
                listener = loopback
                let state = Self.random(), nonce = Self.random(), verifier = Self.random()
                let d = UserDefaults.standard
                let host = d.string(forKey: "nb.openAIHost") ?? "urn:uuid:\(UUID().uuidString.lowercased())"
                d.set(host, forKey: "nb.openAIHost")
                let existing = Self.load()
                let redirect = "http://127.0.0.1:\(loopback.port)/auth/callback"
                var parameters = ["client_id": existing?.clientID ?? "dynamic_agent_client", "ext_agent_host_id": host, "response_type": "code", "redirect_uri": redirect, "scope": "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct", "resource": "https://api.openai.com/v1", "state": state, "nonce": nonce, "code_challenge_method": "S256", "code_challenge": Self.b64(Data(SHA256.hash(data: Data(verifier.utf8))))]
                if existing == nil { parameters["agent_name_hint"] = "NotchBuddy" }
                var url = URLComponents(string: "https://auth.openai.com/api/accounts/authorize")!
                url.queryItems = parameters.map { URLQueryItem(name: $0.key, value: $0.value) }
                NSWorkspace.shared.open(url.url!)
                let callback = try await Task.detached { try loopback.wait(state: state) }.value
                guard callback["error"] == nil, let code = callback["code"], let client = callback["client_id"] ?? existing?.clientID,
                      client != "dynamic_agent_client", existing == nil || existing?.clientID == client else { throw Self.failure("ChatGPT sign-in was declined or incomplete.") }
                let token = try await Self.token(["grant_type": "authorization_code", "client_id": client, "code": code, "code_verifier": verifier, "redirect_uri": redirect, "resource": "https://api.openai.com/v1"])
                let identity = try await Self.validateIdentity(token["id_token"] as? String ?? "", client: client, nonce: nonce)
                let credentials = try Self.credentials(token, client: client, subject: identity["sub"] as? String ?? "", email: identity["email"] as? String ?? "ChatGPT account")
                if let existing, existing.subject != credentials.subject { throw Self.failure("ChatGPT returned a different account. Disconnect before adding another account.") }
                guard let encoded = try? JSONEncoder().encode(credentials), CredentialStore.write(String(decoding: encoded, as: UTF8.self), account: "OpenAI.oauth") else { throw Self.failure("Could not save this account in Keychain.") }
                status = "Connected · \(credentials.email)"
            } catch { status = "Could not connect: \(error.localizedDescription)" }
        }
    }

    static func accessToken() async throws -> String {
        guard var current = load() else { throw failure("Connect your ChatGPT account in Settings → Accounts.") }
        if current.expiresAt.timeIntervalSinceNow > 60 { return current.accessToken }
        guard !current.refreshToken.isEmpty else { throw failure("ChatGPT authorization expired. Connect again.") }
        let reply = try await token(["grant_type": "refresh_token", "client_id": current.clientID, "refresh_token": current.refreshToken, "resource": "https://api.openai.com/v1"])
        if let id = reply["id_token"] as? String {
            let identity = try await validateIdentity(id, client: current.clientID, nonce: nil)
            guard identity["sub"] as? String == current.subject else { throw failure("ChatGPT refresh returned a different account.") }
        }
        current = try credentials(reply, client: current.clientID, subject: current.subject, email: current.email, previous: current)
        guard let data = try? JSONEncoder().encode(current), CredentialStore.write(String(decoding: data, as: UTF8.self), account: "OpenAI.oauth") else { throw failure("Could not update the ChatGPT connection.") }
        return current.accessToken
    }
    private static func load() -> ChatGPTCredentials? {
        CredentialStore.read("OpenAI.oauth")?.data(using: .utf8).flatMap { try? JSONDecoder().decode(ChatGPTCredentials.self, from: $0) }
    }
    private static func random() -> String {
        var data = Data(count: 32)
        let success = data.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }
        precondition(success == errSecSuccess)
        return b64(data)
    }
    private static func b64(_ data: Data) -> String { data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    private static func decode(_ text: String) -> Data? {
        let normalized = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        return Data(base64Encoded: normalized + String(repeating: "=", count: (4 - normalized.count % 4) % 4))
    }
    private static func token(_ body: [String: String]) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "https://auth.openai.com/api/accounts/oauth/token")!)
        request.httpMethod = "POST"; request.timeoutInterval = 30
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var encoded = URLComponents(); encoded.queryItems = body.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpBody = encoded.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw failure("ChatGPT authorization could not be completed. Connect again.") }
        return json
    }
    private static func credentials(_ json: [String: Any], client: String, subject: String, email: String, previous: ChatGPTCredentials? = nil) throws -> ChatGPTCredentials {
        let scopes = json["scope"] as? String ?? previous?.scopes ?? ""
        guard scopes.split(separator: " ").contains("chatgpt.tokens.use.direct"), let access = json["access_token"] as? String, !access.isEmpty,
              let expiry = json["expires_in"] as? Double, expiry > 0, expiry <= 86400,
              (json["token_type"] as? String)?.lowercased() == "bearer", !subject.isEmpty else { throw failure("ChatGPT plan usage was not authorized. Connect again and enable plan usage.") }
        return ChatGPTCredentials(clientID: client, subject: subject, email: email, accessToken: access, refreshToken: json["refresh_token"] as? String ?? previous?.refreshToken ?? "", expiresAt: Date().addingTimeInterval(expiry), scopes: scopes)
    }
    /// Verify RS256 against OpenAI's JWKS, then validate the OIDC identity claims.
    private static func validateIdentity(_ jwt: String, client: String, nonce: String?) async throws -> [String: Any] {
        let parts = jwt.split(separator: ".").map(String.init)
        guard parts.count == 3, jwt.count < 32768, let headerData = decode(parts[0]), let claimsData = decode(parts[1]), let signature = decode(parts[2]),
              let header = try? JSONSerialization.jsonObject(with: headerData) as? [String: Any], header["alg"] as? String == "RS256", header["crit"] == nil,
              let kid = header["kid"] as? String, let claims = try? JSONSerialization.jsonObject(with: claimsData) as? [String: Any] else { throw failure("Invalid ChatGPT identity token.") }
        let (data, response) = try await URLSession.shared.data(from: URL(string: "https://auth.openai.com/.well-known/jwks.json")!)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let jwks = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let keys = jwks["keys"] as? [[String: Any]], let key = keys.first(where: { $0["kid"] as? String == kid && $0["kty"] as? String == "RSA" }),
              let modulus = decode(key["n"] as? String ?? ""), modulus.count >= 256, modulus.count <= 1024, let exponent = decode(key["e"] as? String ?? "") else { throw failure("Could not verify the ChatGPT identity key.") }
        func der(_ tag: UInt8, _ bytes: Data) -> Data {
            var length = Data()
            if bytes.count < 128 { length.append(UInt8(bytes.count)) }
            else { let count = bytes.count; length.append(0x82); length.append(UInt8((count >> 8) & 255)); length.append(UInt8(count & 255)) }
            return Data([tag]) + length + bytes
        }
        func integer(_ bytes: Data) -> Data { der(0x02, (bytes.first ?? 0) & 0x80 == 0 ? bytes : Data([0]) + bytes) }
        let keyData = der(0x30, integer(modulus) + integer(exponent))
        let attrs: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeRSA, kSecAttrKeyClass as String: kSecAttrKeyClassPublic]
        guard let publicKey = SecKeyCreateWithData(keyData as CFData, attrs as CFDictionary, nil),
              SecKeyVerifySignature(publicKey, .rsaSignatureMessagePKCS1v15SHA256, Data("\(parts[0]).\(parts[1])".utf8) as CFData, signature as CFData, nil) else { throw failure("ChatGPT identity signature was invalid.") }
        let aud = claims["aud"] as? String
        let audience = claims["aud"] as? [String]
        guard claims["iss"] as? String == "https://auth.openai.com", aud == client || audience?.contains(client) == true,
              (claims["exp"] as? Double ?? 0) > Date().timeIntervalSince1970,
              (claims["iat"] as? Double ?? 0) < Date().timeIntervalSince1970 + 60,
              (claims["nbf"] as? Double ?? 0) < Date().timeIntervalSince1970 + 60,
              nonce == nil || claims["nonce"] as? String == nonce,
              claims["azp"] == nil || claims["azp"] as? String == client,
              (audience?.count ?? 0) <= 1 || claims["azp"] as? String == client else { throw failure("ChatGPT identity claims did not match this sign-in.") }
        return claims
    }
    private static func failure(_ text: String) -> NSError { NSError(domain: "NotchBuddyOAuth", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
}
