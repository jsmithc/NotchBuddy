import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 0. Home Tab (Left: 4 Customizable Quick Action Tiles · Right: Live Dynamic Wing Widget)
struct HomeTabView: View {
    let state: BuddyState
    @State private var screenshotSplitOpen = false
    private var accent: Color { state.prefs.accent.color }

    private var leftWidth: CGFloat {
        switch state.prefs.widthPreset {
        case .compact: return 200
        case .standard: return 236
        case .wide: return 268
        }
    }

    private var dateSubtitle: String {
        let df = DateFormatter()
        df.dateFormat = "EEEE, MMM d"
        return df.string(from: Date())
    }

    var body: some View {
        let actions = state.prefs.homeActions.count == 4 ? state.prefs.homeActions : HomeActionKind.defaultFour
        HStack(alignment: .center, spacing: 8) {
            // LEFT SIDE: 4 Customizable Quick Action Tiles (exact 2x2 flush with right widget)
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    homeTile(for: actions[0])
                    homeTile(for: actions[1])
                }
                .frame(maxHeight: .infinity)

                HStack(spacing: 8) {
                    homeTile(for: actions[2])
                    homeTile(for: actions[3])
                }
                .frame(maxHeight: .infinity)
            }
            .frame(width: leftWidth)
            .frame(maxHeight: .infinity)

            // RIGHT SIDE: Live Wing Widget
            liveWingWidget
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: state.isExpanded) { _, expanded in
            if !expanded {
                screenshotSplitOpen = false
            }
        }
    }

    @ViewBuilder
    private func homeTile(for kind: HomeActionKind) -> some View {
        if kind == .screenshot {
            ScreenshotSplitTile(
                isSplit: $screenshotSplitOpen,
                onFullScreen: { triggerFullScreenScreenshot() },
                onSelectArea: { triggerRegionScreenshot() }
            )
        } else {
            let (title, icon, tint, active) = tilePresentation(for: kind)
            QuickActionTile(title: title, icon: icon, tint: tint, isActive: active) {
                performHomeAction(kind)
            }
        }
    }

    private func tilePresentation(for kind: HomeActionKind) -> (String, String, Color, Bool) {
        switch kind {
        case .mute:
            return (
                state.audio.isMuted ? "Unmute" : "Mute",
                state.audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                state.audio.isMuted ? .red : accent,
                state.audio.isMuted
            )
        case .screenshot:
            return ("Screenshot", "viewfinder", .cyan, false)
        case .mirror:
            return (
                state.showMirror ? "Mirror On" : "Mirror",
                state.showMirror ? "video.fill" : "camera.viewfinder",
                .green,
                state.showMirror
            )
        case .sleep:
            return ("Sleep", "moon.fill", .indigo, false)
        case .caffeine:
            return (
                state.isCaffeineActive ? "Awake On" : "Keep Awake",
                "cup.and.saucer.fill",
                .orange,
                state.isCaffeineActive
            )
        case .darkMode:
            return ("Dark Mode", "circle.lefthalf.filled", .purple, false)
        case .hideDesktop:
            return (
                state.isDesktopHidden ? "Show Desk" : "Hide Desk",
                state.isDesktopHidden ? "eye.slash.fill" : "macwindow",
                .teal,
                state.isDesktopHidden
            )
        case .muteMic:
            return (
                state.audio.isMicMuted ? "Mic Muted" : "Mute Mic",
                state.audio.isMicMuted ? "mic.slash.fill" : "mic.fill",
                state.audio.isMicMuted ? .red : .pink,
                state.audio.isMicMuted
            )
        }
    }

    private func performHomeAction(_ kind: HomeActionKind) {
        switch kind {
        case .mute:
            state.audio.toggleMute()
        case .screenshot:
            triggerRegionScreenshot()
        case .mirror:
            withAnimation(.easeInOut(duration: 0.2)) { state.showMirror.toggle() }
        case .sleep:
            sleepDisplay()
        case .caffeine:
            state.toggleCaffeine()
        case .darkMode:
            state.toggleDarkMode()
        case .hideDesktop:
            state.toggleHideDesktop()
        case .muteMic:
            state.audio.toggleMicMute()
        }
    }

    @ViewBuilder
    private var liveWingWidget: some View {
        if state.showMirror {
            ZStack(alignment: .topTrailing) {
                CameraMirrorView()
                Button {
                    withAnimation { state.showMirror = false }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(8)
                }
                .buttonStyle(.plain)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14))
        } else if state.audio.track.isPlaying {
            // Expanded Live Audio Wing
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    artworkBadge(size: 42)

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 5) {
                            Text("LIVE NOW")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(accent)
                            if state.audio.track.app != .none {
                                Text("· \(state.audio.track.app.rawValue)")
                                    .font(.system(size: 8.5))
                                    .foregroundStyle(.white.opacity(0.45))
                            }
                        }
                        Text(state.audio.track.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(state.audio.track.artist)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }

                Spacer(minLength: 0)

                HStack(spacing: 18) {
                    if state.audio.track.app != .browser {
                        Button { state.audio.previousTrack() } label: {
                            Image(systemName: "backward.fill").font(.system(size: 13))
                        }
                        .buttonStyle(.plain)

                        Button { state.audio.togglePlayPause() } label: {
                            Image(systemName: "pause.circle.fill")
                                .font(.system(size: 25))
                                .foregroundStyle(accent)
                        }
                        .buttonStyle(.plain)

                        Button { state.audio.nextTrack() } label: {
                            Image(systemName: "forward.fill").font(.system(size: 13))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            state.selectedTab = .audio
                        } label: {
                            Label("Audio Controls", systemImage: "waveform")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(accent.opacity(0.24), in: Capsule())
                                .foregroundStyle(accent)
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    if state.timer.isRunning {
                        Text(state.timer.formattedRemaining)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Color.orange.opacity(0.22), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                .foregroundStyle(.white)
            }
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        } else if state.timer.isRunning {
            // Expanded Live Timer Wing
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("LIVE TIMER", systemImage: "timer")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.orange)
                    Spacer()
                    Text("\(Int(state.timer.totalSeconds / 60))m")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                }

                Text(state.timer.formattedRemaining)
                    .font(.system(size: 28, weight: .bold, design: .monospaced))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .center)

                GeometryReader { geo in
                    let pct = state.timer.totalSeconds > 0
                        ? Double(state.timer.totalSeconds - state.timer.remainingSeconds) / Double(state.timer.totalSeconds)
                        : 0
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.10))
                        Capsule().fill(Color.orange)
                            .frame(width: max(0, geo.size.width * min(max(pct, 0), 1)))
                    }
                }
                .frame(height: 4)

                HStack(spacing: 8) {
                    Button { state.timer.toggle() } label: {
                        Label("Pause", systemImage: "pause.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.25), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)

                    Button { state.timer.reset() } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                            .frame(width: 24, height: 22)
                            .background(Color.white.opacity(0.10), in: Circle())
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        } else if !state.fileCache.items.isEmpty {
            // Expanded Live File Cache Wing
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("LIVE CACHE", systemImage: "tray.full.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(accent)
                    Spacer()
                    Text("\(state.fileCache.items.count) files · \(state.fileCache.formattedTotalCache)")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }

                HStack(spacing: 6) {
                    ForEach(state.fileCache.items.prefix(4)) { item in
                        VStack(spacing: 2) {
                            Image(nsImage: item.icon)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 26, height: 26)
                            Text(item.name)
                                .font(.system(size: 9))
                                .foregroundStyle(.white.opacity(0.85))
                                .lineLimit(1)
                                .frame(width: 54)
                        }
                        .padding(5)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
                        .onDrag { state.fileCache.itemProvider(for: item) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    Button { state.selectedTab = .files } label: {
                        Text("Open Files")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(accent.opacity(0.24), in: Capsule())
                            .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)

                    Button { state.fileCache.shareViaAirDrop(state.fileCache.items) } label: {
                        Label("AirDrop", systemImage: "airplayaudio")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(Color.white.opacity(0.10), in: Capsule())
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        } else {
            // Idle Live Overview Card (with optional live telemetry mini-bars)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(state.clockText)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(dateSubtitle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                    if state.prefs.showTelemetry {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(String(format: "RAM %.0f%% · CPU %.0f%%", state.telemetry.stats.ramFraction * 100, state.telemetry.stats.cpuFraction * 100))
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.75))
                            Text(String(format: "%.1f W · %d%%", state.telemetry.stats.watts, state.batteryPercent))
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(accent)
                        }
                    } else {
                        HStack(spacing: 4) {
                            Image(systemName: state.isPluggedIn ? "bolt.fill" : "battery.75percent")
                                .font(.system(size: 10))
                                .foregroundStyle(state.isPluggedIn ? .green : accent)
                            Text("\(state.batteryPercent)%")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Color.white.opacity(0.08), in: Capsule())
                    }
                }

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    Button {
                        state.timer.setPreset(minutes: 15)
                        state.timer.start()
                    } label: {
                        Label("15m Timer", systemImage: "timer")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.20), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)

                    Button {
                        state.selectedTab = .buddy
                        state.onRequestKeyFocus?()
                    } label: {
                        Label("Ask \(state.prefs.buddyName.isEmpty ? "Buddy" : state.prefs.buddyName)", systemImage: "pawprint.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(accent.opacity(0.22), in: Capsule())
                            .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)

                    Button {
                        state.selectedTab = .clipboard
                    } label: {
                        Label("Clips", systemImage: "doc.on.clipboard")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.10), in: Capsule())
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    @ViewBuilder
    private func artworkBadge(size: CGFloat) -> some View {
        if let art = state.audio.artworkImage {
            Image(nsImage: art)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(
                        LinearGradient(
                            colors: [accent.opacity(0.85), accent.opacity(0.35)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)
                BuddyEqualizer(isPlaying: true, color: .white)
            }
        }
    }

    private func triggerFullScreenScreenshot() {
        screenshotSplitOpen = false
        state.toggleExpanded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            proc.arguments = ["-c"]
            try? proc.run()
        }
    }

    private func triggerRegionScreenshot() {
        screenshotSplitOpen = false
        state.toggleExpanded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            proc.arguments = ["-ic"]
            try? proc.run()
        }
    }

    private func sleepDisplay() {
        state.toggleExpanded()
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        proc.arguments = ["displaysleepnow"]
        try? proc.run()
    }
}

