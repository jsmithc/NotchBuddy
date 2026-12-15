import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 0. Home Tab (Left: 4 Quick Action Tiles · Right: Live Dynamic Wing Widget)
struct HomeTabView: View {
    let state: BuddyState
    private var accent: Color { state.prefs.accent.color }

    private var leftWidth: CGFloat {
        state.prefs.widthPreset == .compact ? 210 : 244
    }

    private var dateSubtitle: String {
        let df = DateFormatter()
        df.dateFormat = "EEEE, MMM d"
        return df.string(from: Date())
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            // LEFT SIDE: 4 Quick Action Tiles (exact 2x2 grid aligned flush with right widget)
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    QuickActionTile(
                        title: state.audio.isMuted ? "Unmute" : "Mute",
                        icon: state.audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                        tint: state.audio.isMuted ? .red : accent,
                        isActive: state.audio.isMuted
                    ) {
                        state.audio.toggleMute()
                    }

                    QuickActionTile(
                        title: "Screenshot",
                        icon: "viewfinder",
                        tint: .cyan,
                        isActive: false
                    ) {
                        triggerRegionScreenshot()
                    }
                }
                .frame(maxHeight: .infinity)

                HStack(spacing: 8) {
                    QuickActionTile(
                        title: state.showMirror ? "Mirror On" : "Mirror",
                        icon: state.showMirror ? "video.fill" : "camera.viewfinder",
                        tint: .green,
                        isActive: state.showMirror
                    ) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            state.showMirror.toggle()
                        }
                    }

                    QuickActionTile(
                        title: "Sleep",
                        icon: "moon.fill",
                        tint: .indigo,
                        isActive: false
                    ) {
                        sleepDisplay()
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(width: leftWidth)
            .frame(maxHeight: .infinity)

            // RIGHT SIDE: Live Widget (expands what the dynamic wings show)
            liveWingWidget
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            .clipShape(RoundedRectangle(cornerRadius: 16))
        } else if state.audio.track.isPlaying {
            // Expanded Live Audio Wing
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(
                                LinearGradient(
                                    colors: [accent.opacity(0.85), accent.opacity(0.35)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 40, height: 40)
                        BuddyEqualizer(isPlaying: true, color: .white)
                    }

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
                    Button { state.audio.previousTrack() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.plain)

                    Button { state.audio.togglePlayPause() } label: {
                        Image(systemName: "pause.circle.fill")
                            .font(.system(size: 25))
                            .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)

                    Button { state.audio.nextTrack() } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.plain)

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
                    Button {
                        state.timer.toggle()
                    } label: {
                        Label("Pause", systemImage: "pause.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.25), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)

                    Button {
                        state.timer.reset()
                    } label: {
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
                    Button {
                        state.selectedTab = .files
                    } label: {
                        Text("Open Files")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(accent.opacity(0.24), in: Capsule())
                            .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)

                    Button {
                        state.fileCache.shareViaAirDrop(state.fileCache.items)
                    } label: {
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
            // Idle Live Overview Card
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
                        state.selectedTab = .aiChat
                        state.onRequestKeyFocus?()
                    } label: {
                        Label("Ask AI", systemImage: "sparkles")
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

    private func triggerRegionScreenshot() {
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
        .scaleEffect(hovered ? 1.02 : 1.0)
        .animation(.easeOut(duration: 0.14), value: hovered)
        .onHover { hovered = $0 }
    }
}

// MARK: - 1. Audio Tab
struct AudioTabView: View {
    let state: BuddyState
    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        HStack(spacing: 12) {
            // Now Playing Card
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(
                                LinearGradient(
                                    colors: [accent.opacity(0.85), accent.opacity(0.35)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 52, height: 52)
                        if state.audio.track.isPlaying {
                            BuddyEqualizer(isPlaying: true, color: .white)
                        } else {
                            Image(systemName: "music.note")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(state.audio.track.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(state.audio.track.artist)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.62))
                            .lineLimit(1)
                        if state.audio.track.app != .none {
                            Text(state.audio.track.app.rawValue)
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(accent.opacity(0.22), in: Capsule())
                                .foregroundStyle(accent)
                        }
                    }
                    Spacer(minLength: 0)
                }

                Spacer(minLength: 0)

                HStack(spacing: 22) {
                    Spacer()
                    Button { state.audio.previousTrack() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 16))
                    }
                    .buttonStyle(.plain)

                    Button { state.audio.togglePlayPause() } label: {
                        Image(systemName: state.audio.track.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)

                    Button { state.audio.nextTrack() } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 16))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .foregroundStyle(.white)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))

            // System Output Volume Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Output", systemImage: state.audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                    Spacer()
                    Text(state.audio.isMuted ? "Muted" : "\(Int(state.audio.systemVolume))%")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(state.audio.isMuted ? .red : accent)
                }

                Spacer(minLength: 0)

                Slider(
                    value: Binding(
                        get: { state.audio.systemVolume },
                        set: { state.audio.setVolume($0) }
                    ),
                    in: 0...100
                )
                .tint(accent)

                HStack(spacing: 8) {
                    Button {
                        state.audio.toggleMute()
                    } label: {
                        Label(
                            state.audio.isMuted ? "Unmute" : "Mute",
                            systemImage: state.audio.isMuted ? "speaker.wave.1.fill" : "speaker.slash.fill"
                        )
                        .font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            state.audio.isMuted ? Color.red.opacity(0.24) : Color.white.opacity(0.10),
                            in: Capsule()
                        )
                        .foregroundStyle(state.audio.isMuted ? .red : .white)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .frame(width: 190)
            .frame(maxHeight: .infinity)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

// MARK: - 2. Clipboard History Tab
struct ClipboardTabView: View {
    let state: BuddyState
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                    TextField("Search clipboard history...", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .focused($searchFocused)
                        .onChange(of: searchFocused) { _, focused in
                            state.isTypingFieldActive = focused
                        }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(Color.white.opacity(0.08), in: Capsule())

                Text("\(state.clipboard.entries.count) saved")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.45))

                Button("Clear") {
                    state.clipboard.clearUnpinned()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.65))
            }

            let items = state.clipboard.filtered(by: query)
            if items.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 20))
                        .foregroundStyle(.white.opacity(0.4))
                    Text(query.isEmpty ? "Copy anything to see it here" : "No matching snippets")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 5) {
                        ForEach(items) { entry in
                            ClipboardRow(
                                entry: entry,
                                isJustCopied: state.clipboard.lastCopiedID == entry.id,
                                accent: accent,
                                onCopy: { state.clipboard.copy(entry) },
                                onPin: { state.clipboard.togglePin(entry) },
                                onDelete: { state.clipboard.remove(entry) }
                            )
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ClipboardRow: View {
    let entry: ClipboardEntry
    let isJustCopied: Bool
    let accent: Color
    let onCopy: () -> Void
    let onPin: () -> Void
    let onDelete: () -> Void

    @State private var hovered = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: entry.isURL ? "link" : "text.alignleft")
                .font(.system(size: 10.5))
                .foregroundStyle(entry.isPinned ? .orange : accent.opacity(0.85))
                .frame(width: 16)

            Text(entry.preview)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            if isJustCopied {
                Label("Copied", systemImage: "checkmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.green)
            } else if hovered {
                HStack(spacing: 6) {
                    Button(action: onPin) {
                        Image(systemName: entry.isPinned ? "pin.slash.fill" : "pin")
                            .font(.system(size: 10.5))
                            .foregroundStyle(entry.isPinned ? .orange : .white.opacity(0.65))
                    }
                    .buttonStyle(.plain)

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Text("\(entry.text.count)c")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(isJustCopied ? Color.green.opacity(0.16) : Color.white.opacity(hovered ? 0.12 : 0.06))
        )
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture { onCopy() }
    }
}

// MARK: - 3. Files Tab (Left: Customizable Drop Folders · Right: Quick File Cache)
struct FilesTabView: View {
    let state: BuddyState
    @State private var cacheTargeted = false

    private var accent: Color { state.prefs.accent.color }
    private var leftColumnWidth: CGFloat {
        state.prefs.widthPreset == .compact ? 196 : 230
    }

    private let folderColumns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        HStack(spacing: 10) {
            // LEFT SIDE: Customizable Folder Drop Targets
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Label("Drop To", systemImage: "folder.badge.plus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))

                    Spacer()

                    Button {
                        state.dropFolders.addCustomFolder()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 20, height: 18)
                            .background(Color.white.opacity(0.10), in: Capsule())
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                    .help("Add custom folder")

                    Button {
                        state.dropFolders.resetDefaults()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 9.5, weight: .semibold))
                            .frame(width: 20, height: 18)
                            .background(Color.white.opacity(0.08), in: Capsule())
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                    .help("Reset default folders")
                }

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

                if let msg = state.dropFolders.lastActionMessage {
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
                        Button {
                            state.fileCache.shareViaAirDrop(state.fileCache.items)
                        } label: {
                            Image(systemName: "airplayaudio")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 22, height: 18)
                                .background(accent.opacity(0.24), in: Capsule())
                                .foregroundStyle(accent)
                        }
                        .buttonStyle(.plain)
                        .help("AirDrop all cached files")

                        Button("Clear") {
                            state.fileCache.clear()
                        }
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
                        Text("Quick memory shelf · drag out anywhere or onto a folder")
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

private struct FolderDropSpot: View {
    let folder: DropFolder
    let accent: Color
    let onOpen: () -> Void
    let onRemove: () -> Void
    let onDropURLs: @MainActor ([URL]) -> Void

    @State private var isTargeted = false
    @State private var isHovered = false

    private var tint: Color {
        folder.isTrash ? Color.red : accent
    }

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
                    .fill(
                        isTargeted
                            ? tint.opacity(0.35)
                            : Color.white.opacity(isHovered ? 0.12 : 0.07)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(
                        isTargeted ? tint : Color.white.opacity(0.08),
                        lineWidth: isTargeted ? 1.5 : 0.6
                    )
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
        .scaleEffect(isTargeted ? 1.04 : 1.0)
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
                    .frame(width: 36, height: 36)
                    .padding(.top, 4)

                if hovered {
                    Button(action: onRemove) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.9))
                            .background(Color.black.opacity(0.6), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: 10, y: -2)
                }
            }

            Text(item.name)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 78)

            Text(item.formattedSize)
                .font(.system(size: 8.5, design: .monospaced))
                .foregroundStyle(accent.opacity(0.9))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .frame(width: 90, height: 102)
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
                Task { @MainActor in
                    onReady([url])
                }
            }
        }
    }
    return true
}

