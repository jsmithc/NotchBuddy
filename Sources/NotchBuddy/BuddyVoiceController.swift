import AppKit
import ApplicationServices
@preconcurrency import AVFoundation
import Foundation
import Observation
@preconcurrency import Speech

/// Intercepts the Apple Silicon MacBook Microphone / Dictation key (F5, hardware keycode 176 / 0xB0)
/// strictly while NotchBuddy is running and turns it into Push-to-Talk voice chat for Buddy.
/// When NotchBuddy is quit or disabled, macOS immediately restores normal Microphone/Dictation key behavior.
@MainActor
@Observable
final class BuddyVoiceController {
    enum Phase: Equatable {
        case idle
        case listening
        case transcribing
        case error(String)

        var isActive: Bool {
            switch self {
            case .listening, .transcribing: return true
            case .idle, .error: return false
            }
        }
    }

    var phase: Phase = .idle
    var liveTranscript: String = ""
    var audioLevel: Double = 0.0
    var isKeyTapActive: Bool = false
    var isHoldingMicKey: Bool = false
    var speechAuthorized: Bool = false
    var micAuthorized: Bool = false
    var statusMessage: String = ""

    var enabled: Bool = true {
        didSet {
            if enabled {
                tryStartKeyTap()
            } else {
                cancelListening()
                stopKeyTap()
            }
            refreshStatusMessage()
        }
    }

    var onTranscriptReady: (@MainActor (String) -> Void)?
    var onVoiceHUDShown: (@MainActor () -> Void)?
    @ObservationIgnored private let replySynthesizer = AVSpeechSynthesizer()

    private static let micHardwareKeyCode: Int64 = 176 // 0xB0: Apple Silicon F5 Dictation / Microphone key
    private static weak var shared: BuddyVoiceController?

    @ObservationIgnored private var eventTap: CFMachPort?
    @ObservationIgnored private var runLoopSource: CFRunLoopSource?
    @ObservationIgnored private var audioEngine: AVAudioEngine?
    @ObservationIgnored private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var recognitionTask: SFSpeechRecognitionTask?
    @ObservationIgnored private var speechRecognizer: SFSpeechRecognizer?

    @ObservationIgnored private var pressStartedAt: Date?
    @ObservationIgnored private var maxDurationTask: Task<Void, Never>?
    @ObservationIgnored private var finalizeTask: Task<Void, Never>?
    @ObservationIgnored private var errorDismissTask: Task<Void, Never>?
    @ObservationIgnored private var hasDeliveredCurrentSession = false

