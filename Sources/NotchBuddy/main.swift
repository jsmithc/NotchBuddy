import AppKit
import Foundation
import SwiftUI

if Verification.runIfRequested() { exit(0) }

// Visual verification renderer for all 5 default Buddys + custom AI-designed styles
if let idx = CommandLine.arguments.firstIndex(of: "--test-buddys"),
   idx + 1 < CommandLine.arguments.count {
    let outDir = URL(fileURLWithPath: CommandLine.arguments[idx + 1], isDirectory: true)
    try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)

    func renderView<V: View>(_ view: V, size: NSSize, to filename: String) {
        let hosting = NSHostingView(rootView: view)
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

    let palette: [(BuddyPetKind, Color)] = [
        (.orb, Color(red: 0.72, green: 0.52, blue: 1.00)),
        (.cat, Color(red: 1.00, green: 0.58, blue: 0.74)),
        (.pup, Color(red: 1.00, green: 0.76, blue: 0.34)),
        (.spirit, Color(red: 0.24, green: 0.88, blue: 0.72)),
        (.bot, Color(red: 0.32, green: 0.78, blue: 1.00))
    ]
    let phases: [(String, BuddyMood, Double)] = [
        ("Idle A", .idle, 0.25),
        ("Idle B", .idle, 1.35),
        ("Speaking", .speaking, 0.80),
        ("Searching", .searching, 1.15),
        ("Happy", .happy, 0.65)
    ]

    let defaultsSheet = VStack(alignment: .leading, spacing: 12) {
        Text("NotchBuddy v1.5.0 — Default Buddys Polish & Animation Pass")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.white)
        HStack(spacing: 12) {
            Text("Buddy").frame(width: 68, alignment: .leading)
            ForEach(phases, id: \.0) { col in
                Text(col.0).frame(width: 90, alignment: .center)
            }
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(.white.opacity(0.65))

        ForEach(palette, id: \.0) { item in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.0.rawValue).font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                    Text(item.0.subtitle).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.55))
                }
                .frame(width: 68, alignment: .leading)

                ForEach(phases, id: \.0) { col in
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
                            )
                        BuddyPetView(
                            kind: item.0,
                            accessory: .none,
                            color: item.1,
                            mood: col.1,
                            size: 56,
                            interactive: false,
                            fixedTime: col.2
                        )
                    }
                    .frame(width: 90, height: 84)
                }
            }
        }
    }
    .padding(18)
    .background(Color.black)
    .preferredColorScheme(.dark)

    renderView(defaultsSheet, size: NSSize(width: 610, height: 530), to: "default_buddys.png")

    let customSamples: [CustomBuddyStyle] = [
        CustomBuddyStyle.from(arguments: [
            "name": "Sakura Kitsune",
            "body_shape": "round",
            "primary_hex": "#FF9EC7",
            "accent_hex": "#FFF0F5",
            "top_feature": "fox_ears",
            "side_feature": "angel_wings",
            "eye_style": "starry",
            "motion": "float",
            "anim_speed": "calm",
            "aura": "sparkles"
        ]),
        CustomBuddyStyle.from(arguments: [
            "name": "Thunder Dragon",
            "body_shape": "hex",
            "primary_hex": "#3B82F6",
            "accent_hex": "#FDE047",
            "top_feature": "horns",
            "side_feature": "bat_wings",
            "eye_style": "cat",
            "motion": "orbit",
            "anim_speed": "energetic",
            "aura": "embers"
        ]),
        CustomBuddyStyle.from(arguments: [
            "name": "Matcha Frog",
            "body_shape": "cloud",
            "primary_hex": "#4ADE80",
            "accent_hex": "#FEF08A",
            "top_feature": "sprout",
            "side_feature": "blush",
            "eye_style": "kawaii",
            "motion": "bounce",
            "anim_speed": "lively",
            "aura": "fireflies"
        ])
    ]

    let customSheet = VStack(alignment: .leading, spacing: 12) {
        Text("NotchBuddy v1.5.0 — AI-Designed Custom Buddy Styles")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.white)

        ForEach(customSamples) { style in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(style.name).font(.system(size: 11.5, weight: .bold)).foregroundStyle(.white)
                    Text("\(style.motion.rawValue) · \(style.animSpeed.rawValue)")
                        .font(.system(size: 9)).foregroundStyle(style.accentColor)
                }
                .frame(width: 105, alignment: .leading)

                ForEach(phases, id: \.0) { col in
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
                            )
                        BuddyPetView(
                            kind: .orb,
                            accessory: .none,
                            color: style.primaryColor,
                            mood: col.1,
                            customStyle: style,
                            size: 56,
                            interactive: false,
                            fixedTime: col.2
                        )
                    }
                    .frame(width: 90, height: 84)
                }
            }
        }
    }
    .padding(18)
    .background(Color.black)
    .preferredColorScheme(.dark)

    renderView(customSheet, size: NSSize(width: 645, height: 340), to: "custom_buddys.png")
    exit(0)
}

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
// NotchBuddy --test-agent <endpoint> <model> "<prompt>" [assistant|coder|concise]
if let idx = CommandLine.arguments.firstIndex(of: "--test-agent"),
   idx + 3 < CommandLine.arguments.count {
    let endpoint = CommandLine.arguments[idx + 1]
    let model = CommandLine.arguments[idx + 2]
    let prompt = CommandLine.arguments[idx + 3]
    let modeArg = (idx + 4 < CommandLine.arguments.count) ? CommandLine.arguments[idx + 4].lowercased() : "assistant"
    let persona: AgentPersona = (modeArg == "coder") ? .coder : (modeArg == "concise" ? .concise : .assistant)

    let tier = ModelSizeTier.classify(modelName: model, provider: .lapis)
    setbuf(stdout, nil)
    print("Model: \(model) | Mode: \(persona.rawValue) | Tier: \(tier.badgeLabel)")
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
                persona: persona,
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