// MARK: - 4. AI Chat Tab
struct AIChatTabView: View {
    let state: BuddyState
    @FocusState private var inputFocused: Bool

    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        VStack(spacing: 8) {
            // Top bar: Agent Persona + Model badge + Clear
            HStack(spacing: 6) {
                ForEach(AgentPersona.allCases) { persona in
                    Button(persona.rawValue) {
                        state.aiChat.persona = persona
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        state.aiChat.persona == persona ? accent.opacity(0.28) : Color.white.opacity(0.07),
                        in: Capsule()
                    )
                    .foregroundStyle(state.aiChat.persona == persona ? .white : .white.opacity(0.6))
                }

                Spacer()

                Button {
                    state.selectedTab = .settings
                } label: {
                    Text("\(state.prefs.aiProvider.rawValue) · \(state.prefs.aiModel)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
                .buttonStyle(.plain)

                if !state.aiChat.messages.isEmpty {
                    Button("Clear") { state.aiChat.clear() }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }

            // Message Feed
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    if state.aiChat.messages.isEmpty {
                        VStack(spacing: 4) {
                            Text("Quick Chat with \(state.aiChat.persona.rawValue)")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.8))
                            Text("Uses \(state.prefs.aiProvider.rawValue) (\(state.prefs.aiModel)) — edit in Customize")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 26)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            ForEach(state.aiChat.messages) { msg in
                                HStack(alignment: .top, spacing: 6) {
                                    if msg.role == .user { Spacer(minLength: 40) }

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(msg.text)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(msg.role == .error ? .red : .white.opacity(0.92))
                                            .textSelection(.enabled)

                                        if msg.role == .assistant {
                                            Button {
                                                state.aiChat.copy(msg)
                                            } label: {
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
                                                    ? accent.opacity(0.30)
                                                    : (msg.role == .error ? Color.red.opacity(0.14) : Color.white.opacity(0.08))
                                            )
                                    )

                                    if msg.role != .user { Spacer(minLength: 30) }
                                }
                                .id(msg.id)
                            }
                        }
                    }
                }
                .onChange(of: state.aiChat.messages.count) { _, _ in
                    if let last = state.aiChat.messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }

