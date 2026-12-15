import AppKit
import CoreAudio
import Foundation
import Observation

enum AudioSourceApp: String, Sendable {
    case music = "Music"
    case spotify = "Spotify"
    case browser = "Browser"
    case none = ""
}

struct AudioTrackInfo: Sendable, Equatable {
    var app: AudioSourceApp = .none
    var title: String = "Nothing Playing"
    var artist: String = "Music, Spotify & Browsers"
    var isPlaying: Bool = false
    var hasTrack: Bool = false
    var position: Double = 0
    var duration: Double = 0
    var artworkURLString: String = ""
}

@MainActor
@Observable
final class AudioController {
    var track = AudioTrackInfo()
    var artworkImage: NSImage?
    var systemVolume: Double = 50
    var isMuted: Bool = false
    var isMicMuted: Bool = false
    var outputDevices: [AudioOutputDevice] = []

    private var lastArtworkURL: String = ""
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

        refreshSystemAudio()
        refresh()

        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        if let pollTimer { RunLoop.main.add(pollTimer, forMode: .common) }
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        let center = DistributedNotificationCenter.default()
        for obs in observers { center.removeObserver(obs) }
        observers.removeAll()
    }

    func refreshSystemAudio() {
        if let vol = CoreAudioHelper.outputVolume() {
            systemVolume = vol
        }
        isMuted = CoreAudioHelper.isOutputMuted()
        isMicMuted = CoreAudioHelper.isInputMuted()
        outputDevices = CoreAudioHelper.listOutputDevices()
    }

    func refresh() {
        refreshSystemAudio()

        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let spotifyRunning = running.contains("com.spotify.client")
        let musicRunning = running.contains("com.apple.Music")
        let chromeRunning = running.contains("com.google.Chrome")
        let safariRunning = running.contains("com.apple.Safari")

        Task.detached(priority: .utility) {
            var nextTrack = AudioTrackInfo()
            if spotifyRunning, let sp = Self.querySpotify(), sp.hasTrack {
                nextTrack = sp
            } else if musicRunning, let mu = Self.queryMusic(), mu.hasTrack {
                nextTrack = mu
            } else if chromeRunning, let ch = Self.queryBrowserMedia(appName: "Google Chrome") {
                nextTrack = ch
            } else if safariRunning, let sf = Self.querySafariMedia() {
                nextTrack = sf
            }

            await MainActor.run { [nextTrack] in
                if self.track != nextTrack {
                    self.track = nextTrack
                }
                self.updateArtworkIfNeeded(urlString: nextTrack.artworkURLString)
            }
        }
    }

    func togglePlayPause() {
        let target = activeOrRunningApp()
        guard target == .spotify || target == .music else { return }
        sendMediaCommand(app: target, command: "playpause")
    }

    func nextTrack() {
        let target = activeOrRunningApp()
        guard target == .spotify || target == .music else { return }
        sendMediaCommand(app: target, command: "next track")
    }

    func previousTrack() {
        let target = activeOrRunningApp()
        guard target == .spotify || target == .music else { return }
        sendMediaCommand(app: target, command: "previous track")
    }

    func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, track.duration))
        track.position = clamped
        guard track.app == .spotify || track.app == .music else { return }
        let appName = track.app.rawValue
        let src = "tell application \"\(appName)\" to set player position to \(clamped)"
        Task.detached(priority: .userInitiated) {
            _ = Self.executeAppleScript(src)
        }
    }

    func setVolume(_ value: Double) {
        let clamped = min(max(value, 0), 100)
        systemVolume = clamped
        if clamped > 0 && isMuted {
            isMuted = false
            CoreAudioHelper.setOutputMuted(false)
        }
        CoreAudioHelper.setOutputVolume(clamped)
    }

    func toggleMute() {
        isMuted.toggle()
        CoreAudioHelper.setOutputMuted(isMuted)
    }

    func toggleMicMute() {
        isMicMuted.toggle()
        CoreAudioHelper.setInputMuted(isMicMuted)
    }

    func selectOutputDevice(_ device: AudioOutputDevice) {
        CoreAudioHelper.setDefaultOutputDevice(device.id)
        refreshSystemAudio()
    }

    private func updateArtworkIfNeeded(urlString: String) {
        guard urlString != lastArtworkURL else { return }
        lastArtworkURL = urlString
        guard !urlString.isEmpty, let url = URL(string: urlString) else {
            artworkImage = nil
            return
        }
        Task {
            if let (data, _) = try? await URLSession.shared.data(from: url),
               let img = NSImage(data: data) {
                await MainActor.run {
                    if self.lastArtworkURL == urlString {
                        self.artworkImage = img
                    }
                }
            }
        }
    }

    private func activeOrRunningApp() -> AudioSourceApp {
        if track.app == .spotify || track.app == .music { return track.app }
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

    nonisolated private static func querySpotify() -> AudioTrackInfo? {
        let src = """
        tell application "Spotify"
            set st to player state as string
            if st is "stopped" then return ""
            set pos to player position
            set dur to (duration of current track) / 1000
            set art to artwork url of current track
            return st & "|||" & (name of current track) & "|||" & (artist of current track) & "|||" & (pos as string) & "|||" & (dur as string) & "|||" & art
        end tell
        """
        guard let out = executeAppleScript(src), !out.isEmpty else { return nil }
        let p = out.components(separatedBy: "|||")
        guard p.count >= 6 else { return nil }
        return AudioTrackInfo(
            app: .spotify,
            title: p[1].isEmpty ? "Unknown Track" : p[1],
            artist: p[2].isEmpty ? "Spotify" : p[2],
            isPlaying: p[0].lowercased() == "playing",
            hasTrack: true,
            position: Double(p[3]) ?? 0,
            duration: max(0, Double(p[4]) ?? 0),
            artworkURLString: p[5]
        )
    }

    nonisolated private static func queryMusic() -> AudioTrackInfo? {
        let src = """
        tell application "Music"
            set st to player state as string
            if st is "stopped" then return ""
            set pos to player position
            set dur to duration of current track
            return st & "|||" & (name of current track) & "|||" & (artist of current track) & "|||" & (pos as string) & "|||" & (dur as string)
        end tell
        """
        guard let out = executeAppleScript(src), !out.isEmpty else { return nil }
        let p = out.components(separatedBy: "|||")
        guard p.count >= 5 else { return nil }
        return AudioTrackInfo(
            app: .music,
            title: p[1].isEmpty ? "Unknown Track" : p[1],
            artist: p[2].isEmpty ? "Apple Music" : p[2],
            isPlaying: p[0].lowercased() == "playing",
            hasTrack: true,
            position: Double(p[3]) ?? 0,
            duration: max(0, Double(p[4]) ?? 0),
            artworkURLString: ""
        )
    }

    nonisolated private static func queryBrowserMedia(appName: String) -> AudioTrackInfo? {
        let src = """
        tell application "\(appName)"
            if (count of windows) = 0 then return ""
            set t to active tab of front window
            set ttl to title of t
            set u to URL of t
            return ttl & "|||" & u
        end tell
        """
        guard let out = executeAppleScript(src), !out.isEmpty else { return nil }
        let p = out.components(separatedBy: "|||")
        guard p.count >= 2 else { return nil }
        let title = p[0]
        let url = p[1].lowercased()
        let isMediaSite = url.contains("youtube.com/watch") || url.contains("music.youtube.com") || url.contains("soundcloud.com") || url.contains("open.spotify.com")
        guard isMediaSite else { return nil }
        let cleanTitle = title.replacingOccurrences(of: " - YouTube", with: "")
        return AudioTrackInfo(
            app: .browser,
            title: cleanTitle,
            artist: appName,
            isPlaying: true,
            hasTrack: true
        )
    }

    nonisolated private static func querySafariMedia() -> AudioTrackInfo? {
        let src = """
        tell application "Safari"
            if (count of windows) = 0 then return ""
            set t to current tab of front window
            return (name of t) & "|||" & (URL of t)
        end tell
        """
        guard let out = executeAppleScript(src), !out.isEmpty else { return nil }
        let p = out.components(separatedBy: "|||")
        guard p.count >= 2 else { return nil }
        let url = p[1].lowercased()
        let isMediaSite = url.contains("youtube.com/watch") || url.contains("music.youtube.com") || url.contains("soundcloud.com")
        guard isMediaSite else { return nil }
        return AudioTrackInfo(
            app: .browser,
            title: p[0].replacingOccurrences(of: " - YouTube", with: ""),
            artist: "Safari",
            isPlaying: true,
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
