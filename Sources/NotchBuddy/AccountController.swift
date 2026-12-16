import AppKit
import Foundation
import Observation
import Security
import LocalAuthentication

@MainActor enum CredentialStore {
    private static var cache: [String: String] = [:]
    static func read(_ account: String, allowInteraction: Bool = false) -> String? {
        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return nil }
        if let cached = cache[account] { return cached }
        // Ad-hoc macOS builds use the legacy Keychain. LAContext alone does not suppress its ACL dialogs.
        var previouslyAllowed = DarwinBoolean(true)
        _ = SecKeychainGetUserInteractionAllowed(&previouslyAllowed)
        _ = SecKeychainSetUserInteractionAllowed(allowInteraction)
        defer { _ = SecKeychainSetUserInteractionAllowed(previouslyAllowed.boolValue) }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "local.notchbuddy.credentials", kSecAttrAccount as String: account, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data, let value = String(data: data, encoding: .utf8) else { return nil }
        cache[account] = value
        return value
    }
    static func hasSavedKey(_ account: String) -> Bool {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "local.notchbuddy.credentials", kSecAttrAccount as String: account, kSecReturnAttributes as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        return SecItemCopyMatching(q as CFDictionary, nil) == errSecSuccess
    }
    @discardableResult static func write(_ value: String, account: String) -> Bool {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "local.notchbuddy.credentials", kSecAttrAccount as String: account]
        if value.isEmpty {
            cache.removeValue(forKey: account)
            return SecItemDelete(q as CFDictionary) == errSecSuccess
        }
        let attrs: [String: Any] = [kSecValueData as String: Data(value.utf8)]
        var status = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(q.merging(attrs) { _, new in new } as CFDictionary, nil) }
        if status == errSecSuccess { cache[account] = value }
        return status == errSecSuccess
    }
    static func importKey(_ value: String, account: String) -> Bool {
        // Explicit diagnostic import: replace only this app's item using the original authorized key.
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "local.notchbuddy.credentials", kSecAttrAccount as String: account]
        let status = SecItemDelete(q as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { return false }
        cache.removeValue(forKey: account)
        return write(value, account: account)
    }
}

@MainActor @Observable
final class AccountController {
    var lapisStatus = "Not connected"
    var lapisName = UserDefaults.standard.string(forKey: "nb.lapisName") ?? ""
    var lapisPlan = ""
    var isConnecting = false
    var verificationURL: URL?
    var userCode = ""
    var catalogErrors: [String] = []
    private var connectionTask: Task<Void, Never>?

