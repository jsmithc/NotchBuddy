import AppKit
import CoreAudio
import Carbon
import ApplicationServices
import Foundation
import Observation
import SwiftUI

enum AudioSourceApp: String, Sendable {
    case music = "Music"
    case spotify = "Spotify"
    case browser = "Browser"
    case system = "System Audio"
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
    var sourceURLString: String = ""
    var artworkIdentity: String = ""

    var isYouTube: Bool { sourceURLString.contains("youtube.com/") || sourceURLString.contains("youtu.be/") || artist.contains("YouTube") }
}

/// TCC automation checks block on an IPC round-trip to tccd. The permission state changes
/// rarely, so cache it briefly instead of asking for every 2-second media poll.
private final class AutomationPermissionCache: @unchecked Sendable {
    static let shared = AutomationPermissionCache()
    private let lock = NSLock()
    private var entries: [String: (allowed: Bool, checkedAt: Date)] = [:]
    private let ttl: TimeInterval = 20

    func value(for bundle: String) -> Bool? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = entries[bundle], Date().timeIntervalSince(entry.checkedAt) < ttl else { return nil }
        return entry.allowed
    }

    func store(_ allowed: Bool, for bundle: String) {
        lock.lock(); entries[bundle] = (allowed, Date()); lock.unlock()
    }

    func invalidate() {
        lock.lock(); entries.removeAll(); lock.unlock()
    }
}

/// Throttles expensive media queries (AppleScript IPC and Accessibility tree walks) and backs
/// off from apps whose scripts are timing out or blocked by permissions. Lock-protected because
/// media polling runs on a detached task.
private final class MediaQueryGate: @unchecked Sendable {
    static let shared = MediaQueryGate()
    private let lock = NSLock()
    private var lastRun: [String: Date] = [:]
    private var backoffUntil: [String: Date] = [:]

    func shouldRun(_ key: String, minInterval: TimeInterval) -> Bool {
        let now = Date()
        lock.lock(); defer { lock.unlock() }
        if let until = backoffUntil[key], now < until { return false }
        if let last = lastRun[key], now.timeIntervalSince(last) < minInterval { return false }
        lastRun[key] = now
        return true
    }

    func backoff(_ key: String, for seconds: TimeInterval) {
        lock.lock(); backoffUntil[key] = Date().addingTimeInterval(seconds); lock.unlock()
    }

    func clearBackoff(_ key: String) {
        lock.lock(); backoffUntil.removeValue(forKey: key); lock.unlock()
    }

    func reset() {
        lock.lock(); lastRun.removeAll(); backoffUntil.removeAll(); lock.unlock()
    }
}

@MainActor
@Observable
final class AudioController {
    var track = AudioTrackInfo()
    var artworkImage: NSImage?
    var artworkAccentColor: Color?
    var liveAudioLevel: Double = 0.0
    var hasLiveAudioMeter: Bool { detectAllAppSound && soundMeter.state.snapshot().running }
    var systemVolume: Double = 50
    var isMuted: Bool = false
    var isMicMuted: Bool = false
    var outputDevices: [AudioOutputDevice] = []
    var inputDevices: [AudioInputDevice] = []

    private var refreshInProgress = false
    private var isStopped = false
    var detectionNote = ""
    private let soundMeter = SystemAudioSignalMonitor()
    var detectAllAppSound = UserDefaults.standard.bool(forKey: "nb.detectAllAppSound")
    var soundDetectionStatus = "Uses system audio permission to check for sound. No audio is saved."
    private var musicNotification: AudioTrackInfo?
    private var musicNotificationAt = Date.distantPast
    private var lastArtworkURL: String = ""
    private var lastDiagnosticsSignature: String = ""
    private var artworkTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var pollTimer: Timer?
    private var meterTimer: Timer?