    init() {
        Self.shared = self
        refreshPermissionState()
        if ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" {
            tryStartKeyTap()
        }
        refreshStatusMessage()
    }

    func stop() {
        cancelListening()
        stopKeyTap()
        replySynthesizer.stopSpeaking(at: .immediate)
    }

    /// Reads a Buddy reply aloud when the user turns on spoken replies in settings.
    func speak(_ raw: String) {
        guard phase == .idle else { return }
        let clean = Self.spokenText(from: raw)
        guard !clean.isEmpty else { return }
        if replySynthesizer.isSpeaking {
            replySynthesizer.stopSpeaking(at: .immediate)
        }
        let utterance = AVSpeechUtterance(string: clean)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        replySynthesizer.speak(utterance)
    }

    static func spokenText(from raw: String) -> String {
        var text = raw
        if let code = try? NSRegularExpression(pattern: #"```[\s\S]*?```"#) {
            text = code.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " code block omitted. ")
        }
        for pattern in ["**", "__", "`", "#", "* ", "- "] {
            text = text.replacingOccurrences(of: pattern, with: " ")
        }
        let collapsed = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        if collapsed.count <= 700 { return collapsed }
        return String(collapsed.prefix(700)).trimmingCharacters(in: .whitespaces) + "…"
    }

    func recheckAccessibilityAndPermissions() {
        refreshPermissionState()
        if enabled && eventTap == nil && ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" {
            tryStartKeyTap()
        } else if !AXIsProcessTrusted() && eventTap != nil {
            stopKeyTap()
        }
        refreshStatusMessage()
        if !CommandLine.arguments.dropFirst().contains(where: { $0.hasPrefix("--") }) {
            UserDefaults.standard.set(isKeyTapActive, forKey: "nb.liveMicKeyTapActive")
        }
    }

    func refreshPermissionState() {
        speechAuthorized = (SFSpeechRecognizer.authorizationStatus() == .authorized)
        micAuthorized = (AVCaptureDevice.authorizationStatus(for: .audio) == .authorized)
    }

    func requestVoicePermissions() {
        Task { @MainActor in
            _ = await ensureVoicePermissions()
            refreshPermissionState()
            refreshStatusMessage()
        }
    }

    func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    func openSpeechSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition") {
            NSWorkspace.shared.open(url)
        }
    }

    private func refreshStatusMessage() {
        if !enabled {
            statusMessage = "Push-to-talk off. macOS handles the Microphone key normally."
        } else if !AXIsProcessTrusted() {
            statusMessage = "Grant Accessibility so NotchBuddy can intercept the Microphone key (F5)."
        } else if !isKeyTapActive {
            statusMessage = "Mic-key tap inactive. Click Recheck or relaunch NotchBuddy."
        } else if !micAuthorized || !speechAuthorized {
            statusMessage = "Mic key ready (hold F5) · will request Mic & Speech access on first use."
        } else {
            statusMessage = "Hold the MacBook Microphone key (F5) to talk to Buddy. Normal macOS behavior resumes when NotchBuddy is closed."
        }
    }

    // MARK: - CGEventTap for Apple Silicon Microphone Key (keycode 176)

    private func tryStartKeyTap() {
        guard enabled, eventTap == nil else { return }
        guard AXIsProcessTrusted() else {
            isKeyTapActive = false
            return
        }

        let mask: CGEventMask =
            (CGEventMask(1) << CGEventType.keyDown.rawValue)
            | (CGEventMask(1) << CGEventType.keyUp.rawValue)

        let callback: CGEventTapCallBack = { _, type, cgEvent, _ in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                Task { @MainActor in
                    if let tap = BuddyVoiceController.shared?.eventTap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                }
                return Unmanaged.passUnretained(cgEvent)
            }

            guard type == .keyDown || type == .keyUp else {
                return Unmanaged.passUnretained(cgEvent)
            }

            let keyCode = cgEvent.getIntegerValueField(.keyboardEventKeycode)
            guard keyCode == BuddyVoiceController.micHardwareKeyCode else {
                return Unmanaged.passUnretained(cgEvent)
            }

            // Swallow BOTH keyDown (including repeats) and keyUp so macOS Dictation never activates
            let isRepeat = cgEvent.getIntegerValueField(.keyboardEventAutorepeat) != 0
            if type == .keyDown {
                if !isRepeat {
                    Task { @MainActor in
                        BuddyVoiceController.shared?.handleMicKeyDown()
                    }
                }
                return nil
            } else {
                Task { @MainActor in
                    BuddyVoiceController.shared?.handleMicKeyUp()
                }
                return nil
            }
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: nil
        ) else {
            isKeyTapActive = false
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.eventTap = tap
        self.runLoopSource = source
        self.isKeyTapActive = true
    }

    private func stopKeyTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isKeyTapActive = false
    }

    // MARK: - Push-to-Talk & Button Controls

    func handleMicKeyDown() {
        guard enabled else { return }
        if isHoldingMicKey || phase == .listening { return }
        isHoldingMicKey = true
        pressStartedAt = Date()
        startListening()
    }

    func handleMicKeyUp() {
        guard isHoldingMicKey || phase == .listening else { return }
        isHoldingMicKey = false
        let heldSeconds = pressStartedAt.map { Date().timeIntervalSince($0) } ?? 0
        pressStartedAt = nil

        // Ignore tiny accidental brushes with no captured words
        if heldSeconds < 0.22 && liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            cancelListening()
            return
        }
        finishListeningAndSend()
    }

    func toggleManualListening() {
        switch phase {
        case .listening:
            isHoldingMicKey = false
            pressStartedAt = nil
            finishListeningAndSend()
        case .transcribing:
            cancelListening()
        case .idle, .error:
            isHoldingMicKey = false
            pressStartedAt = Date()
            startListening()
        }
    }

    func cancelListening() {
        maxDurationTask?.cancel()
        maxDurationTask = nil
        finalizeTask?.cancel()
        finalizeTask = nil
        errorDismissTask?.cancel()
        errorDismissTask = nil
        isHoldingMicKey = false
        pressStartedAt = nil
        teardownAudioAndRecognition()
        liveTranscript = ""
        audioLevel = 0.0
        phase = .idle
    }

    // MARK: - Audio Capture & Apple Speech Recognition

    func startListening() {
        errorDismissTask?.cancel()
        errorDismissTask = nil
        finalizeTask?.cancel()
        finalizeTask = nil

        if CoreAudioHelper.isInputMuted() {
            showTransientError("System mic is muted — unmute to talk")
            isHoldingMicKey = false
            return
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            let granted = await self.ensureVoicePermissions()
            self.refreshPermissionState()
            self.refreshStatusMessage()
            guard granted else {
                self.isHoldingMicKey = false
                self.showTransientError("Enable Microphone & Speech Recognition in Settings")
                return
            }

            // If user already released key while permission prompt was open, don't start stuck
            if self.pressStartedAt == nil && !self.isHoldingMicKey {
                return
            }

            self.beginRecognitionSession()
        }
    }

    private func ensureVoicePermissions() async -> Bool {
        let micOK: Bool
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            micOK = true
        case .notDetermined:
            micOK = await Self.requestMicrophoneAccess()
        default:
            micOK = false
        }
        guard micOK else { return false }

        let speechStatus = SFSpeechRecognizer.authorizationStatus()
        if speechStatus == .authorized { return true }
        if speechStatus == .notDetermined {
            return await Self.requestSpeechAuthorization() == .authorized
        }
        return false
    }

    /// System permission callbacks arrive on a background queue. Keep them outside this
    /// main-actor class so the closure is not isolated to the main thread.
    nonisolated private static func requestMicrophoneAccess() async -> Bool {
        await withCheckedContinuation { cont in
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                cont.resume(returning: granted)
            }
        }
    }

    nonisolated private static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status)
            }
        }
    }

    private func beginRecognitionSession() {
        teardownAudioAndRecognition()
        hasDeliveredCurrentSession = false
        liveTranscript = ""
        audioLevel = 0.05

        let recognizer = SFSpeechRecognizer(locale: .current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        guard let recognizer, recognizer.isAvailable else {
            isHoldingMicKey = false
            showTransientError("Speech recognizer unavailable")
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0 && format.channelCount > 0 else {
            isHoldingMicKey = false
            showTransientError("No active microphone input found")
            return
        }

        self.speechRecognizer = recognizer
        self.recognitionRequest = request
        self.audioEngine = engine
        self.phase = .listening
        self.onVoiceHUDShown?()

        // Install the real-time tap from a nonisolated helper: the audio callback runs on a
        // background queue, so it must not inherit main-actor isolation.
        Self.installAudioTap(on: inputNode, request: request, format: format) { [weak self] level in
            Task { @MainActor [weak self] in
                guard let self, self.phase == .listening else { return }
                self.audioLevel = self.audioLevel * 0.45 + level * 0.55
            }
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            teardownAudioAndRecognition()
            isHoldingMicKey = false
            showTransientError("Could not start mic: \(error.localizedDescription)")
            return
        }

        // Speech delivers results on a background queue, so keep this closure @Sendable
        // and hand plain values to the main actor.
        let onSpeechUpdate: @Sendable (SFSpeechRecognitionResult?, Error?) -> Void = { [weak self] result, error in
            let text = result?.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let isFinal = result?.isFinal ?? false
            let errorMessage = error?.localizedDescription
            let errorCode = (error as NSError?)?.code
            Task { @MainActor [weak self] in
                guard let self else { return }
                if !text.isEmpty {
                    self.liveTranscript = text
                }
                if isFinal && self.phase == .transcribing {
                    self.deliverTranscriptAndReset()
                }
                if errorMessage != nil {
                    // Ignore normal cancellation errors after user stops talking
                    if self.phase == .transcribing {
                        self.deliverTranscriptAndReset()
                    } else if self.phase == .listening {
                        if errorCode != 216 && errorCode != 301 {
                            self.showTransientError(errorMessage ?? "Speech error")
                        }
                    }
                }
            }
        }
        recognitionTask = recognizer.recognitionTask(with: request, resultHandler: onSpeechUpdate)

        // Safety cap at 60 seconds so a stuck key never records indefinitely
        maxDurationTask?.cancel()
        maxDurationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard let self, !Task.isCancelled, self.phase == .listening else { return }
            self.isHoldingMicKey = false
            self.finishListeningAndSend()
        }
    }

    func finishListeningAndSend() {
        maxDurationTask?.cancel()
        maxDurationTask = nil

        guard phase == .listening else { return }
        phase = .transcribing
        audioLevel = 0.0

        // Stop mic input cleanly and signal end-of-audio so recognizer flushes final words
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        recognitionRequest?.endAudio()

        finalizeTask?.cancel()
        finalizeTask = Task { @MainActor [weak self] in
            // Allow final partial tokens up to 650ms to settle
            try? await Task.sleep(for: .milliseconds(650))
            guard let self, !Task.isCancelled else { return }
            self.deliverTranscriptAndReset()
        }
    }

    private func deliverTranscriptAndReset() {
        guard !hasDeliveredCurrentSession else { return }
        hasDeliveredCurrentSession = true

        finalizeTask?.cancel()
        finalizeTask = nil
        maxDurationTask?.cancel()
        maxDurationTask = nil

        let finalText = liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        teardownAudioAndRecognition()
        liveTranscript = ""
        audioLevel = 0.0
        phase = .idle

        guard !finalText.isEmpty else { return }
        onTranscriptReady?(finalText)
    }

    private func teardownAudioAndRecognition() {
        if let engine = audioEngine {
            if engine.isRunning {
                engine.stop()
            }
            engine.inputNode.removeTap(onBus: 0)
        }
        audioEngine = nil
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        speechRecognizer = nil
    }

    private func showTransientError(_ message: String) {
        teardownAudioAndRecognition()
        audioLevel = 0.0
        liveTranscript = ""
        phase = .error(message)
        onVoiceHUDShown?()

        errorDismissTask?.cancel()
        errorDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3.2))
            guard let self, !Task.isCancelled else { return }
            if case .error = self.phase {
                self.phase = .idle
            }
        }
    }

    /// Installs the real-time mic tap outside main-actor isolation. AVAudioEngine calls
    /// this block on its own audio thread.
    nonisolated private static func installAudioTap(
        on inputNode: AVAudioInputNode,
        request: SFSpeechAudioBufferRecognitionRequest,
        format: AVAudioFormat,
        onLevel: @escaping @Sendable (Double) -> Void
    ) {
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
            onLevel(Self.computeNormalizedLevel(buffer: buffer))
        }
    }

    nonisolated private static func computeNormalizedLevel(buffer: AVAudioPCMBuffer) -> Double {
        guard let channelData = buffer.floatChannelData else { return 0 }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return 0 }
        let samples = channelData[0]
        var sumSquares: Float = 0
        let strideStep = max(1, frameLength / 128)
        var count = 0
        var idx = 0
        while idx < frameLength {
            let s = samples[idx]
            sumSquares += s * s
            count += 1
            idx += strideStep
        }
        let rms = sqrt(sumSquares / Float(max(1, count)))
        // Map typical speech RMS (~0.008–0.18) smoothly into 0.06...1.0
        let scaled = min(max(Double(rms) * 8.5, 0.0), 1.0)
        return pow(scaled, 0.62)
    }
}
