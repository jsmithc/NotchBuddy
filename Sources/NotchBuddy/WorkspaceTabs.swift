import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 0. Home Tab (Left: 4 Customizable Quick Action Tiles · Right: Live Dynamic Wing Widget)
struct HomeTabView: View {
    let state: BuddyState
    @State private var screenshotSplitOpen = false
    @State private var activeLiveWidget: HomeActionKind?
    @State private var quickSessionID: UUID?
    @State private var quickDraft = ""
    @State private var quickAttachment: ChatAttachment?
    @State private var quickDropTargeted = false
    @State private var quickFocused = false
    @State private var quickCompletionOptions: [SlashCommand] = []
    @State private var quickSelectedIndex: Int?
    private var accent: Color { state.prefs.accent.color }
    private var petColor: Color {
        state.prefs.activeCustomStyle?.primaryColor ?? state.prefs.buddyPetColor.resolvedColor(accent: accent)
    }
    private var liveBuddyMood: BuddyMood {
        state.aiChat.wingMood(voicePhase: state.voice.phase)
    }

    private var isSplitMusicLayout: Bool {
        !state.showMirror && activeLiveWidget == nil && state.audio.track.isPlaying
    }

    private var leftWidth: CGFloat {
        if isSplitMusicLayout {
            switch state.prefs.widthPreset {
            case .compact: return 164
            case .standard: return 190
            case .wide: return 216
            }
        }
        switch state.prefs.widthPreset {
        case .compact: return 200
        case .standard: return 236
        case .wide: return 268
        }
    }

    private var musicArtworkSize: CGFloat {
        switch state.prefs.widthPreset {
        case .compact: return 76
        case .standard: return 88
        case .wide: return 98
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
                activeLiveWidget = nil
                quickSessionID = nil
                quickDraft = ""
                quickFocused = false
                quickCompletionOptions = []
                quickSelectedIndex = nil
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
        } else if kind.isLiveWidget {
            HomeLiveWidgetTile(state: state, kind: kind, isSelected: activeLiveWidget == kind) {
                withAnimation(.easeInOut(duration: 0.18)) {
                    state.showMirror = false
                    activeLiveWidget = (activeLiveWidget == kind) ? nil : kind
                }
            }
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
        case .calendar:
            return ("Calendar", "calendar", .red, activeLiveWidget == .calendar)
        case .reminders:
            return ("Reminders", "checklist", .orange, activeLiveWidget == .reminders)
        case .gmail:
            return ("Gmail", "envelope.fill", .red, activeLiveWidget == .gmail)
        case .github:
            return ("GitHub", "chevron.left.forwardslash.chevron.right", .purple, activeLiveWidget == .github)
        case .resumeChat:
            return ("Last Conversation", "bubble.left.fill", accent, false)
        case .help:
            return ("Help", "questionmark.circle.fill", .blue, false)
        }
    }

