import AppKit
import Foundation
import SwiftUI

// Visual + runtime self-test for the drop-down Volume & Brightness HUDs
if let idx = CommandLine.arguments.firstIndex(of: "--test-hud"),
   idx + 1 < CommandLine.arguments.count {
    let outDir = URL(fileURLWithPath: CommandLine.arguments[idx + 1], isDirectory: true)
    try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)

    let state = BuddyState()
    let geom = NotchGeometry.current()
    print("NotchGeometry: width=\(geom.notchWidth), height=\(geom.notchHeight), physical=\(geom.hasPhysicalNotch)")
    print("AXIsProcessTrusted: \(state.hud.hasAccessibilityPermission), tapActive: \(state.hud.isInterceptingNativeHUD)")
    print("CoreAudio volume: \(CoreAudioHelper.outputVolume() ?? -1), muted: \(CoreAudioHelper.isOutputMuted())")
    print("Brightness: \(BrightnessController.currentBrightness() ?? -1)")

    let cases: [(String, SystemHUDKind)] = [
        ("hud_volume.png", .volume(level: 0.62, muted: false)),
        ("hud_brightness.png", .brightness(level: 0.75))
    ]
    for (filename, kind) in cases {
        state.hud.activeHUD = kind
        let view = NotchBuddyView(state: state, geometry: geom)
            .background(Color(red: 0.18, green: 0.24, blue: 0.34)) // wallpaper backdrop for visual verification
        let hosting = NSHostingView(rootView: view)
        let size = NSSize(width: 340, height: 100)
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.layoutSubtreeIfNeeded()
        if let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: outDir.appendingPathComponent(filename))
                print("Rendered \(filename) (\(png.count) bytes)")
            }
        }
    }
    state.stop()
    exit(0)
}

private actor TestSink {
    var finalText = ""
    var events: [ToolEvent] = []
    func addEvent(_ ev: ToolEvent) { events.append(ev) }
    func resetText() { finalText = "" }
    func setText(_ t: String) { finalText = t }
}

// CLI test harness for live verification & prompt tuning of tool calling + web search:
// NotchBuddy --test-agent <endpoint> <model> "<prompt>"
if let idx = CommandLine.arguments.firstIndex(of: "--test-agent"),
   idx + 3 < CommandLine.arguments.count {
    let endpoint = CommandLine.arguments[idx + 1]
    let model = CommandLine.arguments[idx + 2]
    let prompt = CommandLine.arguments[idx + 3]

    let tier = ModelSizeTier.classify(modelName: model, provider: .lapis)
    setbuf(stdout, nil)
    print("Model: \(model) | Tier: \(tier.badgeLabel)")
    print("Prompt: \(prompt)")

    var done = false
    let sink = TestSink()
    Task.detached {
        do {
            try await AIChatController.runAgentLoop(
                provider: .lapis,
                endpoint: endpoint,
                model: model,
                apiKey: "",
                persona: .assistant,
                history: [ChatMessage(role: .user, text: prompt, attachmentName: nil, timestamp: Date())],
                latestAttachment: nil,
                onToolStatus: { st in
                    if let st { print("  [status] \(st)") }
                },
                onToolEvent: { ev in
                    await sink.addEvent(ev)
                    print("  [tool] \(ev.toolName): \(ev.summary) (ok=\(ev.succeeded))")
                },
                onResetAnswerText: { await sink.resetText() },
                onTextUpdate: { await sink.setText($0) }
            )
            let count = await sink.events.count
            let answer = await sink.finalText
            print("Tool calls made: \(count)")
            print("Final Answer:\n\(answer)")
        } catch {
            print("ERROR: \(error.localizedDescription)")
        }
        await MainActor.run { done = true }
    }
    while !done {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