            // Input Row
            HStack(spacing: 6) {
                Button {
                    if let latest = state.clipboard.entries.first?.text {
                        let prefix = state.aiChat.draft.isEmpty ? "" : "\n"
                        state.aiChat.draft += "\(prefix)\(latest.prefix(400))"
                    }
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Attach latest clipboard item")

                TextField("Ask your AI agent...", text: Binding(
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
                .onSubmit {
                    state.aiChat.send(using: state.prefs)
                }

                Button {
                    state.aiChat.send(using: state.prefs)
                } label: {
                    if state.aiChat.isSending {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 28, height: 26)
                    } else {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(accent)
                    }
                }
                .buttonStyle(.plain)
                .disabled(state.aiChat.isSending)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 5. More / Tools Tab (Scratchpad + Timer + Mirror)
struct ToolsTabView: View {
    let state: BuddyState
    @FocusState private var padFocused: Bool

    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        HStack(spacing: 12) {
            // Quick Scratchpad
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

                    Button("Clear") {
                        state.prefs.scratchpadText = ""
                    }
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

            // Right Column: Mirror or Timer
            if state.showMirror {
                ZStack(alignment: .topTrailing) {
                    CameraMirrorView()
                    Button {
                        withAnimation { state.showMirror = false }
                    } label: {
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
                        Button {
                            withAnimation { state.showMirror = true }
                        } label: {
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
                        Button {
                            state.timer.toggle()
                        } label: {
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

// MARK: - 6. Customize Tab
struct CustomizeTabView: View {
    let state: BuddyState
    @FocusState private var fieldFocused: Bool

    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        HStack(spacing: 12) {
            // Left: Appearance & Modules
            VStack(alignment: .leading, spacing: 9) {
                Text("Appearance & Modules")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))

                // Accent Swatches
                HStack(spacing: 8) {
                    Text("Accent")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    ForEach(BuddyAccent.allCases) { item in
                        Circle()
                            .fill(item.color)
                            .frame(width: 16, height: 16)
                            .overlay(
                                Circle()
                                    .stroke(.white, lineWidth: state.prefs.accent == item ? 2 : 0)
                            )
                            .onTapGesture { state.prefs.accent = item }
                    }
                }

                // Size Preset
                HStack(spacing: 6) {
                    Text("Size")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    ForEach(BuddyWidthPreset.allCases) { preset in
                        Button(preset.rawValue) {
                            state.prefs.widthPreset = preset
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            state.prefs.widthPreset == preset ? accent.opacity(0.28) : Color.white.opacity(0.08),
                            in: Capsule()
                        )
                        .foregroundStyle(state.prefs.widthPreset == preset ? .white : .white.opacity(0.65))
                    }
                }

                // Visible Tabs
                HStack(spacing: 4) {
                    ForEach(BuddyTab.mainTabs) { tab in
                        let on = state.prefs.enabledTabs.contains(tab)
                        Button {
                            state.prefs.toggleTab(tab)
                        } label: {
                            Image(systemName: tab.icon)
                                .font(.system(size: 10.5, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(on ? accent.opacity(0.26) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                                .foregroundStyle(on ? .white : .white.opacity(0.35))
                        }
                        .buttonStyle(.plain)
                        .help("Toggle \(tab.rawValue) tab")
                    }
                }

                HStack(spacing: 12) {
                    Toggle("Hover", isOn: Binding(
                        get: { state.prefs.hoverToOpen },
                        set: { state.prefs.hoverToOpen = $0 }
                    ))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))

                    Toggle("Wings", isOn: Binding(
                        get: { state.prefs.showWings },
                        set: { state.prefs.showWings = $0 }
                    ))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))

                    Toggle("Login", isOn: Binding(
                        get: { state.launchAtLogin },
                        set: { state.setLaunchAtLogin($0) }
                    ))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))
                }

                // Updates row
                HStack(spacing: 6) {
                    Text("v\(state.updater.currentVersion)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))

                    Spacer()

                    switch state.updater.status {
                    case .checking:
                        Text("Checking...")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.6))
                    case .upToDate:
                        Text("Up to date")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.green)
                    case .available(let release):
                        Button("Install v\(release.version)") {
                            state.updater.installAvailableUpdate()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.green.opacity(0.26), in: Capsule())
                        .foregroundStyle(.green)
                    case .downloading:
                        Text("Downloading...")
                            .font(.system(size: 10))
                            .foregroundStyle(accent)
                    case .installing:
                        Text("Installing...")
                            .font(.system(size: 10))
                            .foregroundStyle(.green)
                    case .failed:
                        Button("Retry Update") {
                            state.updater.checkForUpdates()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.orange)
                    case .idle:
                        Button("Check Updates") {
                            state.updater.checkForUpdates()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.10), in: Capsule())
                        .foregroundStyle(.white.opacity(0.85))
                    }
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))

            // Right: AI Agent Settings
            VStack(alignment: .leading, spacing: 7) {
                Text("AI Agent Setup")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))

                HStack(spacing: 4) {
                    ForEach(AIProviderKind.allCases) { kind in
                        Button(kind.rawValue) {
                            state.prefs.switchProvider(kind)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            state.prefs.aiProvider == kind ? accent.opacity(0.28) : Color.white.opacity(0.08),
                            in: Capsule()
                        )
                        .foregroundStyle(state.prefs.aiProvider == kind ? .white : .white.opacity(0.65))
                    }
                }

                TextField("Endpoint URL", text: Binding(
                    get: { state.prefs.aiEndpoint },
                    set: { state.prefs.aiEndpoint = $0 }
                ))
                .textFieldStyle(.plain)
                .font(.system(size: 11, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                .focused($fieldFocused)

                HStack(spacing: 6) {
                    TextField("Model", text: Binding(
                        get: { state.prefs.aiModel },
                        set: { state.prefs.aiModel = $0 }
                    ))
                    .textFieldStyle(.plain)
                    .font(.system(size: 11, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                    .focused($fieldFocused)

                    SecureField("API Key (optional for local)", text: Binding(
                        get: { state.prefs.aiApiKey },
                        set: { state.prefs.aiApiKey = $0 }
                    ))
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                    .focused($fieldFocused)
                }
            }
            .onChange(of: fieldFocused) { _, focused in
                state.isTypingFieldActive = focused
            }
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        }
    }
}