    init() {
        let center = DistributedNotificationCenter.default()
        let mObs = center.addObserver(
            forName: NSNotification.Name("com.apple.Music.playerInfo"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let title = notification.userInfo?["Name"] as? String
            let artist = notification.userInfo?["Artist"] as? String
            let playing = (notification.userInfo?["Player State"] as? String) == "Playing"
            Task { @MainActor in
                if let title {
                    self?.musicNotification = AudioTrackInfo(app: .music, title: title, artist: artist ?? "Apple Music", isPlaying: playing, hasTrack: true)
                    self?.musicNotificationAt = Date()
                }
                MediaQueryGate.shared.reset()
                self?.refresh()
            }
        }
        let sObs = center.addObserver(
            forName: NSNotification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                MediaQueryGate.shared.reset()
                self?.refresh()
            }
        }
        observers = [mObs, sObs]

        refreshSystemAudio()
        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return }
        if detectAllAppSound && ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" { soundMeter.start() }
        refresh()

        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        if let pollTimer { RunLoop.main.add(pollTimer, forMode: .common) }

        if detectAllAppSound { startMeterTimer() }
    }

    private func startMeterTimer() {
        guard meterTimer == nil else { return }
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.075, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.track.isPlaying && self.detectAllAppSound {
                    let level = self.soundMeter.state.normalizedLevel()
                    self.liveAudioLevel = self.liveAudioLevel * 0.4 + level * 0.6
                } else if self.liveAudioLevel > 0.001 {
                    self.liveAudioLevel = 0
                }
            }
        }
        if let meterTimer { RunLoop.main.add(meterTimer, forMode: .common) }
    }

    private func stopMeterTimer() {
        meterTimer?.invalidate()
        meterTimer = nil
    }

    func stop() {
        isStopped = true
        soundMeter.stop()
        artworkTask?.cancel(); artworkTask = nil
        pollTimer?.invalidate()
        pollTimer = nil
        stopMeterTimer()
        let center = DistributedNotificationCenter.default()
        for obs in observers { center.removeObserver(obs) }
        observers.removeAll()
    }

    func refreshSystemAudio() {
        if let vol = CoreAudioHelper.outputVolume(), abs(systemVolume - vol) > 0.01 {
            systemVolume = vol
        }
        let muted = CoreAudioHelper.isOutputMuted()
        if isMuted != muted { isMuted = muted }
        let micMuted = CoreAudioHelper.isInputMuted()
        if isMicMuted != micMuted { isMicMuted = micMuted }
        let outputs = CoreAudioHelper.listOutputDevices()
        if outputs != outputDevices { outputDevices = outputs }
        let inputs = CoreAudioHelper.listInputDevices()
        if inputs != inputDevices { inputDevices = inputs }
    }

    func refresh() {
        refreshSystemAudio()
        guard !isStopped, !refreshInProgress else { return }
        refreshInProgress = true
        let running = NSWorkspace.shared.runningApplications
        let active = CoreAudioHelper.activeOutputProcesses()
        let bundleIDs = Set(active.map { $0.1 })
        let appNames = active.map { pid, bundle in
            NSRunningApplication(processIdentifier: pid)?.localizedName
                ?? running.first(where: { $0.bundleIdentifier == bundle })?.localizedName
                ?? (bundle.isEmpty ? "Audio app" : bundle.components(separatedBy: ".").last ?? bundle)
        }
        let musicRunning = running.contains { $0.bundleIdentifier == "com.apple.Music" }
        let spotifyRunning = running.contains { $0.bundleIdentifier == "com.spotify.client" }
        let sound = soundMeter.state.snapshot()
        if detectAllAppSound { soundDetectionStatus = sound.status }
        let notificationTrack = musicRunning && Date().timeIntervalSince(musicNotificationAt) < 15 ? musicNotification : nil
        let safariRunning = running.contains { $0.bundleIdentifier == "com.apple.Safari" }
        let mediaInterval: TimeInterval = track.isPlaying ? 2.0 : 4.0
        Task.detached(priority: .utility) {
            let gate = MediaQueryGate.shared
            var candidates: [AudioTrackInfo] = []
            var resolved: Set<AudioSourceApp> = []
            if #unavailable(macOS 15.4), let system = await SystemNowPlaying.current() { candidates.append(system) }
            if musicRunning, Self.canAutomate("com.apple.Music"),
               gate.shouldRun("script.Music", minInterval: mediaInterval), let track = Self.queryMusic() {
                candidates.insert(track, at: 0)
                resolved.insert(.music)
            }
            if spotifyRunning, Self.canAutomate("com.spotify.client"),
               gate.shouldRun("script.Spotify", minInterval: mediaInterval), let track = Self.querySpotify() {
                candidates.append(track)
                resolved.insert(.spotify)
            }
            if safariRunning, Self.canAutomate("com.apple.Safari"),
               gate.shouldRun("script.Safari", minInterval: mediaInterval), let browser = Self.querySafariMedia() {
                candidates.insert(browser, at: 0)
                resolved.insert(.browser)
            }
            // Accessibility tree traversal is a fallback: skip it for apps whose script already
            // answered, and throttle it for the rest (Safari's tree is large and expensive to walk).
            let axBundles: [(String, AudioSourceApp)] = [
                ("com.apple.Music", .music),
                ("com.spotify.client", .spotify),
                ("com.apple.Safari", .browser),
            ]
            for (bundle, app) in axBundles where !resolved.contains(app) {
                let isRunning = bundle == "com.apple.Music" ? musicRunning : (bundle == "com.spotify.client" ? spotifyRunning : safariRunning)
                guard isRunning, gate.shouldRun("ax.\(bundle)", minInterval: mediaInterval) else { continue }
                if let track = AccessibilityMediaReader.track(bundle: bundle, elements: AccessibilityMediaReader.elements(bundle: bundle)) {
                    candidates.append(track)
                }
            }
            if let notificationTrack, !candidates.contains(where: { $0.app == .music }) { candidates.append(notificationTrack) }
            // Open output streams are attribution only; silent streams never establish playback.
            let isMusic = bundleIDs.contains("com.apple.Music")
            let isSpotify = bundleIDs.contains("com.spotify.client")
            let isBrowser = bundleIDs.contains { $0.localizedCaseInsensitiveContains("chrome") || $0.localizedCaseInsensitiveContains("safari") || $0.localizedCaseInsensitiveContains("firefox") || $0.localizedCaseInsensitiveContains("edge") || $0.localizedCaseInsensitiveContains("arc") }
            let generic = AudioTrackInfo(app: isMusic ? .music : isSpotify ? .spotify : isBrowser ? .browser : .system,
                                         title: "Audio playing", artist: appNames.isEmpty ? "System audio" : Array(Set(appNames)).sorted().joined(separator: ", "), isPlaying: true, hasTrack: true)
            let next = PlaybackResolver.resolve(candidates: candidates, signal: sound.hasSound, generic: generic)
            let candidateNotes = candidates.map { "\($0.app.rawValue): \($0.isPlaying) \($0.title)" }
            // TCC automation checks are blocking IPC to tccd (up to ~100 ms each when the
            // cache expires). Do them here, off the main thread, not inside MainActor.run.
            let ax = AXIsProcessTrusted()
            let musicAutomation = Self.canAutomate("com.apple.Music")
            let safariAutomation = Self.canAutomate("com.apple.Safari")
            await MainActor.run { [next] in
                self.refreshInProgress = false
                guard !self.isStopped else { return }
                if self.track != next { self.track = next }
                let signature = "\(Int(getpid()))|\(next.isPlaying)|\(next.title)|\(next.app.rawValue)|\(ax)|\(musicAutomation)|\(safariAutomation)|\(candidateNotes.joined(separator: ","))"
                if signature != self.lastDiagnosticsSignature {
                    self.lastDiagnosticsSignature = signature
                    UserDefaults.standard.set(["pid": Int(getpid()), "playing": next.isPlaying, "title": next.title, "source": next.app.rawValue, "accessibility": ax, "musicAutomation": musicAutomation, "safariAutomation": safariAutomation, "candidates": candidateNotes], forKey: "nb.liveAudioDiagnostics")
                }
                let note = UserDefaults.standard.string(forKey: "nb.safariMediaStatus") ?? ""
                if self.detectionNote != note { self.detectionNote = note }
                self.updateArtworkIfNeeded(track: next)
            }
        }
    }

    func setAllAppSoundDetection(_ enabled: Bool) {
        detectAllAppSound = enabled
        UserDefaults.standard.set(enabled, forKey: "nb.detectAllAppSound")
        if enabled {
            soundMeter.start()
            startMeterTimer()
        } else {
            soundMeter.stop()
            stopMeterTimer()
            if liveAudioLevel != 0 { liveAudioLevel = 0 }
        }
        refresh()
    }

    nonisolated private static func canAutomate(_ bundle: String) -> Bool {
        if let cached = AutomationPermissionCache.shared.value(for: bundle) { return cached }
        var target = AEAddressDesc()
        let data = Data(bundle.utf8)
        let status = data.withUnsafeBytes { AECreateDesc(typeApplicationBundleID, $0.baseAddress, data.count, &target) }
        guard status == noErr else { return false }
        defer { AEDisposeDesc(&target) }
        let allowed = AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, false) == noErr
        AutomationPermissionCache.shared.store(allowed, for: bundle)
        return allowed
    }

    func requestMediaAccess() {
        let bundles = NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier).filter { $0 == "com.apple.Music" || $0 == "com.spotify.client" || $0 == "com.apple.Safari" }
        Task.detached {
            for bundle in bundles {
                var target = AEAddressDesc()
                let data = Data(bundle.utf8)
                let status = data.withUnsafeBytes { AECreateDesc(typeApplicationBundleID, $0.baseAddress, data.count, &target) }
                if status == noErr { _ = AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, true); AEDisposeDesc(&target) }
            }
            AutomationPermissionCache.shared.invalidate()
            MediaQueryGate.shared.reset()
            await MainActor.run { self.refresh() }
        }
    }

    private func sendSystemMediaKey(_ code: Int) {
        for down in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            if let event = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: (code << 16) | (down ? 0xa00 : 0xb00), data2: -1) {
                event.cgEvent?.post(tap: .cghidEventTap)
            }
        }
    }

    func togglePlayPause() {
        let target = activeOrRunningApp()
        guard target == .spotify || target == .music else { sendSystemMediaKey(16); return }
        sendMediaCommand(app: target, command: "playpause")
    }

    func nextTrack() {
        let target = activeOrRunningApp()
        guard target == .spotify || target == .music else { sendSystemMediaKey(17); return }
        sendMediaCommand(app: target, command: "next track")
    }

    func previousTrack() {
        let target = activeOrRunningApp()
        guard target == .spotify || target == .music else { sendSystemMediaKey(18); return }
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

    func selectInputDevice(_ device: AudioInputDevice) {
        CoreAudioHelper.setDefaultInputDevice(device.id)
        refreshSystemAudio()
    }

    func applyArtwork(_ image: NSImage?) {
        artworkImage = image
        artworkAccentColor = image.flatMap { Self.extractVibrantAccentColor(from: $0) }
    }

    private func updateArtworkIfNeeded(track: AudioTrackInfo) {
        let identity = track.app == .music && track.hasTrack ? "Music|\(track.artworkIdentity)|\(track.title)|\(track.artist)" : track.artworkURLString
        guard identity != lastArtworkURL else { return }
        lastArtworkURL = identity
        artworkTask?.cancel(); artworkImage = nil; artworkAccentColor = nil
        guard !identity.isEmpty else { return }
        artworkTask = Task { [weak self] in
            var data: Data?
            if track.app == .music {
                data = await Task.detached(priority: .utility) { Self.queryMusicArtwork() }.value
            } else if let url = URL(string: track.artworkURLString), ["https", "http"].contains(url.scheme ?? "") {
                var request = URLRequest(url: url); request.timeoutInterval = 8
                if let (result, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200, result.count < 8_000_000 { data = result }
            }
            guard !Task.isCancelled, let self, self.lastArtworkURL == identity else { return }
            if let data, let image = NSImage(data: data) {
                self.applyArtwork(image)
            }
        }
    }

    /// Extracts a vivid, readable accent tint from album cover art (brightened for dark OLED notch readability).
    static func extractVibrantAccentColor(from image: NSImage) -> Color? {
        var rect = NSRect(origin: .zero, size: image.size)
        guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: &pixels,
                  width: side,
                  height: side,
                  bitsPerComponent: 8,
                  bytesPerRow: side * 4,
                  space: cs,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        ctx.interpolationQuality = .low
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))

        var bestScore: Double = 0
        var bestR: Double = 0, bestG: Double = 0, bestB: Double = 0
        var avgR: Double = 0, avgG: Double = 0, avgB: Double = 0, avgCount: Double = 0

        for i in stride(from: 0, to: pixels.count, by: 4) {
            let a = Double(pixels[i + 3]) / 255.0
            guard a > 0.4 else { continue }
            let r = Double(pixels[i]) / 255.0
            let g = Double(pixels[i + 1]) / 255.0
            let b = Double(pixels[i + 2]) / 255.0
            let mx = max(r, max(g, b))
            let mn = min(r, min(g, b))
            let sat = mx > 0.001 ? (mx - mn) / mx : 0
            let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
            avgR += r; avgG += g; avgB += b; avgCount += 1
            // Favor vivid, mid-to-bright pixels over washed-out white or murky black
            let lumWeight = (lum > 0.12 && lum < 0.90) ? 1.0 : 0.25
            let score = sat * (0.45 + 0.55 * mx) * lumWeight
            if score > bestScore {
                bestScore = score
                bestR = r; bestG = g; bestB = b
            }
        }

        let r: Double, g: Double, b: Double
        if bestScore > 0.16 {
            r = bestR; g = bestG; b = bestB
        } else if avgCount > 0 {
            r = avgR / avgCount; g = avgG / avgCount; b = avgB / avgCount
        } else {
            return nil
        }

        // Convert to HSB and lift brightness/saturation gently so it always glows cleanly on pure black
        let ns = NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
        var h: CGFloat = 0, s: CGFloat = 0, br: CGFloat = 0, al: CGFloat = 0
        ns.getHue(&h, saturation: &s, brightness: &br, alpha: &al)
        let tunedS = min(max(s, 0.42), 0.92)
        let tunedB = min(max(br, 0.72), 0.98)
        return Color(hue: Double(h), saturation: Double(tunedS), brightness: Double(tunedB))
    }

    nonisolated private static func queryMusicArtwork() -> Data? {
        guard canAutomate("com.apple.Music") else { return nil }
        let source = "with timeout of 1 second\ntell application \"Music\" to get raw data of artwork 1 of current track\nend timeout"
        let result = AppleScriptRunner.execute(source)
        guard result.error == nil else { return nil }
        return result.descriptor?.data
    }

    private func activeOrRunningApp() -> AudioSourceApp {
        if track.isPlaying { return track.app }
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
            MediaQueryGate.shared.reset()
            await MainActor.run { self.refresh() }
        }
    }

    nonisolated private static func querySpotify() -> AudioTrackInfo? {
        let src = """
        tell application "Spotify"
            set nbPlaybackState to player state as string
            if nbPlaybackState is "stopped" then return ""
            set nbPosition to player position
            set nbDuration to (duration of current track) / 1000
            set nbArtworkURL to artwork url of current track
            return nbPlaybackState & "|||" & (name of current track) & "|||" & (artist of current track) & "|||" & (nbPosition as string) & "|||" & (nbDuration as string) & "|||" & nbArtworkURL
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
            set nbPlaybackState to player state as string
            if nbPlaybackState is "stopped" then return ""
            set nbPosition to 0
            set nbDuration to 0
            set nbTrackTitle to "Apple Music"
            set nbArtistName to "Apple Music"
            set nbTrackIdentity to ""
            try
                set nbTrackTitle to name of current track as string
            end try
            try
                set nbArtistName to artist of current track as string
            end try
            try
                set nbPosition to player position
            end try
            try
                set nbDuration to duration of current track
            end try
            try
                set nbTrackIdentity to persistent ID of current track as string
            end try
            return nbPlaybackState & "|||" & nbTrackTitle & "|||" & nbArtistName & "|||" & (nbPosition as string) & "|||" & (nbDuration as string) & "|||" & nbTrackIdentity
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
            artworkURLString: "", artworkIdentity: p.count > 5 ? p[5] : ""
        )
    }

    nonisolated private static func querySafariMedia() -> AudioTrackInfo? {
        // Query actual media state, including background tabs. An open YouTube URL is never playback proof.
        let javascript = #"JSON.stringify((()=>{const e=[...document.querySelectorAll('video,audio')].find(v=>!v.paused&&!v.ended&&v.readyState>=2&&!v.muted&&v.volume>0);if(!e)return null;const m=navigator.mediaSession?.metadata;return {title:m?.title||document.title,artist:m?.artist||'Safari',position:e.currentTime||0,duration:Number.isFinite(e.duration)?e.duration:0,url:location.href,artwork:m?.artwork?.[0]?.src||''};})())"#
        let quoted = javascript.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let source = """
        tell application "Safari"
            set results to ""
            set checkedTabs to 0
            repeat with w in windows
                repeat with t in tabs of w
                    set checkedTabs to checkedTabs + 1
                    if checkedTabs > 24 then return results
                    try
                        set mediaJSON to do JavaScript "\(quoted)" in t
                        if mediaJSON is not "null" and mediaJSON is not "" then return mediaJSON
                    on error messageText number errorNumber
                        if errorNumber is -1743 or messageText contains "JavaScript" then return "NOTCHBUDDY_JS_PERMISSION"
                    end try
                end repeat
            end repeat
            return results
        end tell
        """
        guard let out = executeAppleScript(source) else { return nil }
        if out == "NOTCHBUDDY_JS_PERMISSION" {
            MediaQueryGate.shared.backoff("script.Safari", for: 120)
            UserDefaults.standard.set("For Safari track details, enable Safari → Settings → Advanced → Show features for web developers, then Develop → Allow JavaScript from Apple Events. Native audio indicators are used without it.", forKey: "nb.safariMediaStatus")
            return nil
        }
        MediaQueryGate.shared.clearBackoff("script.Safari")
        UserDefaults.standard.removeObject(forKey: "nb.safariMediaStatus")
        guard let data = out.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let title = object["title"] as? String else { return nil }
        let sourceURL = object["url"] as? String ?? ""
        let thumbnail = Self.youTubeThumbnail(sourceURL) ?? (object["artwork"] as? String ?? "")
        return AudioTrackInfo(app: .browser, title: title.replacingOccurrences(of: " - YouTube", with: ""), artist: sourceURL.contains("youtube.com") ? "YouTube · Safari" : (object["artist"] as? String ?? "Safari"), isPlaying: true, hasTrack: true, position: object["position"] as? Double ?? 0, duration: object["duration"] as? Double ?? 0, artworkURLString: thumbnail, sourceURLString: sourceURL)
    }

    nonisolated static func youTubeThumbnail(_ value: String) -> String? {
        guard let url = URLComponents(string: value), let host = url.host?.lowercased(), host == "youtube.com" || host.hasSuffix(".youtube.com") || host == "youtu.be" else { return nil }
        let id = host == "youtu.be" ? url.path.split(separator: "/").last.map(String.init) : url.queryItems?.first(where: { $0.name == "v" })?.value
        guard let id, id.count == 11, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
        return "https://i.ytimg.com/vi/\(id)/hqdefault.jpg"
    }

    nonisolated private static func executeAppleScript(_ source: String) -> String? {
        let app = source.contains("Safari") ? "Safari" : source.contains("Music") ? "Music" : source.contains("Spotify") ? "Spotify" : "Player"
        let result = AppleScriptRunner.execute("with timeout of 1 second\n" + source + "\nend timeout")
        if let error = result.error {
            let code = error["NSAppleScriptErrorNumber"] as? Int ?? 0
            if code == -1712 || code == -600 || code == -609 {
                // Timed out / app not responding: don't hammer the same script every poll.
                MediaQueryGate.shared.backoff("script.\(app)", for: 15)
            }
            UserDefaults.standard.set(String((error["NSAppleScriptErrorBriefMessage"] as? String ?? "Player query failed").prefix(160)), forKey: "nb.mediaScriptStatus.\(app)")
            UserDefaults.standard.set(["app": app, "code": error["NSAppleScriptErrorNumber"] ?? 0, "message": String((error["NSAppleScriptErrorBriefMessage"] as? String ?? "Player query failed").prefix(160))], forKey: "nb.lastMediaScriptError")
            return nil
        }
        MediaQueryGate.shared.clearBackoff("script.\(app)")
        UserDefaults.standard.set("OK", forKey: "nb.mediaScriptStatus.\(app)")
        return result.descriptor?.stringValue
    }
}