    func connectLapis(prefs: BuddyPreferences, scanner: LocalModelScanner) {
        guard !isConnecting else { return }
        isConnecting = true
        lapisStatus = "Starting browser connection…"
        connectionTask = Task {
            defer { isConnecting = false; verificationURL = nil; userCode = "" }
            do {
                let start = try await Self.json("https://lapis.im/training/link/start", body: [:])
                guard let code = start["device_code"] as? String, let verify = start["verify_url"] as? String,
                      let url = URL(string: verify), url.scheme == "https", url.host == "lapis.im" else { throw URLError(.cannotParseResponse) }
                verificationURL = url
                userCode = start["user_code"] as? String ?? ""
                lapisStatus = "Approve NotchBuddy in your browser · \(userCode)"
                NSWorkspace.shared.open(url)
                let expires = Date().addingTimeInterval(min(600, (start["expires_in"] as? Double) ?? 600))
                while Date() < expires {
                    try await Task.sleep(for: .seconds(max(3, (start["interval"] as? Double) ?? 3)))
                    let reply = try await Self.json("https://lapis.im/training/link/poll", body: ["device_code": code], allowPending: true)
                    if reply["pending"] as? Bool == true { continue }
                    guard let key = reply["key"] as? String, !key.isEmpty else { throw URLError(.userAuthenticationRequired) }
                    guard CredentialStore.write(key, account: "Lapis") else { throw NSError(domain: "Keychain", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not save the Lapis key in Keychain."]) }
                    lapisName = reply["username"] as? String ?? "Lapis account"
                    UserDefaults.standard.set(lapisName, forKey: "nb.lapisName")
                    prefs.switchProvider(prefs.automaticBuddyRouting ? .lapisCrew : .lapis)
                    prefs.credentialsChanged()
                    await refreshLapis(prefs: prefs, scanner: scanner)
                    return
                }
                lapisStatus = "Connection expired. Connect again."
            } catch is CancellationError { lapisStatus = "Connection cancelled" }
            catch { lapisStatus = "Could not connect: \(error.localizedDescription)" }
        }
    }
    func cancelConnection() { connectionTask?.cancel() }
    func disconnectLapis(prefs: BuddyPreferences, scanner: LocalModelScanner) {
        cancelConnection()
        CredentialStore.write("", account: "Lapis")
        prefs.credentialsChanged()
        scanner.discoveredModels.removeAll { $0.source == "Lapis" || $0.source == "Lapis Crew" }
        lapisName = ""; lapisPlan = ""; lapisStatus = "Not connected"
        UserDefaults.standard.removeObject(forKey: "nb.lapisName")
        if prefs.aiProvider == .lapis || prefs.aiProvider == .lapisCrew { prefs.switchProvider(.local) }
    }
    func refreshLapis(prefs: BuddyPreferences, scanner: LocalModelScanner) async {
        let key = CredentialStore.read("Lapis") ?? ""
        let lapisEndpoint = prefs.savedEndpoint(for: .lapis)
        let isCustomLapisGateway = URL(string: lapisEndpoint)?.host != "lapis.im"
        guard !key.isEmpty || isCustomLapisGateway else { return }
        catalogErrors = []

        var accountVerified = false
        if !key.isEmpty {
            do {
                let account = try await Self.json("https://lapis.im/v1/account", key: key)
                lapisName = account["display_name"] as? String ?? lapisName
                let planRaw = (account["plan_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                lapisPlan = planRaw.isEmpty ? "Free" : planRaw
                lapisStatus = "Connected · \(lapisName) · \(lapisPlan)"
                accountVerified = true
            } catch {
                if !isCustomLapisGateway {
                    scanner.discoveredModels.removeAll { $0.source == "Lapis" || $0.source == "Lapis Crew" }
                    lapisStatus = "Lapis could not verify this connection. Reconnect or retry."
                    return
                }
                catalogErrors.append("lapis.im account: \(error.localizedDescription)")
            }
        }

        scanner.discoveredModels.removeAll { $0.source == "Lapis" || $0.source == "Lapis Crew" }

        // 1. Lapis API: models hosted on Lapis Desktop (ornith-1.5-9b, gpt-oss-20b, etc.)
        do {
            let desktopModels = try await LocalModelScanner.probe(endpoint: lapisEndpoint, source: AIProviderKind.lapis.rawValue, apiKey: key)
            scanner.discoveredModels += desktopModels
            if !accountVerified && isCustomLapisGateway {
                lapisStatus = "Direct Lapis Desktop · \(desktopModels.count) models"
            }
            if desktopModels.isEmpty && accountVerified {
                catalogErrors.append("Lapis API desktop models need Lapis Ultra. Crew API has hosted models on Plus, Pro, and Ultra.")
            }
            if prefs.aiProvider == .lapis,
               !desktopModels.contains(where: { $0.name == prefs.aiModel }),
               let preferred = desktopModels.first(where: { $0.name.lowercased().contains("ornith-1.5-9b") })
                ?? desktopModels.first(where: { $0.name.lowercased().contains("gpt-oss-20b") })
                ?? desktopModels.first {
                prefs.selectDiscoveredModel(preferred)
            }
        } catch {
            let status = (error as NSError).code
            if status == 401 || status == 403 {
                catalogErrors.append("Lapis API desktop models need Lapis Ultra on this account.")
            } else {
                catalogErrors.append("Lapis API: \(error.localizedDescription)")
            }
        }

        // 2. Crew API: multi-API routed strong frontier models (requires authenticated lapis.im account)
        if accountVerified {
            do {
                let crewModels = try await LocalModelScanner.probe(endpoint: AIProviderKind.lapisCrew.defaultEndpoint, source: AIProviderKind.lapisCrew.rawValue, apiKey: key)
                scanner.discoveredModels += crewModels
                if prefs.aiProvider == .lapisCrew {
                    if prefs.automaticBuddyRouting {
                        prefs.aiModel = AutomaticBuddyRouter.selectAutoCrewModel(from: crewModels)
                    } else if prefs.aiModel != "auto",
                              !crewModels.contains(where: { $0.name == prefs.aiModel }) {
                        prefs.aiModel = AutomaticBuddyRouter.selectAutoCrewModel(from: crewModels)
                    }
                }
            } catch {
                let status = (error as NSError).code
                if status == 401 {
                    catalogErrors.append("Crew API key was rejected. Reconnect your Lapis account.")
                } else if status == 403 {
                    catalogErrors.append("Crew API needs a paid Lapis plan (Plus, Pro, or Ultra).")
                } else {
                    catalogErrors.append("Crew API: \(error.localizedDescription)")
                }
            }
        }
    }
    nonisolated static func json(_ url: String, key: String = "", body: [String: String]? = nil, allowPending: Bool = false) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: url)!)
        req.timeoutInterval = 30
        req.setValue("NotchBuddy/1.6", forHTTPHeaderField: "User-Agent")
        req.setValue("NotchBuddy on macOS", forHTTPHeaderField: "x-lapis-device")
        if !key.isEmpty { req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        if let body {
            req.httpMethod = "POST"; req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if allowPending && status == 428 { return ["pending": true] }
        guard (200...299).contains(status) else { throw NSError(domain: "NotchBuddyAccount", code: status, userInfo: [NSLocalizedDescriptionKey: "HTTP \(status) from \(req.url?.host ?? "account service")"]) }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw URLError(.cannotParseResponse) }
        return json
    }
}
