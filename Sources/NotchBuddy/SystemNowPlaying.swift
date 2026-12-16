import AppKit
import Foundation

/// Optional Now Playing metadata. CoreAudio remains the source of truth for unregistered apps.
@MainActor final class SystemNowPlaying {
    private typealias Fetch = @convention(c) (DispatchQueue, @escaping @convention(block) (NSDictionary?) -> Void) -> Void
    private static let framework = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY)
    private static let fetch: Fetch? = framework.flatMap { dlsym($0, "MRMediaRemoteGetNowPlayingInfo") }.map { unsafeBitCast($0, to: Fetch.self) }
    private var continuation: CheckedContinuation<AudioTrackInfo?, Never>?
    private var didFinish = false
    static func current() async -> AudioTrackInfo? {
        guard let fetch else { return nil }
        let receiver = SystemNowPlaying()
        return await withCheckedContinuation { continuation in
            receiver.continuation = continuation
            fetch(.main) { dict in
                // Copy scalar metadata before crossing the isolation boundary.
                let title = dict?["kMRMediaRemoteNowPlayingInfoTitle"] as? String
                let artist = dict?["kMRMediaRemoteNowPlayingInfoArtist"] as? String
                let rate = (dict?["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue ?? 0
                let duration = (dict?["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue ?? 0
                let elapsed = (dict?["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)?.doubleValue ?? 0
                Task { @MainActor in
                    receiver.finish(title.map { AudioTrackInfo(app: .system, title: $0, artist: artist ?? "Now playing", isPlaying: rate > 0, hasTrack: true, position: elapsed, duration: duration) })
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { receiver.finish(nil) }
        }
    }
    private func finish(_ track: AudioTrackInfo?) {
        guard !didFinish else { return }
        didFinish = true
        continuation?.resume(returning: track)
        continuation = nil
    }
}
