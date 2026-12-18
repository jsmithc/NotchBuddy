@preconcurrency import AVFoundation
import AppKit
import Foundation
import Observation
import SwiftUI

/// NSAppleScript is not thread-safe. Route every script through one serial queue so
/// background media polling and the main thread never compile or run scripts at once.
///
/// Compiling an AppleScript triggers macOS's interpreter security scan (XProtect/YARA),
/// which is expensive and runs in-process. Media polling executes the same handful of
/// scripts every couple of seconds, so keep the compiled NSAppleScript objects alive
/// instead of recompiling (and rescanning) them on every poll.
enum AppleScriptRunner {
    private static let queue = DispatchQueue(label: "local.notchbuddy.applescript", qos: .userInitiated)
    // Only touched inside `queue.sync` below.
    nonisolated(unsafe) private static var compiledScripts: [String: NSAppleScript] = [:]
    nonisolated(unsafe) private static var failedSources: Set<String> = []
    private static let cacheLimit = 96

    static func execute(_ source: String) -> (descriptor: NSAppleEventDescriptor?, error: NSDictionary?) {
        queue.sync {
            if failedSources.contains(source) { return (nil, nil) }
            let script: NSAppleScript
            if let cached = compiledScripts[source] {
                script = cached
            } else {
                // NSAppleScript(source:) compiles the script (and triggers the system
                // script security scan) during initialization, so keep it alive.
                guard let fresh = NSAppleScript(source: source) else {
                    if failedSources.count >= cacheLimit { failedSources.removeAll(keepingCapacity: true) }
                    failedSources.insert(source)
                    return (nil, nil)
                }
                if compiledScripts.count >= cacheLimit {
                    compiledScripts.removeAll(keepingCapacity: true)
                }
                compiledScripts[source] = fresh
                script = fresh
            }
            var error: NSDictionary?
            let descriptor = script.executeAndReturnError(&error)
            if error != nil { return (nil, error) }
            return (descriptor, nil)
        }
    }
}

@MainActor
@Observable
final class TimerController {
    var totalSeconds: Int = 15 * 60
    var remainingSeconds: Int = 15 * 60
    var isRunning: Bool = false

    private var timer: Timer?

    var formattedRemaining: String {
        String(format: "%02d:%02d", remainingSeconds / 60, remainingSeconds % 60)
    }

    func setPreset(minutes: Int) {
        pause()
        totalSeconds = max(60, minutes * 60)
        remainingSeconds = totalSeconds
    }

    func toggle() {
        isRunning ? pause() : start()
    }

    func start() {
        guard !isRunning else { return }
        if remainingSeconds <= 0 { remainingSeconds = totalSeconds }
        isRunning = true
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    func pause() {
        isRunning = false
        timer?.invalidate()
        timer = nil
    }

    func reset() {
        pause()
        remainingSeconds = totalSeconds
    }

    private func tick() {
        if remainingSeconds > 1 {
            remainingSeconds -= 1
        } else {
            remainingSeconds = 0
            pause()
            NSSound(named: NSSound.Name("Glass"))?.play()
        }
    }
}

struct CameraMirrorView: NSViewRepresentable {
    func makeNSView(context: Context) -> CameraPreviewNSView {
        let view = CameraPreviewNSView()
        view.startSession()
        return view
    }

    func updateNSView(_ nsView: CameraPreviewNSView, context: Context) {}

    static func dismantleNSView(_ nsView: CameraPreviewNSView, coordinator: ()) {
        nsView.stopSession()
    }
}

final class CameraPreviewNSView: NSView {
    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private let sessionQueue = DispatchQueue(label: "local.notchbuddy.camera")
    private var isConfigured = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0.08, alpha: 1.0).cgColor
        layer?.cornerRadius = 12
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        previewLayer?.frame = bounds
    }

    func startSession() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted {
                    DispatchQueue.main.async { self?.configureAndStart() }
                }
            }
        default:
            break
        }
    }

    func stopSession() {
        let captureSession = session
        sessionQueue.async {
            if captureSession.isRunning {
                captureSession.stopRunning()
            }
        }
    }

    private func configureAndStart() {
        let captureSession = session
        if !isConfigured {
            isConfigured = true
            let preview = AVCaptureVideoPreviewLayer(session: captureSession)
            preview.videoGravity = .resizeAspectFill
            preview.frame = bounds
            if let conn = preview.connection, conn.isVideoMirroringSupported {
                conn.automaticallyAdjustsVideoMirroring = false
                conn.isVideoMirrored = true
            }
            layer?.addSublayer(preview)
            self.previewLayer = preview

            sessionQueue.async {
                captureSession.beginConfiguration()
                captureSession.sessionPreset = .medium
                if let device = AVCaptureDevice.default(for: .video),
                   let input = try? AVCaptureDeviceInput(device: device),
                   captureSession.canAddInput(input) {
                    captureSession.addInput(input)
                }
                captureSession.commitConfiguration()
                captureSession.startRunning()
            }
        } else {
            sessionQueue.async {
                if !captureSession.isRunning {
                    captureSession.startRunning()
                }
            }
        }
    }
}