    private func performHomeAction(_ kind: HomeActionKind) {
        switch kind {
        case .mute:
            state.audio.toggleMute()
        case .screenshot:
            triggerRegionScreenshot()
        case .mirror:
            withAnimation(.easeInOut(duration: 0.2)) {
                activeLiveWidget = nil
                state.showMirror.toggle()
            }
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
        case .calendar, .reminders, .gmail, .github:
            withAnimation(.easeInOut(duration: 0.18)) {
                state.showMirror = false
                activeLiveWidget = (activeLiveWidget == kind) ? nil : kind
            }
        case .resumeChat:
            if let last = state.aiChat.sessions.max(by: { $0.updatedAt < $1.updatedAt }) {
                state.aiChat.selectChat(last.id)
            }
            state.openBuddyWindow()
        case .help:
            state.settingsSection = .help
            state.selectedTab = .settings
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
        } else if let widget = activeLiveWidget {
            HomeLiveWidgetDetailCard(state: state, kind: widget) {
                withAnimation(.easeInOut(duration: 0.18)) { activeLiveWidget = nil }
            }
        } else if state.audio.track.isPlaying {
            // Split right side: Music on the left (bigger album cover + title/artist + controls below), Buddy quick chat on the right
            HStack(spacing: 8) {
                homeMusicCard
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                quickChatPanel(compact: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            quickChatPanel(compact: false)
        }
    }

    private var homeMusicCard: some View {
        let track = state.audio.track
        let musicTint = state.audio.artworkAccentColor ?? accent
        return VStack(spacing: 3) {
            // Larger centered album cover on top
            ZStack(alignment: .topTrailing) {
                artworkBadge(size: musicArtworkSize)
                    .shadow(color: musicTint.opacity(0.32), radius: 10, y: 2)
                if state.timer.isRunning {
                    Text(state.timer.formattedRemaining)
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.black.opacity(0.72), in: Capsule())
                        .foregroundStyle(.orange)
                        .offset(x: 6, y: -4)
                }
            }

            // Title & Artist cleanly below the album cover
            VStack(spacing: 1) {
                Text(track.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(track.artist)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.60))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity)

            Spacer(minLength: 0)

            if track.duration > 1 {
                GeometryReader { geo in
                    let frac = min(max(track.position / track.duration, 0), 1)
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.14))
                        Capsule().fill(musicTint).frame(width: geo.size.width * frac)
                    }
                }
                .frame(height: 2.5)
            }

            // Playback controls cleanly at the bottom
            HStack(spacing: 14) {
                if track.app != .browser && track.app != .system {
                    Button { state.audio.previousTrack() } label: {
                        Image(systemName: "backward.fill").font(.system(size: 11.5))
                    }
                    .buttonStyle(.plain)
                    .help("Previous track")

                    Button { state.audio.togglePlayPause() } label: {
                        Image(systemName: track.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(musicTint)
                    }
                    .buttonStyle(.plain)
                    .help(track.isPlaying ? "Pause" : "Play")

                    Button { state.audio.nextTrack() } label: {
                        Image(systemName: "forward.fill").font(.system(size: 11.5))
                    }
                    .buttonStyle(.plain)
                    .help("Next track")
                } else {
                    Button { state.audio.togglePlayPause() } label: {
                        Image(systemName: track.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 21))
                            .foregroundStyle(musicTint)
                    }
                    .buttonStyle(.plain)
                    .help("Play / Pause")

                    Button {
                        state.selectedTab = .audio
                    } label: {
                        Label("Audio", systemImage: "waveform")
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(musicTint.opacity(0.22), in: Capsule())
                            .foregroundStyle(musicTint)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .foregroundStyle(.white.opacity(0.92))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.07))
                if state.audio.artworkAccentColor != nil {
                    RadialGradient(
                        colors: [musicTint.opacity(0.22), .clear],
                        center: .top,
                        startRadius: 8,
                        endRadius: 130
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
        )
    }

    private func quickChatPanel(compact: Bool) -> some View {
        let session = quickSessionID.flatMap { state.aiChat.session(withID: $0) }
        let model = state.prefs.aiModel.isEmpty ? "Choose model" : (state.prefs.aiModel == "auto" ? "Auto" : state.prefs.aiModel
            .components(separatedBy: "/").last!.replacingOccurrences(of: ".gguf", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "(?i)[-_](?:IQ[1-4]|Q[2-8]|BF16|FP16|F16|F32)(?:[._-][A-Z0-9]+)*$", with: "", options: .regularExpression)
            .replacingOccurrences(of: "-", with: " "))
        return VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            if !compact, state.prefs.enableCalendarWing, let meeting = state.calendar.imminentMeeting {
                homeMeetingBanner(meeting)
            }
            quickChatHeader(compact: compact, model: model, session: session)

            if let session, !session.messages.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(session.messages.suffix(4)) { message in
                            if message.role == .assistant && !message.text.isEmpty {
                                VStack(alignment: .leading, spacing: 3) {
                                    if !message.toolEvents.isEmpty {
                                        ChatToolEventsView(events: message.toolEvents, tint: accent, isCompact: true)
                                    }
                                    ChatMarkdownView(
                                        text: message.text,
                                        isChatStyle: session.persona == .assistant,
                                        isCompact: true,
                                        tint: accent
                                    )
                                    .padding(session.persona.isCoderFamily ? 6 : 0)
                                    .background(
                                        session.persona.isCoderFamily
                                            ? Color.white.opacity(0.055)
                                            : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 8)
                                    )
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Text(message.text.isEmpty ? "Thinking…" : message.text)
                                    .font(.system(size: compact ? 10.5 : 11))
                                    .foregroundStyle(message.role == .error ? .red : message.role == .user ? accent : .white.opacity(0.9))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
                            }
                        }
                    }
                }
            } else {
                Text(compact ? "Quick conversation with \(state.prefs.buddyName)" : "A fresh conversation, whenever you need one.")
                    .font(.system(size: compact ? 10.5 : 11))
                    .foregroundStyle(.white.opacity(0.48))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
            }

            if let att = quickAttachment {
                quickAttachmentChip(att)
            }

            if let status = session?.loadingStatus { ModelLoadingBar(status: status, color: accent) }
            if let pending = state.aiChat.pendingShellConfirmation, pending.sessionID == quickSessionID {
                ChatShellConfirmationView(
                    prompt: pending.prompt,
                    onAllow: { state.aiChat.resolveShellConfirmation(true) },
                    onCancel: { state.aiChat.resolveShellConfirmation(false) }
                )
            }

            quickChatInputRow(compact: compact, isSending: session?.isSending == true)
        }
        .padding(compact ? 10 : 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.opacity(quickDropTargeted ? 0.12 : 0.07), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(
                    quickDropTargeted ? accent : Color.clear,
                    style: StrokeStyle(lineWidth: 1.5, dash: [5, 3])
                )
        )
        .overlay {
            if quickDropTargeted {
                Label("Drop to ask \(state.prefs.buddyName)", systemImage: "paperclip.badge.ellipsis")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.84), in: Capsule())
                    .overlay(Capsule().stroke(accent.opacity(0.8), lineWidth: 1))
                    .foregroundStyle(.white)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: BuddyAttachmentLoader.acceptedDropTypes, isTargeted: $quickDropTargeted) { providers in
            BuddyAttachmentLoader.handleDrop(providers: providers) { attachment in
                quickAttachment = attachment
                quickFocused = true
                state.onRequestKeyFocus?()
            }
        }
    }

    private func homeMeetingBanner(_ meeting: UpcomingMeeting) -> some View {
        HStack(spacing: 6) {
            Circle().fill(meeting.calendarColor).frame(width: 6, height: 6)
            Text(meeting.wingCountdown())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(meeting.isHappeningNow() ? .green : meeting.calendarColor)
            Text(meeting.title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button { state.audio.toggleMicMute() } label: {
                Image(systemName: state.audio.isMicMuted ? "mic.slash.fill" : "mic.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(state.audio.isMicMuted ? .red : .white.opacity(0.75))
            }
            .buttonStyle(.plain)
            .help(state.audio.isMicMuted ? "Mic muted" : "Mute mic before joining")
            Button { withAnimation { state.showMirror = true } } label: {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.green)
            }
            .buttonStyle(.plain)
            .help("Camera mirror check")
            if meeting.joinURL != nil {
                Button { state.calendar.join(meeting) } label: {
                    Text("Join")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color.green, in: Capsule())
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4.5)
        .background(meeting.calendarColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(meeting.calendarColor.opacity(0.35), lineWidth: 0.7))
    }

    private func quickChatHeader(compact: Bool, model: String, session: ChatSession?) -> some View {
        HStack(spacing: 5) {
            BuddyPetView(
                kind: state.prefs.buddyPetKind,
                accessory: state.prefs.buddyAccessory,
                color: petColor,
                mood: liveBuddyMood,
                customStyle: state.prefs.activeCustomStyle,
                size: compact ? 22 : 28,
                interactive: false
            )
            Text(compact ? state.prefs.buddyName : "\(state.prefs.buddyName) (\(model))")
                .font(.system(size: compact ? 11.5 : 12, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
                .help("\(state.prefs.buddyName) (\(model))")
            Spacer(minLength: 0)
            if let id = quickSessionID {
                Button { state.aiChat.selectChat(id); state.openBuddyWindow() } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: compact ? 10.5 : 11.5))
                }
                .help("Continue in Buddy window")
            }
            Button {
                quickSessionID = nil; quickDraft = ""; quickAttachment = nil; quickFocused = false
                quickCompletionOptions = []; quickSelectedIndex = nil
            } label: {
                Image(systemName: session == nil ? "plus.bubble" : "xmark")
                    .font(.system(size: compact ? 10.5 : 11.5))
            }
            .help(session == nil ? "New quick conversation" : "Close quick conversation")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(0.9))
    }

    private func quickAttachmentChip(_ att: ChatAttachment) -> some View {
        HStack(spacing: 5) {
            Image(systemName: att.imagePNG != nil ? "photo.fill" : "doc.text.fill")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(accent)
            Text(att.name)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            Button { quickAttachment = nil } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(accent.opacity(0.16), in: Capsule())
    }

    private func quickChatInputRow(compact: Bool, isSending: Bool) -> some View {
        let isVoiceListening = (state.voice.phase == .listening)
        let sendDisabled = quickDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && quickAttachment == nil
        return HStack(spacing: 5) {
            Button {
                state.voice.toggleManualListening()
            } label: {
                Image(systemName: isVoiceListening ? "waveform.circle.fill" : "mic.fill")
                    .font(.system(size: compact ? 11 : 12, weight: .semibold))
                    .foregroundStyle(isVoiceListening ? .red : .white.opacity(0.62))
            }
            .help(isVoiceListening ? "Stop voice input & send" : "Talk to Buddy (or hold F5 Mic key)")

            CommandInputField(
                text: $quickDraft,
                placeholder: compact ? "Ask \(state.prefs.buddyName)…" : "Ask or drop anything…",
                fontSize: compact ? 11 : 12,
                isFocused: $quickFocused,
                onSubmit: { sendQuickChat() },
                onCompletionChange: { options, selected in
                    quickCompletionOptions = options
                    quickSelectedIndex = selected
                },
                onFocusChange: { focused in
                    state.isTypingFieldActive = focused
                    if focused { state.onRequestKeyFocus?() }
                }
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                if !quickCompletionOptions.isEmpty {
                    InlineSlashCompletionView(
                        options: quickCompletionOptions,
                        selectedIndex: quickSelectedIndex,
                        fontSize: compact ? 11 : 12,
                        accent: accent
                    )
                    .padding(.leading, commandInputTextWidth(quickDraft, fontSize: compact ? 11 : 12) + 2)
                }
            }
            .clipped()
            if isSending {
                Button { state.aiChat.cancel(sessionID: quickSessionID) } label: { Image(systemName: "stop.circle.fill") }
            } else {
                Button { sendQuickChat() } label: { Image(systemName: "arrow.up.circle.fill") }
                    .disabled(sendDisabled)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(accent)
        .padding(.horizontal, compact ? 8 : 10)
        .padding(.vertical, compact ? 5.5 : 7)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
    private func sendQuickChat() {
        let prompt = quickDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty || quickAttachment != nil else { return }
        if prompt.hasPrefix("/") {
            if quickSessionID == nil { quickSessionID = state.aiChat.newChat() }
            guard let id = quickSessionID, state.aiChat.session(withID: id)?.isSending != true else { return }
            let attachment = quickAttachment
            quickDraft = ""
            quickCompletionOptions = []
            quickSelectedIndex = nil
            Task { @MainActor in
                let outcome = await state.aiChat.runSlashCommand(prompt, using: state.prefs, in: id)
                switch outcome {
                case .notACommand:
                    if let attachment {
                        state.aiChat.attach(attachment, to: id)
                        quickAttachment = nil
                    }
                    state.aiChat.send(prompt: prompt, using: state.prefs, in: id)
                case .handled:
                    break
                case .newSession(let newID):
                    quickSessionID = newID
                }
            }
            return
        }
        if quickSessionID == nil { quickSessionID = state.aiChat.newChat() }
        guard let id = quickSessionID, state.aiChat.session(withID: id)?.isSending != true else { return }
        if let att = quickAttachment {
            state.aiChat.attach(att, to: id)
            quickAttachment = nil
        }
        state.aiChat.send(prompt: prompt, using: state.prefs, in: id)
        quickDraft = ""
    }

    private func artworkBadge(size: CGFloat) -> some View {
        MediaArtworkView(audio: state.audio, size: size)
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

    private var audioArtworkSize: CGFloat {
        state.prefs.audioArtworkSize.side
    }

    private var rightColumnWidth: CGFloat {
        switch state.prefs.widthPreset {
        case .compact: return 168
        case .standard: return 188
        case .wide: return 208
        }
    }

    var body: some View {
        let audioTint = state.prefs.audioUseArtworkTint ? (state.audio.artworkAccentColor ?? accent) : accent
        HStack(spacing: 10) {
            // Left: Now Playing Card — Large album cover top-left, title & artist on right, timeline bottom-left, controls bottom-right
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 14) {
                    if state.prefs.audioShowArtwork {
                        MediaArtworkView(audio: state.audio, size: audioArtworkSize)
                            .shadow(color: audioTint.opacity(0.38), radius: 12, y: 3)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            if state.audio.track.app != .none {
                                Text(state.audio.track.isYouTube ? "YouTube" : state.audio.track.app.rawValue)
                                    .font(.system(size: 9, weight: .semibold))
                                    .padding(.horizontal, 6.5)
                                    .padding(.vertical, 2)
                                    .background(audioTint.opacity(0.24), in: Capsule())
                                    .foregroundStyle(audioTint)
                            }
                            if state.audio.track.isPlaying && state.prefs.audioShowEqualizer {
                                BuddyEqualizer(
                                    isPlaying: true,
                                    color: audioTint,
                                    audio: state.audio
                                )
                                .frame(width: 18)
                            }
                        }
                        Text(state.audio.track.title)
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(state.audio.track.artist)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Spacer(minLength: 0)

                // Bottom row: Timeline on the left, Playback controls to the right of it
                HStack(alignment: .center, spacing: 12) {
                    if state.prefs.audioShowTimeline, state.audio.track.duration > 1 {
                        VStack(spacing: 2) {
                            Slider(
                                value: Binding(
                                    get: { state.audio.track.position },
                                    set: { state.audio.seek(to: $0) }
                                ),
                                in: 0...max(state.audio.track.duration, 1)
                            )
                            .controlSize(.mini)
                            .tint(audioTint)

                            HStack {
                                Text(formatSec(state.audio.track.position))
                                Spacer()
                                Text(formatSec(state.audio.track.duration))
                            }
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.48))
                        }
                        .frame(maxWidth: .infinity)
                    } else if state.prefs.audioShowTimeline {
                        // Subtle live bar for streams/browser audio without duration
                        VStack(alignment: .leading, spacing: 3) {
                            Capsule()
                                .fill(state.audio.track.isPlaying ? audioTint.opacity(0.50) : Color.white.opacity(0.14))
                                .frame(height: 3.5)
                            Text(state.audio.track.isPlaying ? "Live playback" : "Idle")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                        .frame(maxWidth: .infinity)
                    }

                    if !state.prefs.audioShowTimeline && state.prefs.audioShowPlaybackControls {
                        Spacer(minLength: 0)
                    }
                    if state.prefs.audioShowPlaybackControls {
                        HStack(spacing: 12) {
                            Button { state.audio.previousTrack() } label: {
                                Image(systemName: "backward.fill").font(.system(size: 13.5))
                            }
                            .buttonStyle(.plain)

                            Button { state.audio.togglePlayPause() } label: {
                                Image(systemName: state.audio.track.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 27))
                                    .foregroundStyle(audioTint)
                            }
                            .buttonStyle(.plain)

                            Button { state.audio.nextTrack() } label: {
                                Image(systemName: "forward.fill").font(.system(size: 13.5))
                            }
                            .buttonStyle(.plain)
                        }
                        .foregroundStyle(.white)
                        .fixedSize()
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.07))
                    if state.prefs.audioUseArtworkTint, state.audio.artworkAccentColor != nil {
                        RadialGradient(
                            colors: [audioTint.opacity(0.24), .clear],
                            center: .topLeading,
                            startRadius: 10,
                            endRadius: 210
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
            )

            // Right: Output Switcher + Input Mic Switcher + Volume + Mute/Mic
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Audio I/O", systemImage: state.audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                    Spacer()
                    Text(state.audio.isMuted ? "Muted" : "\(Int(state.audio.systemVolume))%")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(state.audio.isMuted ? .red : audioTint)
                }

                // Output Device Switcher
                if state.prefs.audioShowOutputSwitcher {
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
                                .font(.system(size: 9.5))
                                .foregroundStyle(audioTint)
                            Text(activeDeviceName)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.9))
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 8))
                                .foregroundStyle(.white.opacity(0.5))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4.5)
                        .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
                    }
                    .menuStyle(.borderlessButton)
                    .help("Output device")
                }

                // Input Mic Device Switcher
                if state.prefs.audioShowInputSwitcher {
                    let activeInputName = state.audio.inputDevices.first(where: \.isDefault)?.name ?? "Default Mic"
                    Menu {
                        ForEach(state.audio.inputDevices) { dev in
                            Button {
                                state.audio.selectInputDevice(dev)
                            } label: {
                                Label(dev.name, systemImage: dev.isDefault ? "checkmark.circle.fill" : "mic.fill")
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: state.audio.isMicMuted ? "mic.slash.fill" : "mic.fill")
                                .font(.system(size: 9.5))
                                .foregroundStyle(state.audio.isMicMuted ? .red : .pink)
                            Text(activeInputName)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.86))
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 8))
                                .foregroundStyle(.white.opacity(0.5))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4.5)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                    }
                    .menuStyle(.borderlessButton)
                    .help("Input microphone device")
                }

                if state.prefs.audioShowVolumeSlider {
                    Slider(
                        value: Binding(
                            get: { state.audio.systemVolume },
                            set: { state.audio.setVolume($0) }
                        ),
                        in: 0...100
                    )
                    .controlSize(.small)
                    .tint(audioTint)
                }

                Spacer(minLength: 0)

                if state.prefs.audioShowMuteButtons {
                    HStack(spacing: 6) {
                        Button { state.audio.toggleMute() } label: {
                            Label(state.audio.isMuted ? "Unmute" : "Mute", systemImage: state.audio.isMuted ? "speaker.wave.1.fill" : "speaker.slash.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(state.audio.isMuted ? Color.red.opacity(0.24) : Color.white.opacity(0.10), in: Capsule())
                                .foregroundStyle(state.audio.isMuted ? .red : .white)
                        }
                        .buttonStyle(.plain)

                        Button { state.audio.toggleMicMute() } label: {
                            Image(systemName: state.audio.isMicMuted ? "mic.slash.fill" : "mic.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                                .frame(width: 28, height: 22)
                                .background(state.audio.isMicMuted ? Color.red.opacity(0.24) : Color.white.opacity(0.10), in: Capsule())
                                .foregroundStyle(state.audio.isMicMuted ? .red : .white.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                        .help(state.audio.isMicMuted ? "Unmute Microphone" : "Mute Microphone")
                    }
                }
            }
            .padding(10)
            .frame(width: rightColumnWidth)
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
    private var columns: [GridItem] {
        let count = min(max(state.prefs.clipboardColumns, 1), 3)
        return Array(repeating: GridItem(.flexible(), spacing: 8), count: count)
    }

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

                if !state.clipboard.isCaptureEnabled {
                    Text("Paused")
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.22), in: Capsule())
                        .foregroundStyle(.orange)
                        .help("Turn capture on in Customize → Clipboard")
                }

                Button("Clear") { state.clipboard.clearUnpinned() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            }

            let items = state.clipboard.filtered(by: query).filter { entry in
                switch entry.payload {
                case .text: return state.prefs.clipboardShowText
                case .image: return state.prefs.clipboardShowImages
                }
            }
            if items.isEmpty {
                VStack(spacing: 5) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 20))
                        .foregroundStyle(.white.opacity(0.4))
                    Text(emptyMessage(query: query))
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
                                onDelete: { state.clipboard.remove(entry) },
                                compact: state.prefs.clipboardCompactTiles
                            )
                        }
                    }
                    .padding(.vertical, 1)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func emptyMessage(query: String) -> String {
        if !state.clipboard.isCaptureEnabled { return "Clipboard capture is paused. Turn it on in Customize → Clipboard." }
        if !state.prefs.clipboardShowText && !state.prefs.clipboardShowImages { return "Text and image tiles are hidden in Customize → Clipboard." }
        if !query.isEmpty { return "No matching clipboard tiles" }
        return "Copy text or take a screenshot to see tiles here"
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
    let compact: Bool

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
                        .frame(height: compact ? 38 : 52)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            case .text:
                Text(entry.preview)
                    .font(.system(size: 11, design: entry.isCodeLike ? .monospaced : .default))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(compact ? 2 : 3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .padding(compact ? 7 : 9)
        .frame(height: compact ? 72 : 92)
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
        let showCache = state.prefs.filesShowCache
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
            .frame(minWidth: showCache ? leftColumnWidth : 0, maxWidth: showCache ? leftColumnWidth : .infinity)
            .frame(maxHeight: .infinity)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))

            // RIGHT SIDE: In-Memory File Cache
            if showCache {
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
                        if state.prefs.filesShowAirDrop {
                            Button { state.fileCache.shareViaAirDrop(state.fileCache.items) } label: {
                                Image(systemName: "airplayaudio")
                                    .font(.system(size: 10, weight: .semibold))
                                    .frame(width: 22, height: 18)
                                    .background(accent.opacity(0.24), in: Capsule())
                                    .foregroundStyle(accent)
                            }
                            .buttonStyle(.plain)
                            .help("AirDrop all cached files")
                        }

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
                                    onRemove: { state.fileCache.remove(item) },
                                    compact: state.prefs.filesCompactCards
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { showSmartActions = state.prefs.filesDefaultPane == .actions }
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
    let compact: Bool

    @State private var hovered = false

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                Image(nsImage: item.icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: compact ? 26 : 34, height: compact ? 26 : 34)
                    .frame(maxWidth: .infinity)
                    .padding(.top, compact ? 2 : 4)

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
                .lineLimit(compact ? 1 : 2)
                .multilineTextAlignment(.center)
                .frame(width: compact ? 62 : 76)

            Text(item.formattedSize)
                .font(.system(size: 8.5, design: .monospaced))
                .foregroundStyle(accent.opacity(0.9))
        }
        .padding(compact ? 4 : 6)
        .frame(width: compact ? 72 : 88, height: compact ? 78 : 100)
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
    @State private var commandInputFocused = false
    @State private var commandOptions: [SlashCommand] = []
    @State private var commandSelectedIndex: Int?
    @State private var showPetStudio = false
    @State private var onboardingName = ""
    @State private var isDropTargeted = false

    private var accent: Color { state.prefs.accent.color }
    private var petColor: Color {
        state.prefs.activeCustomStyle?.primaryColor ?? state.prefs.buddyPetColor.resolvedColor(accent: accent)
    }
    private var displayName: String {
        let trimmed = state.prefs.buddyName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Buddy" : trimmed
    }
    /// The Buddy page uses the same height as the other pages. Standard leaves ~180pt of
    /// content height, compact ~190pt, wide ~234pt: give the pet whatever the rows leave.
    private var sidebarPetAreaHeight: CGFloat {
        switch state.prefs.widthPreset {
        case .compact: return 92
        case .standard: return 84
        case .wide: return 118
        }
    }

    private var sidebarPetSize: CGFloat {
        switch state.prefs.widthPreset {
        case .compact: return 62
        case .standard: return 60
        case .wide: return 82
        }
    }

    private var liveBuddyMood: BuddyMood {
        state.aiChat.wingMood(voicePhase: state.voice.phase)
    }

    var body: some View {
        HStack(spacing: 10) {
            // LEFT COLUMN: big animated Buddy (style button and name overlaid), then the
            // chat session, mode, provider, and model. Sized to fit the standard page height.
            VStack(spacing: 3) {
                ZStack {
                    BuddyPetView(
                        kind: state.prefs.buddyPetKind,
                        accessory: state.prefs.buddyAccessory,
                        color: petColor,
                        mood: liveBuddyMood,
                        customStyle: state.prefs.activeCustomStyle,
                        size: sidebarPetSize,
                        interactive: true
                    )
                    .offset(y: -6)
                }
                .frame(maxWidth: .infinity)
                .frame(height: sidebarPetAreaHeight)
                .overlay(alignment: .topLeading) {
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                            showPetStudio.toggle()
                        }
                    } label: {
                        Image(systemName: showPetStudio ? "bubble.left.fill" : "paintpalette.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(showPetStudio ? .white : .white.opacity(0.85))
                            .frame(width: 20, height: 20)
                            .background(showPetStudio ? petColor.opacity(0.35) : Color.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(showPetStudio ? "Back to conversation" : "Customize Buddy style")
                }
                .overlay(alignment: .bottom) {
                    Text(displayName)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }

                if state.prefs.hasNamedBuddy {
                    sessionPickerMenu
                    personaPickerMenu
                    ProviderModelSwitchers(state: state, compact: true, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(6)
            .frame(width: state.prefs.widthPreset == .compact ? 130 : 146)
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
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(
                    isDropTargeted ? petColor : Color.clear,
                    style: StrokeStyle(lineWidth: 1.8, dash: [6, 4])
                )
        )
        .overlay {
            if isDropTargeted {
                VStack(spacing: 4) {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(petColor)
                    Text("Drop anything to attach to \(displayName)")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Images · PDFs · Code · Folders · Text · Links")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.86), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(petColor.opacity(0.85), lineWidth: 1))
                .allowsHitTesting(false)
            }
        }
        .onDrop(of: BuddyAttachmentLoader.acceptedDropTypes, isTargeted: $isDropTargeted) { providers in
            BuddyAttachmentLoader.handleDrop(providers: providers) { attachment in
                state.aiChat.attach(attachment)
                if showPetStudio { showPetStudio = false }
                inputFocused = true
                commandInputFocused = true
                state.onRequestKeyFocus?()
            }
        }
        .onAppear {
            guard state.prefs.hasNamedBuddy else { return }
            DiagnosticsLog.append("Buddy tab appeared")
            state.onRequestKeyFocus?()
            let resetToken = state.chatFocusResetRequest
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                guard state.isExpanded, state.chatFocusResetRequest == resetToken else { return }
                if !showPetStudio { commandInputFocused = true }
            }
        }
        .onChange(of: state.chatFocusRequest) { _, _ in
            if showPetStudio { showPetStudio = false }
            commandInputFocused = true
            state.onRequestKeyFocus?()
        }
        .onChange(of: state.chatFocusResetRequest) { _, _ in
            commandInputFocused = false
            state.isTypingFieldActive = false
        }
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

            // Quick 7-pet picker
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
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
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .lineLimit(1)
                                    .foregroundStyle(selected ? .white : .white.opacity(0.7))
                            }
                            .frame(width: 58)
                            .padding(.vertical, 4.5)
                            .background(selected ? petColor.opacity(0.28) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(selected ? petColor : Color.clear, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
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

                // 7 Built-In Animated Companions (clean 2-row grid)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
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
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .lineLimit(1)
                                    .foregroundStyle(selected ? .white : .white.opacity(0.72))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4.5)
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
                                        HStack(spacing: 3) {
                                            BuddyGlyph(name: "custom", color: selected ? .white : .white.opacity(0.78), customStyle: custom).frame(width: 10, height: 10)
                                            Text(custom.name).font(.system(size: 9, weight: .semibold)).lineLimit(1)
                                        }
                                        .foregroundStyle(selected ? .white : .white.opacity(0.78))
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
                    Text("Tip: Tell \(displayName) in a message to design a custom look (e.g. \"Be a neon cyber fox!\")")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.5))
                }

                // Expanded 14-Color Swatch Grid (for preset pets)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Color")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                        ForEach(BuddyPetColor.allCases) { c in
                            let swatch = c.resolvedColor(accent: accent)
                            let selected = (state.prefs.buddyPetColor == c)
                            Button {
                                state.prefs.buddyPetColor = c
                            } label: {
                                Circle()
                                    .fill(swatch)
                                    .frame(width: 16, height: 16)
                                    .overlay(Circle().stroke(.white, lineWidth: selected ? 2 : 0))
                                    .overlay(Circle().stroke(.white.opacity(0.20), lineWidth: 0.6))
                            }
                            .buttonStyle(.plain)
                            .help(c.rawValue)
                        }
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

    @ViewBuilder
    private func chatMessageContent(_ msg: ChatMessage, isChatAssistant: Bool) -> some View {
        if msg.role == .error {
            Text(msg.text)
                .font(.system(size: 11.5))
                .lineSpacing(2)
                .foregroundStyle(.red)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        } else if msg.role == .assistant {
            if msg.text.isEmpty {
                if let status = state.aiChat.activeToolStatus {
                    ChatActiveToolStatusView(kind: state.aiChat.activeToolKind, status: status, tint: petColor)
                } else {
                    Text("…")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(2)
                }
            } else {
                ChatMarkdownView(
                    text: msg.text,
                    isChatStyle: isChatAssistant,
                    tint: petColor
                )
            }
            if !msg.text.isEmpty {
                Button { state.aiChat.copy(msg) } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.42))
                }
                .buttonStyle(.plain)
                .padding(.leading, isChatAssistant ? 6 : 0)
            }
        } else {
            Text(msg.text)
                .font(.system(size: 11.5))
                .lineSpacing(2)
                .foregroundStyle(.white.opacity(0.94))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func submitChatInput() {
        let prompt = state.aiChat.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty || state.aiChat.pendingAttachment != nil else { return }
        if prompt.hasPrefix("/") {
            let sessionID = state.aiChat.activeSessionID
            state.aiChat.draft = ""
            commandOptions = []
            commandSelectedIndex = nil
            Task { @MainActor in
                let outcome = await state.aiChat.runSlashCommand(prompt, using: state.prefs, in: sessionID)
                if case .notACommand = outcome {
                    state.aiChat.draft = prompt
                    state.aiChat.send(using: state.prefs)
                }
            }
            return
        }
        state.aiChat.send(using: state.prefs)
    }

    private var chatScrollTrigger: String {
        let messages = state.aiChat.messages
        let last = messages.last
        let toolCount = messages.reduce(0) { $0 + $1.toolEvents.count }
        return [
            state.isExpanded ? "open" : "closed",
            String(Int(state.currentExpandedHeight.rounded())),
            state.aiChat.activeSessionID.uuidString,
            String(messages.count),
            last?.id.uuidString ?? "none",
            String(last?.text.count ?? 0),
            String(toolCount),
            state.aiChat.activeToolStatus ?? "",
            state.aiChat.loadingStatus ?? "",
            state.aiChat.isSending ? "sending" : "idle"
        ].joined(separator: "|")
    }

    private var sessionPickerMenu: some View {
        Menu {
            ForEach(state.aiChat.sessions) { session in
                Button { state.aiChat.selectChat(session.id) } label: {
                    Label(session.title, systemImage: session.id == state.aiChat.activeSessionID ? "checkmark.bubble" : "bubble.left")
                }
            }
            Divider()
            Button("Delete this conversation", role: .destructive) { state.aiChat.deleteActiveChat() }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "bubble.left.and.bubble.right")
                    .font(.system(size: 9, weight: .semibold))
                Text(state.aiChat.activeSession?.title ?? "New conversation")
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.08), in: Capsule())
        }
        .menuStyle(.borderlessButton)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help("Switch or delete conversations")
    }

    private var personaPickerMenu: some View {
        Menu {
            ForEach(AgentPersona.allCases) { persona in
                Button {
                    state.aiChat.persona = persona
                } label: {
                    Label(persona.rawValue, systemImage: state.aiChat.persona == persona ? "checkmark" : "circle")
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 9, weight: .semibold))
                Text(state.aiChat.persona.rawValue)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(petColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(petColor.opacity(0.16), in: Capsule())
        }
        .menuStyle(.borderlessButton)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help("Assistant mode")
    }

    private var projectFolderControl: some View {
        let folder = state.aiChat.projectFolder ?? ""
        let label = folder.isEmpty ? "Project folder" : URL(fileURLWithPath: folder).lastPathComponent
        return HStack(spacing: 2) {
            Button {
                chooseProjectFolder()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 9, weight: .semibold))
                    Text(label)
                        .font(.system(size: 9.5, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(folder.isEmpty ? "Choose the project folder for this chat" : "Project folder: \(folder)")
            .contextMenu {
                Button("Choose Folder…") { chooseProjectFolder() }
                if !folder.isEmpty {
                    Button("Use Home Folder") { state.aiChat.projectFolder = nil }
                }
            }
            if !folder.isEmpty {
                Button {
                    state.aiChat.projectFolder = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 9))
                        .frame(width: 12, height: 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.48))
                .help("Use home folder instead")
            }
        }
        .foregroundStyle(.white.opacity(0.85))
        .padding(.horizontal, 6)
        .padding(.vertical, 3.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.08), in: Capsule())
    }

    private func chooseProjectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Use Folder"
        panel.message = "Choose the folder where file tools and shell commands start for this chat."
        if let current = state.aiChat.projectFolder {
            panel.directoryURL = URL(fileURLWithPath: current)
        }
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            state.aiChat.projectFolder = url.standardizedFileURL.path
        }
    }

    private var chatActionsPill: some View {
        HStack(spacing: 2) {
            Button {
                state.aiChat.newChat()
                commandOptions = []
                commandSelectedIndex = nil
                state.chatFocusRequest += 1
                state.onRequestKeyFocus?()
            } label: {
                Image(systemName: "plus.bubble")
                    .font(.system(size: 10.5, weight: .semibold))
                    .frame(width: 22, height: 20)
                    .contentShape(Rectangle())
            }
            .help("New conversation")
            Button {
                state.openBuddyWindow()
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 22, height: 20)
                    .contentShape(Rectangle())
            }
            .help("Open Buddy window")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(0.92))
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .background(Color.black.opacity(0.62), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.7))
        .shadow(color: Color.black.opacity(0.3), radius: 5, y: 2)
    }

    private var chatPanel: some View {
        VStack(spacing: 6) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                // Room for the floating action pill when scrolled to the top.
                Color.clear.frame(height: 26)
                if state.aiChat.messages.isEmpty {
                    VStack(spacing: 4) {
                        Text("Hey! I'm \(displayName) — tap me to pet!")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                        Text("Drop any file, PDF, or image · hold Mic key (F5) to talk")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.48))
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    // Lazy: only on-screen messages are built and measured. A plain VStack made
                    // SwiftUI lay out every message of the conversation on every frame of the
                    // open/close and tab animations (~1 s of main-thread work per open).
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(state.aiChat.messages) { msg in
                            let persona = state.aiChat.persona
                            let isChatAssistant = msg.role == .assistant && persona == .assistant
                            HStack(alignment: .top, spacing: 6) {
                                if msg.role == .user { Spacer(minLength: 28) }

                                VStack(alignment: .leading, spacing: 5) {
                                    if let attName = msg.attachmentName {
                                        Label(attName, systemImage: "paperclip")
                                            .font(.system(size: 9.5, weight: .medium))
                                            .foregroundStyle(.white.opacity(0.75))
                                    }
                                    if !msg.toolEvents.isEmpty {
                                        ChatToolEventsView(events: msg.toolEvents, tint: petColor)
                                    }
                                    chatMessageContent(msg, isChatAssistant: isChatAssistant)
                                }
                                .padding(.horizontal, isChatAssistant ? 0 : 10)
                                .padding(.vertical, isChatAssistant ? 0 : 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(
                                            msg.role == .user
                                                ? petColor.opacity(0.28)
                                                : (msg.role == .error
                                                    ? Color.red.opacity(0.14)
                                                    : (isChatAssistant ? Color.clear : Color.white.opacity(0.075)))
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(
                                            msg.role == .assistant && !isChatAssistant ? Color.white.opacity(0.07) : Color.clear,
                                            lineWidth: 0.7
                                        )
                                )
                                .padding(.leading, isChatAssistant ? 4 : 0)
                                .frame(maxWidth: isChatAssistant ? 500 : nil, alignment: .leading)

                                if msg.role != .user { Spacer(minLength: persona.isCoderFamily ? 8 : 20) }
                            }
                            .id(msg.id)
                        }
                    }
                }
                Color.clear
                    .frame(height: 1)
                    .background(ChatScrollBottomAnchor(trigger: chatScrollTrigger))
                }
            }
            .defaultScrollAnchor(.bottom)
            // Messages scroll under the floating pill and fade out at the top edge.
            .mask(
                LinearGradient(
                    stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12), .init(color: .black, location: 1)],
                    startPoint: .top, endPoint: .bottom
                )
            )
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 6) {
                    if state.aiChat.persona.isCoderFamily {
                        projectFolderControl
                            .frame(maxWidth: 150)
                            .background(Color.black.opacity(0.55), in: Capsule())
                    }
                    chatActionsPill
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

            if state.voice.phase != .idle {
                HStack(spacing: 7) {
                    if state.voice.phase == .listening {
                        VoiceLevelBars(level: state.voice.audioLevel, color: petColor)
                            .frame(width: 18, height: 13)
                    } else if state.voice.phase == .transcribing {
                        ProgressView().controlSize(.mini).tint(petColor)
                    } else {
                        Image(systemName: "mic.slash.fill").font(.system(size: 10.5)).foregroundStyle(.orange)
                    }
                    Text({
                        switch state.voice.phase {
                        case .listening:
                            let t = state.voice.liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
                            return t.isEmpty ? "Listening… speak now" : t
                        case .transcribing:
                            return state.voice.liveTranscript.isEmpty ? "Transcribing…" : state.voice.liveTranscript
                        case .error(let msg):
                            return msg
                        case .idle:
                            return ""
                        }
                    }())
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.head)
                    Spacer(minLength: 0)
                    if state.voice.phase == .listening {
                        Button("Send") { state.voice.finishListeningAndSend() }
                            .buttonStyle(.plain)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(petColor)
                    }
                    Button { state.voice.cancelListening() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(petColor.opacity(0.16), in: Capsule())
            }

            if let status = state.aiChat.loadingStatus { ModelLoadingBar(status: status, color: petColor) }
            if let pending = state.aiChat.pendingShellConfirmation, pending.sessionID == state.aiChat.activeSessionID {
                ChatShellConfirmationView(
                    prompt: pending.prompt,
                    onAllow: { state.aiChat.resolveShellConfirmation(true) },
                    onCancel: { state.aiChat.resolveShellConfirmation(false) }
                )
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
                .help("Attach latest cached file or clipboard image/text (or drag any file here)")

                Button {
                    state.voice.toggleManualListening()
                } label: {
                    Image(systemName: state.voice.phase == .listening ? "waveform" : "mic.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(state.voice.phase == .listening ? .white : .white.opacity(0.75))
                        .frame(width: 26, height: 26)
                        .background(state.voice.phase == .listening ? Color.red.opacity(0.85) : Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help(state.voice.phase == .listening ? "Stop listening & send" : "Voice input (or hold MacBook Mic key F5)")

                CommandInputField(
                    text: Binding(
                        get: { state.aiChat.draft },
                        set: { state.aiChat.draft = $0 }
                    ),
                    placeholder: "Ask \(displayName) anything...",
                    fontSize: 12,
                    isFocused: $commandInputFocused,
                    onSubmit: { submitChatInput() },
                    onCompletionChange: { options, selected in
                        commandOptions = options
                        commandSelectedIndex = selected
                    },
                    onFocusChange: { focused in
                        state.isTypingFieldActive = focused
                    }
                )
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.09), in: Capsule())
                .overlay(alignment: .bottomLeading) {
                    if !commandOptions.isEmpty {
                        SlashCommandPopupView(
                            options: commandOptions,
                            selectedIndex: commandSelectedIndex,
                            accent: petColor
                        )
                        .alignmentGuide(.bottom) { dimensions in dimensions[.top] - 6 }
                        .transition(.opacity)
                    }
                }

                Button {
                    if state.aiChat.isSending { state.aiChat.cancel() } else { submitChatInput() }
                } label: {
                    if state.aiChat.isSending {
                        Image(systemName: "stop.circle.fill").font(.system(size: 22)).foregroundStyle(petColor)
                    } else {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(petColor)
                    }
                }
                .buttonStyle(.plain)
                .help(state.aiChat.isSending ? "Stop response" : "Send message")
            }
        }
    }
}