private struct ScreenshotSplitTile: View {
    @Binding var isSplit: Bool
    let onFullScreen: () -> Void
    let onSelectArea: () -> Void

    @State private var hoveredMain = false
    @State private var hoveredFull = false
    @State private var hoveredSelect = false

    var body: some View {
        ZStack {
            if isSplit {
                HStack(spacing: 5) {
                    // Left vertical tile: Whole Screen
                    Button(action: onFullScreen) {
                        VStack(spacing: 3) {
                            Image(systemName: "macwindow")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.cyan)
                            Text("Full")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.cyan.opacity(hoveredFull ? 0.28 : 0.14))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.cyan.opacity(hoveredFull ? 0.85 : 0.38), lineWidth: 0.9)
                        )
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(RoundedRectangle(cornerRadius: 12))
                    .onHover { hoveredFull = $0 }
                    .help("Capture whole screen to clipboard")

                    // Right vertical tile: Select Region
                    Button(action: onSelectArea) {
                        VStack(spacing: 3) {
                            Image(systemName: "viewfinder")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.mint)
                            Text("Select")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.mint.opacity(hoveredSelect ? 0.28 : 0.14))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.mint.opacity(hoveredSelect ? 0.85 : 0.38), lineWidth: 0.9)
                        )
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(RoundedRectangle(cornerRadius: 12))
                    .onHover { hoveredSelect = $0 }
                    .help("Select region to capture to clipboard")
                }
                .transition(.scale(scale: 0.90).combined(with: .opacity))
            } else {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                        isSplit = true
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "viewfinder")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.cyan)
                        Text("Screenshot")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Color.white.opacity(hoveredMain ? 0.13 : 0.07))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color.white.opacity(0.07), lineWidth: 0.6)
                    )
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(RoundedRectangle(cornerRadius: 14))
                .onHover { hoveredMain = $0 }
                .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: isSplit)
    }
}

private struct QuickActionTile: View {
    let title: String
    let icon: String
    let tint: Color
    let isActive: Bool
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isActive ? .white : tint)
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(
                        isActive
                            ? tint.opacity(0.32)
                            : Color.white.opacity(hovered ? 0.13 : 0.07)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(
                        isActive ? tint.opacity(0.7) : Color.white.opacity(0.07),
                        lineWidth: isActive ? 1.2 : 0.6
                    )
            )
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .animation(.easeOut(duration: 0.12), value: hovered)
        .onHover { hovered = $0 }
    }
}

