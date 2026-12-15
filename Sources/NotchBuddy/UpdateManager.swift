import AppKit
import Foundation
import Observation

struct ReleaseInfo: Sendable, Equatable {
    let version: String
    let tagName: String
    let releaseURL: URL
    let zipAssetURL: URL?
    let notes: String
}

enum UpdateStatus: Equatable {
    case idle
    case checking
    case upToDate
    case available(ReleaseInfo)
    case downloading
    case installing
    case failed(String)
}

@MainActor
@Observable
final class UpdateManager {
    nonisolated static let githubOwner = "jsmithc"
    nonisolated static let githubRepo = "NotchBuddy"
    nonisolated static let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/jsmithc/NotchBuddy/releases/latest")!
    nonisolated static let releasesPageURL = URL(string: "https://github.com/jsmithc/NotchBuddy/releases")!

    var status: UpdateStatus = .idle
    var autoCheck: Bool {
        didSet { UserDefaults.standard.set(autoCheck, forKey: "nb.autoCheckUpdates") }
    }

    let currentVersion: String
    private var periodicTimer: Timer?

    init() {
        self.currentVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
        self.autoCheck = UserDefaults.standard.object(forKey: "nb.autoCheckUpdates") as? Bool ?? true

        if autoCheck {
            DispatchQueue.main.asyncAfter(deadline: .now() + 8.0) { [weak self] in
                self?.checkForUpdates(silentIfUpToDate: true)
            }
        }

        periodicTimer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.autoCheck else { return }
                self.checkForUpdates(silentIfUpToDate: true)
            }
        }
        if let periodicTimer {
            RunLoop.main.add(periodicTimer, forMode: .common)
        }
    }

    func stop() {
        periodicTimer?.invalidate()
        periodicTimer = nil
    }

    var availableRelease: ReleaseInfo? {
        if case .available(let info) = status { return info }
        return nil
    }

    func checkForUpdates(silentIfUpToDate: Bool = false) {
        guard status != .checking, status != .downloading, status != .installing else { return }
        if !silentIfUpToDate {
            status = .checking
        }

        let current = currentVersion
        Task {
            do {
                let latest = try await Self.fetchLatestRelease()
                await MainActor.run {
                    if Self.isVersion(latest.version, newerThan: current) {
                        self.status = .available(latest)
                    } else if !silentIfUpToDate {
                        self.status = .upToDate
                    }
                }
            } catch {
                await MainActor.run {
                    if !silentIfUpToDate {
                        self.status = .failed(error.localizedDescription)
                    }
                }
            }
        }
    }

    func installAvailableUpdate() {
        guard case .available(let release) = status else { return }
        guard let zipURL = release.zipAssetURL,
              Bundle.main.bundleURL.pathExtension == "app" else {
            NSWorkspace.shared.open(release.releaseURL)
            return
        }

        status = .downloading
        let currentAppURL = Bundle.main.bundleURL

        Task {
            do {
                let (tempZip, response) = try await URLSession.shared.download(from: zipURL)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw NSError(domain: "NotchBuddyUpdate", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Download failed (HTTP \(http.statusCode))."])
                }

                await MainActor.run { self.status = .installing }

                let fm = FileManager.default
                let stagingDir = fm.temporaryDirectory.appendingPathComponent("NotchBuddyUpdate-\(UUID().uuidString)", isDirectory: true)
                try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)

                let unzip = Process()
                unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                unzip.arguments = ["-xk", tempZip.path, stagingDir.path]
                try unzip.run()
                unzip.waitUntilExit()
                guard unzip.terminationStatus == 0 else {
                    throw NSError(domain: "NotchBuddyUpdate", code: -2, userInfo: [NSLocalizedDescriptionKey: "Failed to extract update archive."])
                }

                let newAppURL = stagingDir.appendingPathComponent("NotchBuddy.app")
                guard fm.fileExists(atPath: newAppURL.path) else {
                    throw NSError(domain: "NotchBuddyUpdate", code: -3, userInfo: [NSLocalizedDescriptionKey: "NotchBuddy.app not found in release zip."])
                }

                let pid = ProcessInfo.processInfo.processIdentifier
                let script = """
                #!/bin/sh
                while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done
                rm -rf "\(currentAppURL.path)"
                mv "\(newAppURL.path)" "\(currentAppURL.path)"
                xattr -dr com.apple.quarantine "\(currentAppURL.path)" 2>/dev/null || true
                open "\(currentAppURL.path)"
                rm -rf "\(stagingDir.path)"
                """
                let scriptURL = stagingDir.appendingPathComponent("apply_update.sh")
                try script.write(to: scriptURL, atomically: true, encoding: .utf8)
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

                let launcher = Process()
                launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
                launcher.arguments = [scriptURL.path]
                try launcher.run()

                await MainActor.run {
                    NSApp.terminate(nil)
                }
            } catch {
                await MainActor.run {
                    self.status = .failed(error.localizedDescription)
                }
            }
        }
    }

    nonisolated private static func fetchLatestRelease() async throws -> ReleaseInfo {
        var req = URLRequest(url: latestReleaseAPIURL)
        req.timeoutInterval = 15
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("NotchBuddy-Updater", forHTTPHeaderField: "User-Agent")

        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            if http.statusCode == 404 {
                throw NSError(domain: "NotchBuddyUpdate", code: 404, userInfo: [NSLocalizedDescriptionKey: "No releases published yet."])
            }
            throw NSError(domain: "NotchBuddyUpdate", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "GitHub API HTTP \(http.statusCode)"])
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else {
            throw NSError(domain: "NotchBuddyUpdate", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid GitHub release metadata."])
        }

        let cleanVersion = tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
        let htmlURL = URL(string: (json["html_url"] as? String) ?? "") ?? releasesPageURL
        let notes = (json["body"] as? String) ?? ""

        var zipAssetURL: URL?
        if let assets = json["assets"] as? [[String: Any]] {
            if let match = assets.first(where: { (($0["name"] as? String) ?? "").lowercased().hasSuffix(".zip") }),
               let dl = match["browser_download_url"] as? String {
                zipAssetURL = URL(string: dl)
            }
        }

        return ReleaseInfo(
            version: cleanVersion,
            tagName: tag,
            releaseURL: htmlURL,
            zipAssetURL: zipAssetURL,
            notes: notes
        )
    }

    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }
}