// MARK: - Chat bottom scroll helper

private struct ChatScrollBottomAnchor: NSViewRepresentable {
    let trigger: String

    func makeNSView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.update(trigger: trigger)
        return view
    }

    func updateNSView(_ nsView: ProbeView, context: Context) {
        nsView.update(trigger: trigger)
    }

    final class ProbeView: NSView {
        private var lastTrigger: String?
        private var scheduled = false
        override var isFlipped: Bool { true }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { scrollToBottomSoon() }
        }

        func update(trigger: String) {
            guard trigger != lastTrigger else { return }
            lastTrigger = trigger
            scrollToBottomSoon()
        }

        func scrollToBottomSoon() {
            guard !scheduled else { return }
            scheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.scheduled = false
                self.scrollToBottom()
                // A second pass catches layout changes from text wrapping or new rows.
                DispatchQueue.main.async { [weak self] in self?.scrollToBottom() }
            }
        }

        private func scrollToBottom() {
            guard let scrollView = enclosingScrollView,
                  let document = scrollView.documentView else { return }
            scrollView.layoutSubtreeIfNeeded()
            document.layoutSubtreeIfNeeded()
            let clip = scrollView.contentView
            let maxY = max(0, document.bounds.height - clip.bounds.height)
            let target = NSPoint(x: clip.bounds.origin.x, y: document.isFlipped ? maxY : 0)
            clip.scroll(to: target)
            scrollView.reflectScrolledClipView(clip)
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
                .font(.system(size: state.prefs.moreScratchFontSize, design: state.prefs.moreScratchMonospaced ? .monospaced : .default))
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
                        ForEach(state.prefs.moreTimerPresets, id: \.self) { m in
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
        .onAppear {
            if state.prefs.moreShowMirrorOnOpen { state.showMirror = true }
        }
    }
}