// MARK: - 1. Audio Tab (Artwork + Scrub Bar + Output Device Switcher)
struct AudioTabView: View {
    let state: BuddyState
    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        HStack(spacing: 12) {
            // Left: Now Playing Card
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    if let art = state.audio.artworkImage {
                        Image(nsImage: art)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 50, height: 50)
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 11)
                                .fill(
                                    LinearGradient(
                                        colors: [accent.opacity(0.85), accent.opacity(0.35)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 50, height: 50)
                            if state.audio.track.isPlaying {
                                BuddyEqualizer(isPlaying: true, color: .white)
                            } else {
                                Image(systemName: "music.note")
                                    .font(.system(size: 19, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(state.audio.track.title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(state.audio.track.artist)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.62))
                            .lineLimit(1)
                        if state.audio.track.app != .none {
                            Text(state.audio.track.app.rawValue)
                                .font(.system(size: 9, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(accent.opacity(0.22), in: Capsule())
                                .foregroundStyle(accent)
                        }
                    }
                    Spacer(minLength: 0)
                }

                // Scrubbable Timeline (Spotify & Music)
                if state.audio.track.duration > 1 {
                    VStack(spacing: 2) {
                        Slider(
                            value: Binding(
                                get: { state.audio.track.position },
                                set: { state.audio.seek(to: $0) }
                            ),
                            in: 0...max(state.audio.track.duration, 1)
                        )
                        .controlSize(.mini)
                        .tint(accent)

                        HStack {
                            Text(formatSec(state.audio.track.position))
                            Spacer()
                            Text(formatSec(state.audio.track.duration))
                        }
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                    }
                } else {
                    Spacer(minLength: 0)
                }

                HStack(spacing: 22) {
                    Spacer()
                    Button { state.audio.previousTrack() } label: {
                        Image(systemName: "backward.fill").font(.system(size: 15))
                    }
                    .buttonStyle(.plain)

                    Button { state.audio.togglePlayPause() } label: {
                        Image(systemName: state.audio.track.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)

                    Button { state.audio.nextTrack() } label: {
                        Image(systemName: "forward.fill").font(.system(size: 15))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .foregroundStyle(.white)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))

            // Right: Output Switcher + Volume + Mute/Mic
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Output", systemImage: state.audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                    Spacer()
                    Text(state.audio.isMuted ? "Muted" : "\(Int(state.audio.systemVolume))%")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(state.audio.isMuted ? .red : accent)
                }

                // Output Device Switcher
                let activeDeviceName = state.audio.outputDevices.first(where: \.isDefault)?.name ?? "Default Output"
                Menu {
                    ForEach(state.audio.outputDevices) { dev in
                        Button {
                            state.audio.selectOutputDevice(dev)
                        } label: {
                            Label(dev.name, systemImage: audioDeviceIcon(for: dev.name))
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: audioDeviceIcon(for: activeDeviceName))
                            .font(.system(size: 10))
                            .foregroundStyle(accent)
                        Text(activeDeviceName)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
                }
                .menuStyle(.borderlessButton)

                Slider(
                    value: Binding(
                        get: { state.audio.systemVolume },
                        set: { state.audio.setVolume($0) }
                    ),
                    in: 0...100
                )
                .tint(accent)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    Button { state.audio.toggleMute() } label: {
                        Label(state.audio.isMuted ? "Unmute" : "Mute", systemImage: state.audio.isMuted ? "speaker.wave.1.fill" : "speaker.slash.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5.5)
                            .background(state.audio.isMuted ? Color.red.opacity(0.24) : Color.white.opacity(0.10), in: Capsule())
                            .foregroundStyle(state.audio.isMuted ? .red : .white)
                    }
                    .buttonStyle(.plain)

                    Button { state.audio.toggleMicMute() } label: {
                        Image(systemName: state.audio.isMicMuted ? "mic.slash.fill" : "mic.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 30, height: 24)
                            .background(state.audio.isMicMuted ? Color.red.opacity(0.24) : Color.white.opacity(0.10), in: Capsule())
                            .foregroundStyle(state.audio.isMicMuted ? .red : .white.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                    .help(state.audio.isMicMuted ? "Unmute Microphone" : "Mute Microphone")
                }
            }
            .padding(12)
            .frame(width: 200)
            .frame(maxHeight: .infinity)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private func formatSec(_ sec: Double) -> String {
        let total = max(0, Int(sec))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func audioDeviceIcon(for name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("airpods max") { return "airpodsmax" }
        if lower.contains("airpods pro") { return "airpodspro" }
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("headphone") || lower.contains("beats") || lower.contains("bose") || lower.contains("sony") || lower.contains("earbud") || lower.contains("buds") {
            return "headphones"
        }
        if lower.contains("homepod") { return "homepod.fill" }
        if lower.contains("macbook") || lower.contains("built-in") || lower.contains("internal") {
            return "laptopcomputer"
        }
        if lower.contains("display") || lower.contains("hdmi") || lower.contains("monitor") || lower.contains("tv") {
            return "display"
        }
        if lower.contains("speaker") { return "hifispeaker.fill" }
        return "speaker.wave.2.fill"
    }
}

// MARK: - 2. Rich Clipboard Tiled History (Quick Copy + Drag Out + Images)
struct ClipboardTabView: View {
    let state: BuddyState
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var accent: Color { state.prefs.accent.color }
    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.45))
                    TextField("Search text, links, or images...", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5))
                        .focused($searchFocused)
                        .onChange(of: searchFocused) { _, focused in
                            state.isTypingFieldActive = focused
                        }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.08), in: Capsule())

                Text("\(state.clipboard.entries.count) items")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))

                Button("Clear") { state.clipboard.clearUnpinned() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            }

            let items = state.clipboard.filtered(by: query)
            if items.isEmpty {
                VStack(spacing: 5) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 20))
                        .foregroundStyle(.white.opacity(0.4))
                    Text(query.isEmpty ? "Copy text or take a screenshot to see tiles here" : "No matching clipboard tiles")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(items) { entry in
                            ClipboardTileCard(
                                entry: entry,
                                isJustCopied: state.clipboard.lastCopiedID == entry.id,
                                accent: accent,
                                provider: { state.clipboard.itemProvider(for: entry) },
                                onCopy: { state.clipboard.copy(entry) },
                                onPin: { state.clipboard.togglePin(entry) },
                                onDelete: { state.clipboard.remove(entry) }
                            )
                        }
                    }
                    .padding(.vertical, 1)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ClipboardTileCard: View {
    let entry: ClipboardEntry
    let isJustCopied: Bool
    let accent: Color
    let provider: () -> NSItemProvider
    let onCopy: () -> Void
    let onPin: () -> Void
    let onDelete: () -> Void

    @State private var hovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // Top bar: type badge + quick actions
            HStack(spacing: 5) {
                HStack(spacing: 3) {
                    Image(systemName: iconName)
                        .font(.system(size: 9))
                    Text(entry.badgeTitle)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                }
                .padding(.horizontal, 5.5)
                .padding(.vertical, 2)
                .background((entry.isPinned ? Color.orange : accent).opacity(0.22), in: Capsule())
                .foregroundStyle(entry.isPinned ? .orange : accent)

                Spacer()

                if hovered {
                    Button(action: onPin) {
                        Image(systemName: entry.isPinned ? "pin.slash.fill" : "pin")
                            .font(.system(size: 9.5))
                            .foregroundStyle(entry.isPinned ? .orange : .white.opacity(0.65))
                    }
                    .buttonStyle(.plain)

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                }

                Button(action: onCopy) {
                    HStack(spacing: 3) {
                        Image(systemName: isJustCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9, weight: .semibold))
                        Text(isJustCopied ? "Copied" : "Copy")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2.5)
                    .background(
                        isJustCopied ? Color.green.opacity(0.30) : Color.white.opacity(0.12),
                        in: Capsule()
                    )
                    .foregroundStyle(isJustCopied ? .green : .white)
                }
                .buttonStyle(.plain)
            }

            // Content preview (Image thumbnail or multi-line text)
            switch entry.payload {
            case .image(let pngData, _, _):
                if let img = NSImage(data: pngData) {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            case .text:
                Text(entry.preview)
                    .font(.system(size: 11, design: entry.isCodeLike ? .monospaced : .default))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .padding(9)
        .frame(height: 92)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isJustCopied ? Color.green.opacity(0.14) : Color.white.opacity(hovered ? 0.11 : 0.065))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(
                    isJustCopied ? Color.green.opacity(0.55) : Color.white.opacity(hovered ? 0.16 : 0.06),
                    lineWidth: 0.75
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onHover { hovered = $0 }
        .onTapGesture { onCopy() }
        .onDrag { provider() }
    }

    private var iconName: String {
        switch entry.payload {
        case .image: return "photo.fill"
        case .text:
            if entry.isURL { return "link" }
            if entry.isCodeLike { return "chevron.left.forwardslash.chevron.right" }
            return "text.alignleft"
        }
    }
}

// MARK: - 3. Files Tab (Left: Drop Folders + Vision Smart Actions · Right: Quick File Cache)
struct FilesTabView: View {
    let state: BuddyState
    @State private var cacheTargeted = false
    @State private var showSmartActions = false
    @State private var actionFeedback: String?

    private var accent: Color { state.prefs.accent.color }
    private var leftColumnWidth: CGFloat {
        state.prefs.widthPreset == .compact ? 202 : 238
    }

