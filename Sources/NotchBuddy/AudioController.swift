import AppKit
import Foundation
import Observation

enum AudioSourceApp: String, Sendable {
    case music = "Music"
    case spotify = "Spotify"
    case none = ""
}

struct AudioTrackInfo: Sendable, Equatable {
    var app: AudioSourceApp = .none
    var title: String = "Nothing Playing"
    var artist: String = "Music & Spotify ready"
    var isPlaying: Bool = false
    var hasTrack: Bool = false
}

@MainActor
@Observable
final class AudioController {
    var track = AudioTrackInfo()
    var systemVolume: Double = 50 // 0...100
    var isMuted: Bool = false

    private var observers: [NSObjectProtocol] = []
    private var pollTimer: Timer?

    init() {
        let center = DistributedNotificationCenter.default()
        let mObs = center.addObserver(
            forName: NSNotification.Name("com.apple.Music.playerInfo"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        let sObs = center.addObserver(
            forName: NSNotification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        observers = [mObs, sObs]

        refresh()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        if let pollTimer {
            RunLoop.main.add(pollTimer, forMode: .common)
        }
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        let center = DistributedNotificationCenter.default()
        for obs in observers { center.removeObserver(obs) }
        observers.removeAll()
    }

    func refresh() {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let spotifyRunning = running.contains("com.spotify.client")
        let musicRunning = running.contains("com.apple.Music")

        Task.detached(priority: .utility) {
            var nextTrack = AudioTrackInfo()
            if spotifyRunning, let sp = Self.querySpotify(), sp.hasTrack {
                nextTrack = sp
            } else if musicRunning, let mu = Self.queryMusic(), mu.hasTrack {
                nextTrack = mu
            }
            let volInfo = Self.querySystemVolume()

            await MainActor.run { [nextTrack, volInfo] in
                if self.track != nextTrack {
                    self.track = nextTrack
                }
                if let volInfo {
                    self.systemVolume = Double(volInfo.volume)
                    self.isMuted = volInfo.muted
                }
            }
        }
    }

    func togglePlayPause() {
        let target = activeOrRunningApp()
        guard target != .none else { return }
        sendMediaCommand(app: target, command: "playpause")
    }

    func nextTrack() {
        let target = activeOrRunningApp()
        guard target != .none else { return }
        sendMediaCommand(app: target, command: "next track")
    }

    func previousTrack() {
        let target = activeOrRunningApp()
        guard target != .none else { return }
        sendMediaCommand(app: target, command: "previous track")
    }

    func setVolume(_ value: Double) {
        let clamped = Int(min(max(value.rounded(), 0), 100))
        systemVolume = Double(clamped)
        if clamped > 0 && isMuted { isMuted = false }
        Task.detached(priority: .userInitiated) {
            _ = Self.executeAppleScript("set volume output volume \(clamped)")
        }
    }

    func toggleMute() {
        isMuted.toggle()
        let mutedFlag = isMuted ? "true" : "false"
        Task.detached(priority: .userInitiated) {
            _ = Self.executeAppleScript("set volume output muted \(mutedFlag)")
        }
    }

    private func activeOrRunningApp() -> AudioSourceApp {
        if track.app != .none { return track.app }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        if running.contains("com.spotify.client") { return .spotify }
        if running.contains("com.apple.Music") { return .music }
        return .none
    }

    private func sendMediaCommand(app: AudioSourceApp, command: String) {
        let src = "tell application \"\(app.rawValue)\" to \(command)"
        Task.detached(priority: .userInitiated) {
            _ = Self.executeAppleScript(src)
            try? await Task.sleep(for: .milliseconds(160))
            await MainActor.run { self.refresh() }
        }
    }

    nonisolated private static func querySystemVolume() -> (volume: Int, muted: Bool)? {
        let src = "set s to get volume settings\nreturn (output volume of s as string) & \"|\" & (output muted of s as string)"
        guard let out = executeAppleScript(src) else { return nil }
        let parts = out.components(separatedBy: "|")
        guard parts.count == 2, let vol = Int(parts[0]) else { return nil }
        return (vol, parts[1].lowercased() == "true")
    }

    nonisolated private static func querySpotify() -> AudioTrackInfo? {
        let src = """
        tell application "Spotify"
            set st to player state as string
            if st is "stopped" then return ""
            return st & "|||" & (name of current track) & "|||" & (artist of current track)
        end tell
        """
        guard let out = executeAppleScript(src), !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "|||")
        guard parts.count >= 3 else { return nil }
        return AudioTrackInfo(
            app: .spotify,
            title: parts[1].isEmpty ? "Unknown Track" : parts[1],
            artist: parts[2].isEmpty ? "Spotify" : parts[2],
            isPlaying: parts[0].lowercased() == "playing",
            hasTrack: true
        )
    }

    nonisolated private static func queryMusic() -> AudioTrackInfo? {
        let src = """
        tell application "Music"
            set st to player state as string
            if st is "stopped" then return ""
            return st & "|||" & (name of current track) & "|||" & (artist of current track)
        end tell
        """
        guard let out = executeAppleScript(src), !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "|||")
        guard parts.count >= 3 else { return nil }
        return AudioTrackInfo(
            app: .music,
            title: parts[1].isEmpty ? "Unknown Track" : parts[1],
            artist: parts[2].isEmpty ? "Apple Music" : parts[2],
            isPlaying: parts[0].lowercased() == "playing",
            hasTrack: true
        )
    }

    nonisolated private static func executeAppleScript(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let output = script.executeAndReturnError(&error)
        guard error == nil else { return nil }
        return output.stringValue
    }
}
