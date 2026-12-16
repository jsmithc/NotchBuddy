import Accelerate
import CoreAudio
import Foundation

/// Only numerical levels survive the audio callback. Samples are never saved or transmitted.
final class AudioSignalState: @unchecked Sendable {
    private let lock = NSLock()
    private var lastSound: UInt64 = 0
    private var lastPeak: Float = 0
    private var lastPeakAt: UInt64 = 0
    private var _isRunning = false
    private var _status = "Detect other apps with system audio permission."
    func record(peak: Float, at time: UInt64) {
        guard peak.isFinite, lock.try() else { return }
        if peak > 0.00001 {
            lastSound = time
        }
        lastPeak = lastPeak * 0.45 + max(0, peak) * 0.55
        lastPeakAt = time
        lock.unlock()
    }
    func set(running: Bool, status: String) {
        lock.lock(); defer { lock.unlock() }
        _isRunning = running; _status = status
        if !running { lastSound = 0; lastPeak = 0; lastPeakAt = 0 }
    }
    func snapshot(now: UInt64 = DispatchTime.now().uptimeNanoseconds) -> (running: Bool, hasSound: Bool, status: String) {
        lock.lock(); defer { lock.unlock() }
        return (_isRunning, _isRunning && lastSound > 0 && now >= lastSound && now - lastSound < 1_000_000_000, _status)
    }
    func normalizedLevel(now: UInt64 = DispatchTime.now().uptimeNanoseconds) -> Double {
        lock.lock(); defer { lock.unlock() }
        guard _isRunning, lastPeakAt > 0, now >= lastPeakAt, now - lastPeakAt < 350_000_000 else { return 0 }
        let scaled = min(max(Double(lastPeak) * 2.8, 0.0), 1.0)
        return pow(scaled, 0.65)
    }
}

final class SystemAudioSignalMonitor: @unchecked Sendable {
    let state = AudioSignalState()
    private let queue = DispatchQueue(label: "local.notchbuddy.sound-levels", qos: .utility)
    private var tap: AudioObjectID = 0
    private var aggregate: AudioObjectID = 0
    private var ioProc: AudioDeviceIOProcID?

    func start() {
        queue.async { [self] in
            guard #available(macOS 14.2, *) else {
                state.set(running: false, status: "System audio detection needs macOS 14.2 or later.")
                return
            }
            guard tap == 0 else { return }
            do { try createTap() }
            catch {
                destroyTap()
                state.set(running: false, status: "Sound detection unavailable. Allow NotchBuddy in System Settings → Privacy & Security → Screen & System Audio Recording, then retry.")
            }
        }
    }
    func stop() { queue.async { [self] in destroyTap() } }

    @available(macOS 14.2, *)
    private func createTap() throws {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.name = "NotchBuddy sound detection"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try check(AudioHardwareCreateProcessTap(description, &tap))
        var format = AudioStreamBasicDescription()
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        try check(AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format))
        guard format.mFormatID == kAudioFormatLinearPCM, format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mBitsPerChannel == 32 else { throw URLError(.cannotDecodeContentData) }
        let spec: [String: Any] = [
            kAudioAggregateDeviceNameKey: "NotchBuddy private sound meter",
            kAudioAggregateDeviceUIDKey: "local.notchbuddy.sound.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: false,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]]
        ]
        try check(AudioHardwareCreateAggregateDevice(spec as CFDictionary, &aggregate))
        let levels = state
        try check(AudioDeviceCreateIOProcIDWithBlock(&ioProc, aggregate, nil) { _, input, _, _, _ in
            var highest: Float = 0
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            for buffer in buffers {
                guard let data = buffer.mData else { continue }
                let samples = data.assumingMemoryBound(to: Float.self)
                let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
                guard count > 0 else { continue }
                var peak: Float = 0
                vDSP_maxmgv(samples, 1, &peak, vDSP_Length(count))
                if peak.isFinite { highest = max(highest, peak) }
            }
            levels.record(peak: highest, at: DispatchTime.now().uptimeNanoseconds)
        })
        state.set(running: true, status: "Measuring sound levels on this Mac. No audio is saved.")
        try check(AudioDeviceStart(aggregate, ioProc))
    }

    private func destroyTap() {
        if aggregate != 0 {
            if let ioProc {
                AudioDeviceStop(aggregate, ioProc)
                AudioDeviceDestroyIOProcID(aggregate, ioProc)
            }
            AudioHardwareDestroyAggregateDevice(aggregate)
        }
        if tap != 0, #available(macOS 14.2, *) { AudioHardwareDestroyProcessTap(tap) }
        ioProc = nil; aggregate = 0; tap = 0
        state.set(running: false, status: "System sound detection is off.")
    }
    private func check(_ status: OSStatus) throws {
        guard status == noErr else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}

enum PlaybackResolver {
    static func resolve(candidates: [AudioTrackInfo], signal: Bool, generic: AudioTrackInfo) -> AudioTrackInfo {
        // A paused known player overrides its own stale system Now Playing entry.
        let pausedTitles = Set(candidates.filter { !$0.isPlaying && $0.app != .system }.map { $0.title.lowercased() })
        if let playing = candidates.first(where: { $0.isPlaying && $0.app != .system }) { return playing }
        if let system = candidates.first(where: { $0.isPlaying && !pausedTitles.contains($0.title.lowercased()) }) { return system }
        if signal { return generic }
        var paused = candidates.first(where: { !$0.isPlaying }) ?? candidates.first ?? AudioTrackInfo()
        paused.isPlaying = false
        return paused
    }
}