    private let folderColumns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        HStack(spacing: 10) {
            // LEFT SIDE: Toggleable Drop Folders & Smart Vision Actions
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Button("Folders") { showSmartActions = false }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(!showSmartActions ? accent.opacity(0.28) : Color.white.opacity(0.06), in: Capsule())
                        .foregroundStyle(!showSmartActions ? .white : .white.opacity(0.6))

                    Button("Actions") { showSmartActions = true }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(showSmartActions ? accent.opacity(0.28) : Color.white.opacity(0.06), in: Capsule())
                        .foregroundStyle(showSmartActions ? .white : .white.opacity(0.6))

                    Spacer()

                    if !showSmartActions {
                        Button { state.dropFolders.addCustomFolder() } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                                .frame(width: 20, height: 18)
                                .background(Color.white.opacity(0.10), in: Capsule())
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                        .help("Add custom folder")

                        Button { state.dropFolders.resetDefaults() } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 9.5, weight: .semibold))
                                .frame(width: 20, height: 18)
                                .background(Color.white.opacity(0.08), in: Capsule())
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        .buttonStyle(.plain)
                        .help("Reset default folders")
                    }
                }

                if showSmartActions {
                    VStack(spacing: 6) {
                        ForEach(SmartFileActionKind.allCases) { action in
                            SmartActionDropRow(action: action, accent: accent) { urls in
                                SmartFileProcessor.run(
                                    action,
                                    on: urls,
                                    cache: state.fileCache,
                                    clipboard: state.clipboard
                                ) { msg in
                                    actionFeedback = msg
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                                        if actionFeedback == msg { actionFeedback = nil }
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVGrid(columns: folderColumns, spacing: 6) {
                            ForEach(state.dropFolders.folders) { folder in
                                FolderDropSpot(
                                    folder: folder,
                                    accent: accent,
                                    onOpen: { state.dropFolders.open(folder) },
                                    onRemove: { state.dropFolders.remove(folder) },
                                    onDropURLs: { urls in
                                        state.dropFolders.handleDrop(urls: urls, into: folder, cache: state.fileCache)
                                    }
                                )
                            }
                        }
                    }
                }

                if let msg = actionFeedback ?? state.dropFolders.lastActionMessage {
                    Text(msg)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.green)
                        .lineLimit(1)
                }
            }
            .padding(10)
            .frame(width: leftColumnWidth)
            .frame(maxHeight: .infinity)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))

            // RIGHT SIDE: In-Memory File Cache
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Label("Cache", systemImage: "tray.full.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))

                    if !state.fileCache.items.isEmpty {
                        Text(state.fileCache.formattedTotalCache)
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(accent)
                    }

                    Spacer()

                    if !state.fileCache.items.isEmpty {
                        Button { state.fileCache.shareViaAirDrop(state.fileCache.items) } label: {
                            Image(systemName: "airplayaudio")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 22, height: 18)
                                .background(accent.opacity(0.24), in: Capsule())
                                .foregroundStyle(accent)
                        }
                        .buttonStyle(.plain)
                        .help("AirDrop all cached files")

                        Button("Clear") { state.fileCache.clear() }
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }

                if state.fileCache.items.isEmpty {
                    VStack(spacing: 5) {
                        Image(systemName: "tray.and.arrow.down")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(cacheTargeted ? accent : .white.opacity(0.5))
                        Text("Drop files to cache")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                        Text("Drag out anywhere, into Folders, or onto Vision Actions")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.45))
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 11)
                            .strokeBorder(style: StrokeStyle(lineWidth: 1.1, dash: [4, 4]))
                            .foregroundStyle(cacheTargeted ? accent : Color.white.opacity(0.16))
                    )
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(state.fileCache.items) { item in
                                CacheFileCard(
                                    item: item,
                                    accent: accent,
                                    provider: { state.fileCache.itemProvider(for: item) },
                                    onOpen: { state.fileCache.open(item) },
                                    onCopy: { state.fileCache.copyToClipboard(item) },
                                    onAirDrop: { state.fileCache.shareViaAirDrop([item]) },
                                    onRemove: { state.fileCache.remove(item) }
                                )
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                if let msg = state.fileCache.statusMessage {
                    Text(msg)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(cacheTargeted ? accent : Color.clear, lineWidth: 1.4)
            )
            .onDrop(of: [.fileURL], isTargeted: $cacheTargeted) { providers in
                extractFileURLs(from: providers) { urls in
                    state.fileCache.ingestFiles(urls)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct SmartActionDropRow: View {
    let action: SmartFileActionKind
    let accent: Color
    let onDropURLs: @MainActor ([URL]) -> Void

    @State private var isTargeted = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: action.icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isTargeted ? .white : accent)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(action.rawValue)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                Text(subtitle)
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isTargeted ? accent.opacity(0.32) : Color.white.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isTargeted ? accent : Color.white.opacity(0.08), lineWidth: isTargeted ? 1.5 : 0.6)
        )
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            extractFileURLs(from: providers, onReady: onDropURLs)
        }
    }

    private var subtitle: String {
        switch action {
        case .ocr: return "Drop image → copy text"
        case .removeBG: return "Drop image → transparent PNG"
        case .toPNG: return "Drop image → PNG in Cache"
        }
    }
}

private struct FolderDropSpot: View {
    let folder: DropFolder
    let accent: Color
    let onOpen: () -> Void
    let onRemove: () -> Void
    let onDropURLs: @MainActor ([URL]) -> Void

    @State private var isTargeted = false
    @State private var isHovered = false

    private var tint: Color { folder.isTrash ? Color.red : accent }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 4) {
                Image(systemName: folder.icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isTargeted ? .white : tint)
                Text(folder.name)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isTargeted ? tint.opacity(0.35) : Color.white.opacity(isHovered ? 0.12 : 0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isTargeted ? tint : Color.white.opacity(0.08), lineWidth: isTargeted ? 1.5 : 0.6)
            )

            if isHovered {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(4)
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.easeOut(duration: 0.14), value: isTargeted)
        .onHover { isHovered = $0 }
        .onTapGesture { onOpen() }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            extractFileURLs(from: providers, onReady: onDropURLs)
        }
        .contextMenu {
            Button("Open in Finder", action: onOpen)
            Divider()
            Button("Remove Spot", role: .destructive, action: onRemove)
        }
    }
}

private struct CacheFileCard: View {
    let item: CacheFileItem
    let accent: Color
    let provider: () -> NSItemProvider
    let onOpen: () -> Void
    let onCopy: () -> Void
    let onAirDrop: () -> Void
    let onRemove: () -> Void

    @State private var hovered = false

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                Image(nsImage: item.icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 34, height: 34)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)

                if hovered {
                    Button(action: onRemove) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.9))
                            .background(Color.black.opacity(0.6), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(item.name)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 76)

            Text(item.formattedSize)
                .font(.system(size: 8.5, design: .monospaced))
                .foregroundStyle(accent.opacity(0.9))
        }
        .padding(6)
        .frame(width: 88, height: 100)
        .background(Color.white.opacity(hovered ? 0.14 : 0.08), in: RoundedRectangle(cornerRadius: 11))
        .onHover { hovered = $0 }
        .onTapGesture(count: 2) { onOpen() }
        .onDrag { provider() }
        .contextMenu {
            Button("Open", action: onOpen)
            Button("Copy to Clipboard", action: onCopy)
            Button("Share via AirDrop", action: onAirDrop)
            Divider()
            Button("Remove from Cache", role: .destructive, action: onRemove)
        }
    }
}

@MainActor
private func extractFileURLs(from providers: [NSItemProvider], onReady: @escaping @MainActor ([URL]) -> Void) -> Bool {
    let matching = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
    guard !matching.isEmpty else { return false }

    for provider in matching {
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            var resolved: URL?
            if let data = item as? Data {
                resolved = URL(dataRepresentation: data, relativeTo: nil)
            } else if let url = item as? URL {
                resolved = url
            } else if let str = item as? String {
                resolved = URL(string: str)
            }
            if let url = resolved {
                Task { @MainActor in onReady([url]) }
            }
        }
    }
    return true
}

// MARK: - 4. Buddy Tab (Animated Pet Companion + Streaming + Tools + Web Search)
struct BuddyChatTabView: View {
    let state: BuddyState
    @FocusState private var inputFocused: Bool
    @State private var showPetStudio = false
    @State private var onboardingName = ""

    private var accent: Color { state.prefs.accent.color }
    private var petColor: Color {
        state.prefs.activeCustomStyle?.primaryColor ?? state.prefs.buddyPetColor.resolvedColor(accent: accent)
    }
    private var displayName: String {
        let trimmed = state.prefs.buddyName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Buddy" : trimmed
    }

    var body: some View {
        HStack(spacing: 10) {
            // LEFT COLUMN: Live Animated Buddy Pet Stage
            VStack(spacing: 6) {
                BuddyPetView(
                    kind: state.prefs.buddyPetKind,
                    accessory: state.prefs.buddyAccessory,
                    color: petColor,
                    mood: state.aiChat.currentMood,
                    customStyle: state.prefs.activeCustomStyle,
                    size: state.prefs.widthPreset == .compact ? 54 : 64,
                    interactive: true
                )

                Text(displayName)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(state.prefs.activeCustomStyle?.name ?? state.aiChat.currentMood.label)
                    .font(.system(size: 9, weight: .semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(petColor.opacity(0.22), in: Capsule())
                    .foregroundStyle(petColor)
                    .lineLimit(1)

                Spacer(minLength: 0)

                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                        showPetStudio.toggle()
                    }
                } label: {
                    Label(showPetStudio ? "Chat" : "Style", systemImage: showPetStudio ? "bubble.left.fill" : "paintpalette.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4.5)
                        .background(showPetStudio ? petColor.opacity(0.30) : Color.white.opacity(0.10), in: Capsule())
                        .foregroundStyle(showPetStudio ? .white : .white.opacity(0.85))
                }
                .buttonStyle(.plain)
            }
            .padding(10)
            .frame(width: state.prefs.widthPreset == .compact ? 112 : 128)
            .frame(maxHeight: .infinity)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))

            // RIGHT COLUMN: First-Time Naming Onboarding, Pet Studio, OR Live Buddy Chat
            if !state.prefs.hasNamedBuddy {
                firstTimeNamingPanel
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
            } else if showPetStudio {
                petStudioPanel
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
            } else {
                chatPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var firstTimeNamingPanel: some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Meet your new Buddy!")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(.white)
                Text("Pick a companion and give them a name to get started.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.58))
            }

            // Quick 5-pet picker
            HStack(spacing: 6) {
                ForEach(BuddyPetKind.allCases) { kind in
                    let selected = (state.prefs.buddyPetKind == kind)
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                            state.prefs.buddyPetKind = kind
                            if onboardingName.trimmingCharacters(in: .whitespaces).isEmpty
                                || BuddyPetKind.allCases.map(\.rawValue).contains(onboardingName) {
                                onboardingName = kind.rawValue
                            }
                        }
                    } label: {
                        VStack(spacing: 2) {
                            BuddyPetView(
                                kind: kind,
                                accessory: state.prefs.buddyAccessory,
                                color: petColor,
                                mood: .idle,
                                size: 24,
                                interactive: false
                            )
                            Text(kind.rawValue)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(selected ? .white : .white.opacity(0.7))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(selected ? petColor.opacity(0.28) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(selected ? petColor : Color.clear, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                TextField("Name your Buddy (e.g. \(state.prefs.buddyPetKind.rawValue))", text: $onboardingName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6.5)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .focused($inputFocused)
                    .onChange(of: inputFocused) { _, focused in state.isTypingFieldActive = focused }
                    .onSubmit { completeBuddyOnboarding() }

                Button {
                    completeBuddyOnboarding()
                } label: {
                    Label("Meet!", systemImage: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6.5)
                        .background(petColor, in: Capsule())
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
            }
        }
        .onAppear {
            if onboardingName.isEmpty {
                onboardingName = state.prefs.buddyPetKind.rawValue
            }
            state.onRequestKeyFocus?()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                inputFocused = true
            }
        }
    }

    private func completeBuddyOnboarding() {
        let chosen = onboardingName.trimmingCharacters(in: .whitespacesAndNewlines)
        state.prefs.buddyName = chosen.isEmpty ? state.prefs.buddyPetKind.rawValue : chosen
        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
            state.prefs.hasNamedBuddy = true
        }
        state.aiChat.recentHappyBurst = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            state.aiChat.recentHappyBurst = false
        }
    }

    private var petStudioPanel: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Customize Your Buddy")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    TextField("Name", text: Binding(
                        get: { state.prefs.buddyName },
                        set: { state.prefs.buddyName = $0 }
                    ))
                    .textFieldStyle(.plain)
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .frame(width: 104)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .focused($inputFocused)
                    .onChange(of: inputFocused) { _, focused in state.isTypingFieldActive = focused }
                }

                // 5 Built-In Animated Pet Choices
                HStack(spacing: 6) {
                    ForEach(BuddyPetKind.allCases) { kind in
                        let selected = (state.prefs.activeCustomStyleID == nil && state.prefs.buddyPetKind == kind)
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                state.prefs.activeCustomStyleID = nil
                                state.prefs.buddyPetKind = kind
                            }
                        } label: {
                            VStack(spacing: 2) {
                                BuddyPetView(
                                    kind: kind,
                                    accessory: state.prefs.buddyAccessory,
                                    color: state.prefs.buddyPetColor.resolvedColor(accent: accent),
                                    mood: .idle,
                                    size: 26,
                                    interactive: false
                                )
                                Text(kind.rawValue)
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(selected ? .white : .white.opacity(0.7))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(selected ? petColor.opacity(0.28) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(selected ? petColor : Color.clear, lineWidth: 1.1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                // AI-Designed Custom Styles Gallery
                if !state.prefs.customBuddyStyles.isEmpty {
                    HStack {
                        Text("Custom Designed Styles")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.65))
                        Spacer()
                        Text("Right-click to delete")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.white.opacity(0.4))
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(state.prefs.customBuddyStyles) { custom in
                                let selected = (state.prefs.activeCustomStyleID == custom.id)
                                Button {
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                        state.prefs.activeCustomStyleID = custom.id
                                    }
                                } label: {
                                    VStack(spacing: 2) {
                                        BuddyPetView(
                                            kind: .orb,
                                            accessory: state.prefs.buddyAccessory,
                                            color: custom.primaryColor,
                                            mood: .idle,
                                            customStyle: custom,
                                            size: 26,
                                            interactive: false
                                        )
                                        Text(custom.name)
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundStyle(selected ? .white : .white.opacity(0.78))
                                            .lineLimit(1)
                                    }
                                    .frame(width: 68)
                                    .padding(.vertical, 5)
                                    .background(selected ? custom.primaryColor.opacity(0.28) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(selected ? custom.primaryColor : Color.clear, lineWidth: 1.1)
                                    )
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Equip", action: { state.prefs.activeCustomStyleID = custom.id })
                                    Button("Delete Style", role: .destructive, action: { state.prefs.deleteCustomStyle(custom.id) })
                                }
                            }
                        }
                    }
                } else {
                    Text("Tip: Tell \(displayName) in chat to design a custom look (e.g. \"Be a neon cyber fox!\")")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.5))
                }

                // Pet Color Swatches (for preset pets)
                HStack(spacing: 6) {
                    Text("Color")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    ForEach(BuddyPetColor.allCases) { c in
                        let swatch = c.resolvedColor(accent: accent)
                        let selected = (state.prefs.buddyPetColor == c)
                        Button {
                            state.prefs.buddyPetColor = c
                        } label: {
                            Circle()
                                .fill(swatch)
                                .frame(width: 15, height: 15)
                                .overlay(Circle().stroke(.white, lineWidth: selected ? 2 : 0))
                        }
                        .buttonStyle(.plain)
                        .help(c.rawValue)
                    }
                }

                // Accessories
                HStack(spacing: 5) {
                    Text("Gear")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    ForEach(BuddyAccessory.allCases) { acc in
                        let selected = (state.prefs.buddyAccessory == acc)
                        Button(acc.rawValue) {
                            state.prefs.buddyAccessory = acc
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(selected ? petColor.opacity(0.28) : Color.white.opacity(0.08), in: Capsule())
                        .foregroundStyle(selected ? .white : .white.opacity(0.7))
                    }
                }
            }
        }
    }

    private var chatPanel: some View {
        VStack(spacing: 7) {
            HStack(spacing: 5) {
                ForEach(AgentPersona.allCases) { persona in
                    Button(persona.rawValue) { state.aiChat.persona = persona }
                        .buttonStyle(.plain)
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 3)
                        .background(state.aiChat.persona == persona ? petColor.opacity(0.28) : Color.white.opacity(0.07), in: Capsule())
                        .foregroundStyle(state.aiChat.persona == persona ? .white : .white.opacity(0.6))
                }

                Spacer()

                // Live Model / Provider Quick Switcher Menu
                Menu {
                    if state.prefs.aiProvider == .webBrowser {
                        ForEach(WebAgentService.allCases) { svc in
                            Button {
                                state.prefs.webAgent = svc
                                state.prefs.aiModel = svc.rawValue
                            } label: {
                                HStack {
                                    Text(svc.rawValue)
                                    if state.prefs.webAgent == svc { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    } else if !state.modelScanner.discoveredModels.isEmpty {
                        ForEach(state.modelScanner.discoveredModels.prefix(20)) { m in
                            Button {
                                state.prefs.selectDiscoveredModel(m)
                            } label: {
                                HStack {
                                    Text("\(m.name) (\(m.source))")
                                    if state.prefs.aiModel == m.name { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    }
                    Divider()
                    Button("Scan Local & Lapis Models") {
                        state.modelScanner.scan(customEndpoint: state.prefs.aiEndpoint, provider: state.prefs.aiProvider)
                    }
                    Button("Buddy Setup...") {
                        state.selectedTab = .settings
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("\(state.prefs.aiProvider.rawValue) · \(state.prefs.aiModel)")
                            .font(.system(size: 9.5, design: .monospaced))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8))
                    }
                    .foregroundStyle(.white.opacity(0.65))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .onAppear {
                    if state.modelScanner.lastScanDate == nil {
                        state.modelScanner.scan(customEndpoint: state.prefs.aiEndpoint, provider: state.prefs.aiProvider)
                    }
                }

                if !state.aiChat.messages.isEmpty {
                    Button("Clear") { state.aiChat.clear() }
                        .buttonStyle(.plain)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }

            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    if state.aiChat.messages.isEmpty {
                        VStack(spacing: 4) {
                            Text("Hey! I'm \(displayName) — tap me to pet!")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.88))
                            Text("Web search, tools & Vision ready · click Style to change my look")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.48))
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            ForEach(state.aiChat.messages) { msg in
                                HStack(alignment: .top, spacing: 6) {
                                    if msg.role == .user { Spacer(minLength: 28) }

                                    VStack(alignment: .leading, spacing: 3) {
                                        if let attName = msg.attachmentName {
                                            Label(attName, systemImage: "paperclip")
                                                .font(.system(size: 9.5, weight: .medium))
                                                .foregroundStyle(.white.opacity(0.75))
                                        }
                                        if !msg.toolEvents.isEmpty {
                                            HStack(spacing: 4) {
                                                ForEach(msg.toolEvents) { ev in
                                                    Label(ev.summary, systemImage: ev.toolName == "web_search" ? "globe" : "wrench.and.screwdriver.fill")
                                                        .font(.system(size: 9, weight: .medium))
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(Color.white.opacity(0.10), in: Capsule())
                                                        .foregroundStyle(ev.succeeded ? petColor : .orange)
                                                        .lineLimit(1)
                                                }
                                            }
                                        }
                                        Text(msg.text.isEmpty ? (state.aiChat.activeToolStatus ?? "…") : msg.text)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(msg.role == .error ? .red : .white.opacity(0.92))
                                            .textSelection(.enabled)

                                        if msg.role == .assistant && !msg.text.isEmpty {
                                            Button { state.aiChat.copy(msg) } label: {
                                                Label("Copy", systemImage: "doc.on.doc")
                                                    .font(.system(size: 9.5))
                                                    .foregroundStyle(.white.opacity(0.45))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(
                                                msg.role == .user
                                                    ? petColor.opacity(0.28)
                                                    : (msg.role == .error ? Color.red.opacity(0.14) : Color.white.opacity(0.08))
                                            )
                                    )

                                    if msg.role != .user { Spacer(minLength: 20) }
                                }
                                .id(msg.id)
                            }
                        }
                    }
                }
                .onChange(of: state.aiChat.messages.last?.text) { _, _ in
                    if let last = state.aiChat.messages.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }

            if let att = state.aiChat.pendingAttachment {
                HStack(spacing: 6) {
                    Label(att.name, systemImage: att.imagePNG != nil ? "photo.fill" : "doc.text.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(petColor)
                    Button { state.aiChat.pendingAttachment = nil } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(petColor.opacity(0.14), in: Capsule())
            }

            HStack(spacing: 6) {
                Button {
                    state.aiChat.attachFromCacheOrClipboard(cache: state.fileCache, clipboard: state.clipboard)
                } label: {
                    Image(systemName: "paperclip")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(state.aiChat.pendingAttachment != nil ? petColor : .white.opacity(0.75))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Attach latest cached file or clipboard image/text")

                TextField("Ask \(displayName) anything...", text: Binding(
                    get: { state.aiChat.draft },
                    set: { state.aiChat.draft = $0 }
                ))
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.09), in: Capsule())
                .focused($inputFocused)
                .onChange(of: inputFocused) { _, focused in
                    state.isTypingFieldActive = focused
                }
                .onSubmit { state.aiChat.send(using: state.prefs) }

                Button { state.aiChat.send(using: state.prefs) } label: {
                    if state.aiChat.isSending {
                        ProgressView().controlSize(.small).frame(width: 28, height: 26)
                    } else {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(petColor)
                    }
                }
                .buttonStyle(.plain)
                .disabled(state.aiChat.isSending)
            }
        }
    }
}

// MARK: - 5. More / Tools Tab (Scratchpad + Timer + Mirror)
struct ToolsTabView: View {
    let state: BuddyState
    @FocusState private var padFocused: Bool

    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Scratchpad", systemImage: "note.text")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Button("Copy") {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.setString(state.prefs.scratchpadText, forType: .string)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(accent)

                    Button("Clear") { state.prefs.scratchpadText = "" }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.5))
                }

                TextEditor(text: Binding(
                    get: { state.prefs.scratchpadText },
                    set: { state.prefs.scratchpadText = $0 }
                ))
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .focused($padFocused)
                .onChange(of: padFocused) { _, focused in
                    state.isTypingFieldActive = focused
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))

            if state.showMirror {
                ZStack(alignment: .topTrailing) {
                    CameraMirrorView()
                    Button { withAnimation { state.showMirror = false } } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(6)
                    }
                    .buttonStyle(.plain)
                }
                .frame(width: 196)
                .frame(maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("Timer", systemImage: "timer")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                        Spacer()
                        Button { withAnimation { state.showMirror = true } } label: {
                            Label("Mirror", systemImage: "camera.viewfinder")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color.white.opacity(0.10), in: Capsule())
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                    }

                    Text(state.timer.formattedRemaining)
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .foregroundStyle(state.timer.isRunning ? .orange : .white)
                        .frame(maxWidth: .infinity, alignment: .center)

                    HStack(spacing: 4) {
                        ForEach([5, 15, 25], id: \.self) { m in
                            Button("\(m)m") { state.timer.setPreset(minutes: m) }
                                .buttonStyle(.plain)
                                .font(.system(size: 10, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 3)
                                .background(Color.white.opacity(0.08), in: Capsule())
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }

                    HStack(spacing: 6) {
                        Button { state.timer.toggle() } label: {
                            Label(
                                state.timer.isRunning ? "Pause" : "Start",
                                systemImage: state.timer.isRunning ? "pause.fill" : "play.fill"
                            )
                            .font(.system(size: 11, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(state.timer.isRunning ? Color.orange.opacity(0.28) : Color.orange, in: Capsule())
                            .foregroundStyle(state.timer.isRunning ? .orange : .black)
                        }
                        .buttonStyle(.plain)

                        Button { state.timer.reset() } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(width: 26, height: 24)
                                .background(Color.white.opacity(0.10), in: Circle())
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
                .frame(width: 196)
                .frame(maxHeight: .infinity)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }
}

// MARK: - 6. Customize Tab (Appearance, Home 4-Tile Editor, HUDs/Monitors, AI Setup, Updates)
struct CustomizeTabView: View {
    let state: BuddyState
    @FocusState private var fieldFocused: Bool

    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        HStack(spacing: 10) {
            // Left: Scrollable Appearance, Home Tiles, Behavior & Updates
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) {
                    // Accent + Size
                    HStack(spacing: 6) {
                        ForEach(BuddyAccent.allCases) { item in
                            Circle()
                                .fill(item.color)
                                .frame(width: 14, height: 14)
                                .overlay(Circle().stroke(.white, lineWidth: state.prefs.accent == item ? 1.8 : 0))
                                .onTapGesture { state.prefs.accent = item }
                        }
                        Spacer()
                        ForEach(BuddyWidthPreset.allCases) { preset in
                            Button(preset.rawValue.prefix(3)) { state.prefs.widthPreset = preset }
                                .buttonStyle(.plain)
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(state.prefs.widthPreset == preset ? accent.opacity(0.28) : Color.white.opacity(0.08), in: Capsule())
                                .foregroundStyle(state.prefs.widthPreset == preset ? .white : .white.opacity(0.65))
                        }
                    }

                    // Visible Tabs
                    HStack(spacing: 4) {
                        ForEach(BuddyTab.mainTabs) { tab in
                            let on = state.prefs.enabledTabs.contains(tab)
                            Button { state.prefs.toggleTab(tab) } label: {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 10, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4.5)
                                    .background(on ? accent.opacity(0.26) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                                    .foregroundStyle(on ? .white : .white.opacity(0.35))
                            }
                            .buttonStyle(.plain)
                            .help("Toggle \(tab.rawValue)")
                        }
                    }

                    // 4 Home Tile Customizer
                    Text("Home Quick Tiles")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))

                    HStack(spacing: 4) {
                        ForEach(0..<4, id: \.self) { slot in
                            let current = slot < state.prefs.homeActions.count ? state.prefs.homeActions[slot] : HomeActionKind.defaultFour[slot]
                            Menu {
                                ForEach(HomeActionKind.allCases) { choice in
                                    Button(choice.rawValue) {
                                        state.prefs.setHomeAction(choice, at: slot)
                                    }
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: current.icon).font(.system(size: 9))
                                    Text(current.rawValue).font(.system(size: 9, weight: .medium)).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                                .padding(.horizontal, 4)
                                .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 6))
                                .foregroundStyle(.white.opacity(0.9))
                            }
                            .menuStyle(.borderlessButton)
                        }
                    }

                    // Behavior Toggles
                    HStack(spacing: 10) {
                        Toggle("Hover", isOn: Binding(get: { state.prefs.hoverToOpen }, set: { state.prefs.hoverToOpen = $0 }))
                        Toggle("Wings", isOn: Binding(get: { state.prefs.showWings }, set: { state.prefs.showWings = $0 }))
                        Toggle("HUDs", isOn: Binding(
                            get: { state.prefs.enableHUDs },
                            set: { state.prefs.enableHUDs = $0; state.hud.enabled = $0 }
                        ))
                        Toggle("Stats", isOn: Binding(get: { state.prefs.showTelemetry }, set: { state.prefs.showTelemetry = $0 }))
                    }
                    .toggleStyle(.checkbox)
                    .font(.system(size: 10))

                    HStack(spacing: 10) {
                        Toggle("Follow Screen", isOn: Binding(get: { state.prefs.followActiveScreen }, set: { state.prefs.followActiveScreen = $0 }))
                        Toggle("Hide Fullscreen", isOn: Binding(get: { state.prefs.hideInFullscreen }, set: { state.prefs.hideInFullscreen = $0 }))
                        Toggle("Login", isOn: Binding(get: { state.launchAtLogin }, set: { state.setLaunchAtLogin($0) }))
                    }
                    .toggleStyle(.checkbox)
                    .font(.system(size: 10))

                    // Native macOS HUD Suppression Status
                    if state.prefs.enableHUDs {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(state.hud.isInterceptingNativeHUD ? Color.green : Color.orange)
                                .frame(width: 6, height: 6)
                            Text(state.hud.isInterceptingNativeHUD ? "macOS HUD replaced cleanly" : "Grant Accessibility to hide macOS HUD")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.white.opacity(0.65))
                                .lineLimit(1)
                            Spacer()
                            if !state.hud.isInterceptingNativeHUD {
                                Button("Enable") {
                                    state.hud.requestAccessibilityForHUDSuppression()
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color.orange.opacity(0.24), in: Capsule())
                                .foregroundStyle(.orange)
                            }
                        }
                    }

                    // Updates Row
                    HStack(spacing: 6) {
                        Text("v\(state.updater.currentVersion)")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.45))
                        Spacer()
                        updateButton
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))

            // Right: AI Agent Setup (Local Scanner, Lapis Cluster, Browser Connect, Cloud APIs)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Text("Buddy Setup")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                        Spacer()
                        Button {
                            state.modelScanner.scan(customEndpoint: state.prefs.aiEndpoint, provider: state.prefs.aiProvider)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: state.modelScanner.isScanning ? "hourglass" : "arrow.clockwise")
                                    .font(.system(size: 9))
                                Text(state.modelScanner.isScanning ? "Scanning" : "Scan")
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background(Color.white.opacity(0.10), in: Capsule())
                            .foregroundStyle(.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                    }

                    // Provider Pills
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(AIProviderKind.allCases) { kind in
                                Button(kind.rawValue) {
                                    state.prefs.switchProvider(kind)
                                    if kind == .local || kind == .lapis {
                                        state.modelScanner.scan(customEndpoint: state.prefs.aiEndpoint, provider: kind)
                                    }
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 3)
                                .background(state.prefs.aiProvider == kind ? accent.opacity(0.30) : Color.white.opacity(0.08), in: Capsule())
                                .foregroundStyle(state.prefs.aiProvider == kind ? .white : .white.opacity(0.65))
                            }
                        }
                    }

                    switch state.prefs.aiProvider {
                    case .local:
                        localAgentSection
                    case .lapis:
                        lapisAgentSection
                    case .webBrowser:
                        browserAgentSection
                    case .openAICompatible, .anthropic, .gemini:
                        cloudAPIAgentSection
                    }
                }
            }
            .onAppear {
                state.modelScanner.scan(customEndpoint: state.prefs.aiEndpoint, provider: state.prefs.aiProvider)
            }
            .onChange(of: fieldFocused) { _, focused in state.isTypingFieldActive = focused }
            .padding(10)
            .frame(width: 268)
            .frame(maxHeight: .infinity)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    @ViewBuilder
    private var localAgentSection: some View {
        let scanner = state.modelScanner
        let localModels = scanner.discoveredModels.filter { $0.source != "Lapis" && $0.source != "Custom" }

        HStack(spacing: 5) {
            Text(scanner.hardwareSummary)
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
            if scanner.status.ollamaInstalled && !scanner.status.ollamaRunning {
                Button("Start Ollama") {
                    scanner.launchOllamaApp()
                }
                .buttonStyle(.plain)
                .font(.system(size: 9, weight: .semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.green.opacity(0.24), in: Capsule())
                .foregroundStyle(.green)
            }
        }

        if !scanner.hasAnyLocalRuntime {
            VStack(alignment: .leading, spacing: 5) {
                Text("No local LLM runtime found. Install one for your Mac?")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.orange)
                HStack(spacing: 6) {
                    Button { scanner.installOllama() } label: {
                        Label("Install Ollama", systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(accent.opacity(0.28), in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    Button { scanner.installLlamaCpp() } label: {
                        Label("Install llama.cpp", systemImage: "terminal.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.10), in: Capsule())
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(7)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        } else if !localModels.isEmpty {
            Text("Installed Models (\(localModels.count))")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.65))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(localModels) { m in
                        let selected = (state.prefs.aiModel == m.name)
                        Button {
                            state.prefs.selectDiscoveredModel(m)
                        } label: {
                            Text(m.name)
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3.5)
                                .background(selected ? accent.opacity(0.32) : Color.white.opacity(0.09), in: Capsule())
                                .foregroundStyle(selected ? .white : .white.opacity(0.82))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        } else {
            Text("Runtime detected (\(runtimeBadges(scanner.status))) — no models pulled yet.")
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.6))
        }

        Text("Recommended for \(scanner.systemRAMGB) GB")
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(.white.opacity(0.6))

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(scanner.recommendedModels) { rec in
                    Button {
                        if scanner.status.ollamaInstalled {
                            scanner.pullOllamaModel(rec.tag)
                        } else {
                            scanner.installOllama()
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.down.circle").font(.system(size: 8.5))
                            Text("\(rec.tag) · \(rec.sizeGB)")
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                        }
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .foregroundStyle(.white.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                    .help("\(rec.note) — pulls via Ollama")
                }
            }
        }
    }

    @ViewBuilder
    private var lapisAgentSection: some View {
        let lapisModels = state.modelScanner.discoveredModels.filter { $0.source == "Lapis" || $0.source == "Custom" }

        HStack(spacing: 5) {
            Circle()
                .fill(state.modelScanner.status.customEndpointReachable ? Color.green : Color.orange)
                .frame(width: 6, height: 6)
            Text(
                state.modelScanner.status.customEndpointReachable
                    ? "Connected · \(lapisModels.count) models"
                    : "Enter Lapis gateway URL (:8787)"
            )
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(state.modelScanner.status.customEndpointReachable ? .green : .white.opacity(0.6))
            Spacer()
        }

        TextField("http://<lapis-host>:8787/v1/chat/completions", text: Binding(
            get: { state.prefs.aiEndpoint },
            set: { state.prefs.aiEndpoint = $0 }
        ))
        .textFieldStyle(.plain)
        .font(.system(size: 10, design: .monospaced))
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
        .focused($fieldFocused)
        .onSubmit {
            state.modelScanner.scan(customEndpoint: state.prefs.aiEndpoint, provider: .lapis)
        }

        if !lapisModels.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(lapisModels) { m in
                        let selected = (state.prefs.aiModel == m.name)
                        Button {
                            state.prefs.selectDiscoveredModel(m)
                        } label: {
                            Text(m.name)
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3.5)
                                .background(selected ? accent.opacity(0.32) : Color.white.opacity(0.09), in: Capsule())
                                .foregroundStyle(selected ? .white : .white.opacity(0.82))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        } else {
            TextField("Model ID (e.g. gpt-oss-20b)", text: Binding(
                get: { state.prefs.aiModel },
                set: { state.prefs.aiModel = $0 }
            ))
            .textFieldStyle(.plain)
            .font(.system(size: 10, design: .monospaced))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
            .focused($fieldFocused)
        }
    }

    @ViewBuilder
    private var browserAgentSection: some View {
        Text("Use your signed-in browser — no API key needed:")
            .font(.system(size: 9.5))
            .foregroundStyle(.white.opacity(0.6))

        HStack(spacing: 6) {
            ForEach(WebAgentService.allCases) { svc in
                let selected = (state.prefs.webAgent == svc)
                Button {
                    state.prefs.webAgent = svc
                    state.prefs.aiModel = svc.rawValue
                    state.prefs.aiEndpoint = svc.signInURL.absoluteString
                } label: {
                    Text(svc.rawValue)
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(selected ? accent.opacity(0.32) : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(selected ? .white : .white.opacity(0.75))
                }
                .buttonStyle(.plain)
            }
        }

        Button {
            NSWorkspace.shared.open(state.prefs.webAgent.signInURL)
        } label: {
            Label("Open \(state.prefs.webAgent.rawValue) in Browser", systemImage: "safari.fill")
                .font(.system(size: 10, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5.5)
                .background(accent.opacity(0.24), in: Capsule())
                .foregroundStyle(accent)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var cloudAPIAgentSection: some View {
        HStack(spacing: 6) {
            if let consoleURL = state.prefs.aiProvider.apiKeyConsoleURL {
                Button {
                    NSWorkspace.shared.open(consoleURL)
                } label: {
                    Label("Connect in Browser", systemImage: "safari.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accent.opacity(0.24), in: Capsule())
                        .foregroundStyle(accent)
                }
                .buttonStyle(.plain)
            }

            Button {
                if let pasted = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !pasted.isEmpty {
                    state.prefs.aiApiKey = pasted
                }
            } label: {
                Label("Paste Key", systemImage: "doc.on.clipboard")
                    .font(.system(size: 9.5, weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .foregroundStyle(.white.opacity(0.85))
            }
            .buttonStyle(.plain)
        }

        TextField("Endpoint URL", text: Binding(get: { state.prefs.aiEndpoint }, set: { state.prefs.aiEndpoint = $0 }))
            .textFieldStyle(.plain)
            .font(.system(size: 10, design: .monospaced))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
            .focused($fieldFocused)

        HStack(spacing: 6) {
            TextField("Model", text: Binding(get: { state.prefs.aiModel }, set: { state.prefs.aiModel = $0 }))
                .textFieldStyle(.plain)
                .font(.system(size: 10, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                .focused($fieldFocused)

            SecureField("API Key", text: Binding(get: { state.prefs.aiApiKey }, set: { state.prefs.aiApiKey = $0 }))
                .textFieldStyle(.plain)
                .font(.system(size: 10))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                .focused($fieldFocused)
        }
    }

    private func runtimeBadges(_ st: LocalRuntimeStatus) -> String {
        var names: [String] = []
        if st.ollamaInstalled { names.append("Ollama") }
        if st.llamaCppInstalled { names.append("llama.cpp") }
        if st.lmStudioInstalled { names.append("LM Studio") }
        return names.isEmpty ? "None" : names.joined(separator: ", ")
    }

    @ViewBuilder
    private var updateButton: some View {
        switch state.updater.status {
        case .checking:
            Text("Checking...").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.6))
        case .upToDate:
            Text("Up to date").font(.system(size: 9.5, weight: .medium)).foregroundStyle(.green)
        case .available(let release):
            Button("Install v\(release.version)") { state.updater.installAvailableUpdate() }
                .buttonStyle(.plain)
                .font(.system(size: 9.5, weight: .semibold))
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Color.green.opacity(0.26), in: Capsule())
                .foregroundStyle(.green)
        case .downloading:
            Text("Downloading...").font(.system(size: 9.5)).foregroundStyle(accent)
        case .installing:
            Text("Installing...").font(.system(size: 9.5)).foregroundStyle(.green)
        case .failed:
            Button("Retry Update") { state.updater.checkForUpdates() }
                .buttonStyle(.plain)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.orange)
        case .idle:
            Button("Check Updates") { state.updater.checkForUpdates() }
                .buttonStyle(.plain)
                .font(.system(size: 9.5, weight: .semibold))
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Color.white.opacity(0.10), in: Capsule())
                .foregroundStyle(.white.opacity(0.85))
        }
    }
}
