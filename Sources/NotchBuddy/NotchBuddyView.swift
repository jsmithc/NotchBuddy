import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct NotchShape: Shape {
    var topEarRadius: CGFloat
    var bottomCornerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topEarRadius, bottomCornerRadius) }
        set {
            topEarRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let ear = min(topEarRadius, rect.width / 6, rect.height / 2)
        let bottom = min(bottomCornerRadius, (rect.width - 2 * ear) / 2, rect.height - ear)

        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
            control: CGPoint(x: rect.minX + ear, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bottom))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + ear + bottom, y: rect.maxY),
            control: CGPoint(x: rect.minX + ear, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - ear - bottom, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bottom),
            control: CGPoint(x: rect.maxX - ear, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - ear, y: rect.minY)
        )
        path.closeSubpath()
        return path
    }
}

struct NotchBuddyView: View {
    let state: BuddyState
    let geometry: NotchGeometry

    private var accent: Color { state.prefs.accent.color }
    private var audioTint: Color { state.audio.artworkAccentColor ?? accent }
    private var petColor: Color {
        state.prefs.activeCustomStyle?.primaryColor ?? state.prefs.buddyPetColor.resolvedColor(accent: accent)
    }
    private var buddyWingMood: BuddyMood {
        state.aiChat.wingMood(voicePhase: state.voice.phase)
    }
    private var isBuddyActiveInWing: Bool {
        state.voice.phase.isActive
            || state.aiChat.anySending
            || state.aiChat.recentHappyBurst
            || state.aiChat.recentCompletionLabel != nil
    }
    private var wingMeeting: UpcomingMeeting? {
        guard state.prefs.enableCalendarWing else { return nil }
        return state.calendar.imminentMeeting
    }

    private var hasHUD: Bool {
        state.prefs.enableHUDs && state.hud.activeHUD != nil
    }

    private var showDropDownSelection: Bool {
        !state.isExpanded && state.selectionActions.isPresented
    }

    private var showDropDownVoice: Bool {
        !state.isExpanded && !showDropDownSelection && state.voice.phase != .idle
    }

    private var showDropDownMeeting: Bool {
        !state.isExpanded && !showDropDownSelection && !showDropDownVoice
            && state.calendar.showPreflightPill
            && (state.calendar.imminentMeeting != nil || state.calendar.nextTodayMeeting != nil)
    }

    private var showDropDownPill: Bool {
        !state.isExpanded && !showDropDownSelection && !showDropDownVoice && !showDropDownMeeting
            && state.pills.activePill != nil
    }

    private var showDropDownHUD: Bool {
        hasHUD && !state.isExpanded && !showDropDownSelection && !showDropDownVoice && !showDropDownMeeting && !showDropDownPill
    }

    private enum LeftWingItem: Hashable {
        case caffeine
        case micMuted
        case buddy
        case equalizer
        case fileCache
        case telemetry

        var width: CGFloat {
            switch self {
            case .caffeine: return 24
            case .micMuted: return 16
            case .buddy: return 24
            case .equalizer: return 18
            case .fileCache: return 28
            case .telemetry: return 28
            }
        }
    }

    private var leftWingItems: [LeftWingItem] {
        var items: [LeftWingItem] = []
        // Mic muted via NotchBuddy ALWAYS shows in the left wing so the user never forgets they're muted
        if state.audio.isMicMuted {
            items.append(.micMuted)
        }
        guard state.prefs.showWings else {
            if isBuddyActiveInWing && state.prefs.showBuddyInLeftWing { items.append(.buddy) }
            return items
        }
        if state.isCaffeineActive {
            items.append(.caffeine)
        }
        if isBuddyActiveInWing && state.prefs.showBuddyInLeftWing {
            items.append(.buddy)
        }
        // Compose secondary activity indicator side-by-side when active
        if state.audio.track.isPlaying {
            items.append(.equalizer)
        } else if !state.fileCache.items.isEmpty {
            items.append(.fileCache)
        } else if state.prefs.showTelemetry {
            items.append(.telemetry)
        }
        return items
    }

    private var rightWingProgress: AIChatController.WingProgressSnapshot? {
        state.aiChat.liveWingProgress
    }

    private var wingMetrics: WingMetrics {
        let items = leftWingItems
        let spacing: CGFloat = 6
        let left: CGFloat = items.isEmpty
            ? 0
            : items.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(0, items.count - 1))
        let right: CGFloat = {
            if state.voice.phase.isActive { return 86 }
            if rightWingProgress != nil { return 84 }
            guard state.prefs.showWings else { return 0 }
            if wingMeeting != nil { return 96 }
            if state.audio.track.isPlaying { return 24 }
            if state.timer.isRunning { return 42 }
            if state.prefs.showTelemetry { return 36 }
            return 0
        }()
        return WingMetrics(notchWidth: geometry.notchWidth, leftContent: left, rightContent: right)
    }
    private var hasWingActivity: Bool { wingMetrics.leftContent > 0 || wingMetrics.rightContent > 0 }
    private var collapsedWidth: CGFloat {
        if showDropDownSelection { return 464 }
        if showDropDownVoice { return max(geometry.notchWidth + 132, 336) }
        if showDropDownMeeting { return 424 }
        if showDropDownPill {
            let interactive = state.pills.activePill?.isInteractive == true
            return interactive ? 424 : max(geometry.notchWidth + 112, 316)
        }
        if showDropDownHUD { return max(geometry.notchWidth + 64, 268) }
        return wingMetrics.width
    }

    private var currentWidth: CGFloat {
        state.isExpanded ? state.prefs.widthPreset.width : collapsedWidth
    }

    private var currentHeight: CGFloat {
        if state.isExpanded { return state.currentExpandedHeight }
        if showDropDownSelection { return geometry.notchHeight + 174 }
        if showDropDownVoice { return geometry.notchHeight + 42 }
        if showDropDownMeeting { return geometry.notchHeight + 60 }
        if showDropDownPill {
            let interactive = state.pills.activePill?.isInteractive == true
            return geometry.notchHeight + (interactive ? 50 : 42)
        }
        if showDropDownHUD { return geometry.notchHeight + 36 }
        return geometry.notchHeight
    }

    var body: some View {
        let hasDropDown = showDropDownSelection || showDropDownHUD || showDropDownVoice || showDropDownMeeting || showDropDownPill
        let topEar: CGFloat = state.isExpanded ? 15 : (hasDropDown ? 12 : 9)
        let bottomRadius: CGFloat = state.isExpanded ? 26 : (showDropDownSelection ? 22 : (hasDropDown ? 17 : 11))

        ZStack(alignment: .top) {
            Color.clear

            // Base shape strictly sized to (currentWidth, currentHeight) so hidden expanded content NEVER inflates or clips HUD/wings!
            Color.clear
                .frame(width: currentWidth, height: currentHeight)
                .background(
                    NotchShape(topEarRadius: topEar, bottomCornerRadius: bottomRadius)
                        .fill(Color.black)
                        .shadow(
                            color: .black.opacity(state.isExpanded ? 0.55 : (hasDropDown ? 0.48 : 0.0)),
                            radius: state.isExpanded ? 20 : (hasDropDown ? 14 : 0),
                            x: 0,
                            y: state.isExpanded ? 10 : (hasDropDown ? 6 : 0)
                        )
                )
                .overlay(alignment: .top) {
                    // 1. Collapsed interactive dynamic wings (strictly framed to currentWidth x notchHeight)
                    if !state.isExpanded && !hasDropDown {
                        collapsedWings.frame(width: currentWidth, height: geometry.notchHeight)
                    }
                }
                .overlay(alignment: .top) {
                    // 2. Selection Quick Actions card (`⌥⇧B`)
                    if showDropDownSelection {
                        SelectionQuickActionsDropDownView(state: state, notchHeight: geometry.notchHeight)
                            .frame(width: currentWidth, height: currentHeight)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .overlay(alignment: .top) {
                    // 3. Slim Drop-Down Voice Push-to-Talk Transcript Pill directly below the physical notch
                    if showDropDownVoice {
                        dropDownVoiceView
                            .frame(width: currentWidth, height: currentHeight)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .overlay(alignment: .top) {
                    // 4. Calendar Meeting Pre-Flight Pill (Join + Mic Check + Mirror)
                    if showDropDownMeeting, let meeting = state.calendar.imminentMeeting ?? state.calendar.nextTodayMeeting {
                        MeetingPreflightDropDownView(state: state, meeting: meeting, notchHeight: geometry.notchHeight)
                            .frame(width: currentWidth, height: currentHeight)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .overlay(alignment: .top) {
                    // 5. Dynamic Hardware, Downloads Tray, & `notchbuddy://notify` Pill
                    if showDropDownPill, let pill = state.pills.activePill {
                        NotchDynamicPillView(state: state, pill: pill, notchHeight: geometry.notchHeight)
                            .frame(width: currentWidth, height: currentHeight)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .overlay(alignment: .top) {
                    // 6. Slim Drop-Down Volume / Brightness HUD directly below the physical notch
                    if let hud = state.hud.activeHUD, showDropDownHUD {
                        dropDownHUDView(hud)
                            .frame(width: currentWidth, height: currentHeight)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .overlay(alignment: .top) {
                    // 7. Full Expanded NotchBuddy Workspace
                    if state.isExpanded {
                        // Hosted separately: the notch outline springs open and closed around it,
                        // and in a shared hosting view SwiftUI re-measured the whole workspace
                        // (menus, chat, text) on every frame of that spring, which dropped frames.
                        IsolatedLayoutHost(content: AnyView(
                            expandedWorkspace
                                .animation(.spring(response: 0.28, dampingFraction: 0.86), value: state.selectedTab)
                                .animation(.spring(response: 0.28, dampingFraction: 0.86), value: state.showMirror)
                                .preferredColorScheme(.dark)
                        ))
                            .frame(width: state.prefs.widthPreset.width, height: state.currentExpandedHeight)
                            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                    }
                }
                .overlay(
                    NotchShape(topEarRadius: topEar, bottomCornerRadius: bottomRadius)
                        .stroke(
                            state.isDragTargeted
                                ? accent
                                : (showDropDownVoice || showDropDownSelection
                                    ? petColor.opacity(0.45)
                                    : Color.white.opacity(state.isExpanded ? 0.13 : (hasDropDown ? 0.15 : 0.0))),
                            lineWidth: state.isDragTargeted ? 1.8 : ((showDropDownVoice || showDropDownSelection) ? 1.0 : 0.75)
                        )
                )
                .clipShape(NotchShape(topEarRadius: topEar, bottomCornerRadius: bottomRadius))
                .contentShape(Rectangle())
                .onDrop(of: BuddyAttachmentLoader.acceptedDropTypes, isTargeted: Binding(
                    get: { state.isDragTargeted },
                    set: { targeted in
                        state.isDragTargeted = targeted
                        if targeted && !state.isExpanded {
                            let optionHeld = NSEvent.modifierFlags.contains(.option)
                            state.expand(tab: optionHeld ? .buddy : .files)
                        }
                    }
                )) { providers in
                    handleNotchDrop(providers: providers)
                }
                .offset(x: state.isExpanded || hasDropDown ? 0 : wingMetrics.offset)
                .opacity((state.isHiddenForFullscreen && !state.isExpanded && !hasDropDown) ? 0 : 1)
                .animation(.spring(response: 0.34, dampingFraction: 0.85), value: state.isExpanded)
                .animation(.spring(response: 0.28, dampingFraction: 0.86), value: state.selectedTab)
                .animation(.spring(response: 0.28, dampingFraction: 0.86), value: state.showMirror)
                .animation(.spring(response: 0.26, dampingFraction: 0.82), value: showDropDownHUD)
                .animation(.spring(response: 0.26, dampingFraction: 0.82), value: showDropDownVoice)
                .animation(.spring(response: 0.26, dampingFraction: 0.82), value: showDropDownPill)
                .animation(.spring(response: 0.26, dampingFraction: 0.82), value: showDropDownMeeting)
                .animation(.spring(response: 0.26, dampingFraction: 0.82), value: showDropDownSelection)
                .animation(.spring(response: 0.30, dampingFraction: 0.84), value: wingMetrics.left)
                .animation(.spring(response: 0.30, dampingFraction: 0.84), value: wingMetrics.right)
                .animation(.spring(response: 0.30, dampingFraction: 0.84), value: state.prefs.widthPreset)
                .animation(.easeInOut(duration: 0.2), value: state.isHiddenForFullscreen)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
        .environment(\.buddyPetOverlayHidden, state.isHiddenForFullscreen && !state.isExpanded)
    }

    private var dropDownVoiceView: some View {
        let isError: Bool = {
            if case .error = state.voice.phase { return true }
            return false
        }()
        let tint: Color = isError ? .orange : petColor
        let displayText: String = {
            switch state.voice.phase {
            case .listening:
                let t = state.voice.liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
                return t.isEmpty ? "Listening… release Mic key to send" : t
            case .transcribing:
                let t = state.voice.liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
                return t.isEmpty ? "Transcribing…" : t
            case .error(let msg):
                return msg
            case .idle:
                return ""
            }
        }()

        return VStack(spacing: 0) {
            Color.clear.frame(height: geometry.notchHeight)

            HStack(spacing: 8) {
                BuddyPetView(
                    kind: state.prefs.buddyPetKind,
                    accessory: state.prefs.buddyAccessory,
                    color: petColor,
                    mood: state.voice.phase == .listening ? .listening : .thinking,
                    customStyle: state.prefs.activeCustomStyle,
                    size: 24,
                    interactive: false
                )
                .frame(width: 24, height: 24)

                if state.voice.phase == .listening {
                    VoiceLevelBars(level: state.voice.audioLevel, color: tint)
                        .frame(width: 20, height: 15)
                } else if state.voice.phase == .transcribing {
                    Image(systemName: "waveform.badge.magnifyingglass")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: 18)
                } else {
                    Image(systemName: "mic.slash.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.orange)
                        .frame(width: 18)
                }

                Text(displayText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isError ? .orange : .white.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.head)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 24)
            .frame(height: 42)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func dropDownHUDView(_ hud: SystemHUDKind) -> some View {
        let tint = hudTint(hud)
        return VStack(spacing: 0) {
            // Seamless black top matching physical camera notch
            Color.clear
                .frame(height: geometry.notchHeight)

            // Slim animated bar + icon + value directly below the notch (12pt ear + 14pt margin = 26pt horizontal)
            HStack(spacing: 10) {
                Image(systemName: hud.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 18)
                    .contentTransition(.symbolEffect(.replace))

                GeometryReader { geo in
                    let fillWidth = max(0, geo.size.width * min(max(hud.fraction, 0), 1))
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.16))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [tint, tint.opacity(0.82)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: fillWidth)
                            .shadow(color: tint.opacity(0.50), radius: 3, x: 0, y: 0)
                            .animation(.spring(response: 0.16, dampingFraction: 0.85), value: hud.fraction)
                    }
                }
                .frame(height: 5)

                Text(hud.label)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.90))
                    .frame(width: 34, alignment: .trailing)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 26)
            .frame(height: 36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var collapsedWings: some View {
        HStack(spacing: 0) {
            Group {
                if wingMetrics.leftContent > 0 {
                    HStack(spacing: 6) {
                        ForEach(leftWingItems, id: \.self) { item in
                            switch item {
                            case .caffeine:
                                Button { state.toggleCaffeine() } label: {
                                    CoffeeWingIcon(animate: !state.isExpanded)
                                        .frame(width: 24, height: 22)
                                }
                                .buttonStyle(.plain)
                                .help("Keep Awake is on (click to turn off)")
                            case .micMuted:
                                Button { state.audio.toggleMicMute() } label: {
                                    Image(systemName: "mic.slash.fill")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(.red)
                                        .frame(width: 16, height: 20)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Microphone muted")
                                .help("Microphone muted (click to unmute)")
                            case .buddy:
                                Button { state.expand(tab: .buddy) } label: {
                                    BuddyPetView(
                                        kind: state.prefs.buddyPetKind,
                                        accessory: state.prefs.buddyAccessory,
                                        color: petColor,
                                        mood: buddyWingMood,
                                        customStyle: state.prefs.activeCustomStyle,
                                        size: 24,
                                        interactive: false
                                    )
                                    .frame(width: 24, height: 24)
                                }
                                .buttonStyle(.plain)
                                .help("Click to open \(state.prefs.buddyName)")
                            case .equalizer:
                                Button { state.audio.togglePlayPause() } label: {
                                    BuddyEqualizer(
                                        isPlaying: true,
                                        color: audioTint,
                                        audio: state.audio
                                    )
                                    .frame(width: 18)
                                }
                                .buttonStyle(.plain)
                                .help("Click to pause/play audio")
                            case .fileCache:
                                Button { state.expand(tab: .files) } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: "folder.fill").font(.system(size: 10)).foregroundStyle(accent)
                                        Text("\(state.fileCache.items.count)").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                                    }
                                    .frame(width: 28)
                                }
                                .buttonStyle(.plain)
                                .help("Open File Cache")
                            case .telemetry:
                                MiniTelemetryBars(stats: state.telemetry.stats)
                                    .frame(width: 28)
                            }
                        }
                    }
                    .frame(width: wingMetrics.leftContent)
                    .padding(.leading, 21).padding(.trailing, 12)
                } else { Color.clear.frame(width: 12) }
            }
            Color.clear.frame(width: geometry.notchWidth)
            Group {
                if wingMetrics.rightContent > 0 {
                    HStack(spacing: 4) {
                        if state.voice.phase == .listening {
                            HStack(spacing: 5) {
                                VoiceLevelBars(level: state.voice.audioLevel, color: petColor)
                                    .frame(width: 16, height: 12)
                                Text("Listening")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(petColor)
                                    .lineLimit(1)
                            }
                        } else if state.voice.phase == .transcribing {
                            BuddyWingProgressView(
                                progress: AIChatController.WingProgressSnapshot(
                                    label: "Hearing",
                                    icon: "waveform",
                                    isIndeterminate: true,
                                    isStreaming: false,
                                    isDone: false,
                                    isError: false
                                ),
                                color: petColor
                            )
                        } else if let progress = rightWingProgress {
                            Button { state.expand(tab: .buddy) } label: {
                                BuddyWingProgressView(progress: progress, color: petColor)
                            }
                            .buttonStyle(.plain)
                            .help("Open Buddy conversation")
                        } else if let meeting = wingMeeting {
                            Button { state.calendar.togglePreflightPill() } label: {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(meeting.calendarColor)
                                        .frame(width: 6, height: 6)
                                    Text(meeting.wingCountdown())
                                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(meeting.isHappeningNow() ? .green : meeting.calendarColor)
                                    Text(meeting.shortTitle)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.88))
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                            .help("Click for Join, Mic Check & Mirror")
                        } else if state.audio.track.isPlaying {
                            Button { state.audio.togglePlayPause() } label: {
                                MediaArtworkView(audio: state.audio, size: 24)
                            }
                            .buttonStyle(.plain)
                            .help("Click to pause/play")
                        } else if state.timer.isRunning {
                            Button { state.expand(tab: .tools) } label: {
                                Text(state.timer.formattedRemaining).font(.system(size: 10.5, weight: .semibold, design: .monospaced)).foregroundStyle(.orange)
                            }
                            .buttonStyle(.plain)
                        } else if state.prefs.showTelemetry {
                            Text(String(format: "%.0fW", state.telemetry.stats.watts)).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .frame(width: wingMetrics.rightContent)
                    .padding(.leading, 12).padding(.trailing, 21)
                } else { Color.clear.frame(width: 12) }
            }
        }
        .frame(height: geometry.notchHeight)
    }

    private func hudTint(_ hud: SystemHUDKind) -> Color {
        switch hud {
        case .volume(_, let muted): return muted ? .red : accent
        case .brightness: return .yellow
        }
    }

    private var expandedWorkspace: some View {
        let earInset: CGFloat = 15
        let contentMargin: CGFloat = 12
        let sidePadding = earInset + contentMargin // 27pt -> exact 12pt visible margin inside NotchShape walls

        return VStack(spacing: 10) {
            // Top Header Row: Left & Right wings strictly flanking the physical camera notch
            HStack(spacing: 0) {
                // LEFT WING: Workspace Tab Buttons
                HStack(spacing: 2) {
                    ForEach(state.prefs.visibleMainTabs) { tab in
                        let isSelected = (state.selectedTab == tab)
                        let showLabel = isSelected && state.prefs.widthPreset == .wide
                        Button {
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                                state.selectedTab = tab
                            }
                            if tab == .buddy || tab == .clipboard || tab == .tools {
                                state.onRequestKeyFocus?()
                            }
                        } label: {
                            HStack(spacing: 3) {
                                if tab == .buddy {
                                    BuddyGlyph(name: state.prefs.buddyIconName, color: isSelected ? accent : .white.opacity(0.8), customStyle: state.prefs.activeCustomStyle).frame(width: 13, height: 13)
                                } else {
                                    Image(systemName: tab.icon).font(.system(size: 10, weight: .semibold))
                                }
                                if showLabel {
                                    Text(tab.shortTitle)
                                        .font(.system(size: 10, weight: .semibold))
                                        .lineLimit(1)
                                }
                                if tab == .files && !state.fileCache.items.isEmpty {
                                    Text("\(state.fileCache.items.count)")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .padding(.horizontal, 3.5)
                                        .padding(.vertical, 0.5)
                                        .background(accent.opacity(0.9), in: Capsule())
                                        .foregroundStyle(.white)
                                }
                            }
                            .padding(.horizontal, showLabel ? 6.5 : 5)
                            .frame(height: 22)
                            .background(
                                isSelected ? accent.opacity(0.26) : Color.white.opacity(0.06),
                                in: Capsule()
                            )
                            .overlay(
                                Capsule()
                                    .stroke(
                                        isSelected ? accent.opacity(0.6) : Color.clear,
                                        lineWidth: 0.75
                                    )
                            )
                            .foregroundStyle(isSelected ? .white : .white.opacity(0.62))
                        }
                        .buttonStyle(.plain)
                        .help(tab == .buddy ? "Buddy (drop files here to ask Buddy)" : tab == .calendar ? "Calendar & Reminders" : tab.rawValue)
                        .onDrop(of: tab == .buddy ? BuddyAttachmentLoader.acceptedDropTypes : [], isTargeted: Binding(
                            get: { false },
                            set: { targeted in
                                if targeted && tab == .buddy {
                                    withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                                        state.selectedTab = .buddy
                                    }
                                }
                            }
                        )) { providers in
                            guard tab == .buddy else { return false }
                            return BuddyAttachmentLoader.handleDrop(providers: providers) { attachment in
                                state.aiChat.attach(attachment)
                                state.selectedTab = .buddy
                                state.onRequestKeyFocus?()
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // CENTER DEAD-ZONE: Reserved exclusively for the physical MacBook notch
                Color.clear
                    .frame(width: geometry.notchWidth + 12, height: geometry.notchHeight)

                // RIGHT WING: Update badge, compact status, Customize & Pin buttons
                HStack(spacing: 5) {
                    if let release = state.updater.availableRelease {
                        Button {
                            state.settingsSection = .general
                            state.selectedTab = .settings
                        } label: {
                            Label(release.version, systemImage: "arrow.down.circle.fill")
                                .font(.system(size: 9.5, weight: .bold))
                                .padding(.horizontal, 6)
                                .frame(height: 22)
                                .background(Color.green.opacity(0.24), in: Capsule())
                                .foregroundStyle(.green)
                        }
                        .buttonStyle(.plain)
                        .help("Update to v\(release.version)")
                    } else {
                        HStack(spacing: 4) {
                            Text(state.clockText)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1)
                            HStack(spacing: 2) {
                                Image(systemName: state.isPluggedIn ? "bolt.fill" : "battery.75percent")
                                    .font(.system(size: 8.5))
                                    .foregroundStyle(state.isPluggedIn ? .green : .white.opacity(0.6))
                                Text("\(state.batteryPercent)%")
                                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                        }
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            if state.selectedTab == .settings {
                                state.selectedTab = state.prefs.visibleMainTabs.first ?? .audio
                            } else {
                                state.selectedTab = .settings
                                state.onRequestKeyFocus?()
                            }
                        }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(state.selectedTab == .settings ? accent : .white.opacity(0.75))
                            .frame(width: 24, height: 22)
                            .background(
                                state.selectedTab == .settings ? accent.opacity(0.24) : Color.white.opacity(0.08),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Customize NotchBuddy")

                    Button {
                        state.isPinned.toggle()
                    } label: {
                        Image(systemName: state.isPinned ? "pin.fill" : "pin")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(state.isPinned ? .orange : .white.opacity(0.75))
                            .frame(width: 24, height: 22)
                            .background(
                                state.isPinned ? Color.orange.opacity(0.22) : Color.white.opacity(0.08),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                    .help(state.isPinned ? "Unpin Notch" : "Pin Notch Open")
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: geometry.notchHeight)
            .padding(.horizontal, sidePadding)

            // Active Tab Content (exact 12pt uniform margin inside NotchShape left/right/bottom walls)
            Group {
                if state.isCommandPaletteOpen {
                    CommandPaletteView(state: state)
                } else {
                    switch state.selectedTab {
                    case .home:
                        HomeTabView(state: state)
                    case .calendar:
                        CalendarRemindersTabView(state: state)
                    case .audio:
                        AudioTabView(state: state)
                    case .clipboard:
                        ClipboardTabView(state: state)
                    case .files:
                        FilesTabView(state: state)
                    case .buddy:
                        BuddyChatTabView(state: state)
                    case .tools:
                        ToolsTabView(state: state)
                    case .settings:
                        CustomizeTabView(state: state)
                    }
                }
            }
            .padding(.horizontal, sidePadding)
            .padding(.bottom, contentMargin)
        }
    }

    private func handleNotchDrop(providers: [NSItemProvider]) -> Bool {
        // When on Buddy tab (or Option-dropping anywhere on the notch), attach anything directly into Buddy!
        if state.selectedTab == .buddy || NSEvent.modifierFlags.contains(.option) {
            return BuddyAttachmentLoader.handleDrop(providers: providers) { attachment in
                state.aiChat.attach(attachment)
                state.expand(tab: .buddy)
                state.onRequestKeyFocus?()
            }
        }
        return handleFileDrop(providers: providers)
    }

    private func handleFileDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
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
                        state.fileCache.ingestFiles([url])
                    }
                }
            }
        }
        return accepted
    }
}

struct MiniTelemetryBars: View {
    let stats: TelemetrySnapshot

    var body: some View {
        HStack(alignment: .bottom, spacing: 2.5) {
            bar(stats.ramFraction, color: .orange)
            bar(stats.cpuFraction, color: .green)
            bar(min(stats.watts / 96.0, 1.0), color: .red)
        }
        .frame(height: 12)
    }

    private func bar(_ frac: Double, color: Color) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 1)
                .fill(Color.white.opacity(0.18))
                .frame(width: 3.5, height: 12)
            RoundedRectangle(cornerRadius: 1)
                .fill(color)
                .frame(width: 3.5, height: max(2, 12 * min(max(frac, 0), 1)))
        }
    }
}

struct BuddyEqualizer: View {
    let isPlaying: Bool
    let color: Color
    var level: Double = 0
    var hasLiveMeter: Bool = false
    /// When provided, the live level is read here instead of by the caller, so only this
    /// small view is invalidated by the ~13 Hz meter updates (not the whole notch tree).
    var audio: AudioController? = nil

    var body: some View {
        let level = audio?.liveAudioLevel ?? self.level
        let hasLiveMeter = audio?.hasLiveAudioMeter ?? self.hasLiveMeter
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !isPlaying)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4, id: \.self) { idx in
                    let h = barHeight(for: idx, time: t, level: level, hasLiveMeter: hasLiveMeter)
                    Capsule()
                        .fill(color)
                        .frame(width: 2.4, height: h)
                }
            }
            .frame(height: 13, alignment: .bottom)
        }
    }

    private func barHeight(for index: Int, time t: Double, level: Double, hasLiveMeter: Bool) -> CGFloat {
        guard isPlaying else { return 3 }
        let freqs: [Double] = [5.4, 7.6, 6.2, 8.8]
        let phases: [Double] = [0.0, 1.3, 2.5, 3.7]
        let organic = 0.5 + 0.5 * sin(t * freqs[index] + phases[index])
        let energy: Double = hasLiveMeter
            ? min(max(level * 1.15, 0.14), 1.0)
            : (0.48 + 0.34 * sin(t * 2.3 + Double(index) * 0.9))
        let frac = min(max(0.22 + 0.78 * organic * energy, 0.2), 1.0)
        return CGFloat(3.0 + 10.0 * frac)
    }
}

/// Real-time 4-bar voice meter reacting to BuddyVoiceController's normalized microphone RMS level.
struct VoiceLevelBars: View {
    let level: Double
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let clamped = min(max(level, 0.06), 1.0)
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<4, id: \.self) { idx in
                    let wave = 0.65 + 0.35 * sin(t * 9.0 + Double(idx) * 1.45)
                    let weight: Double = [0.68, 1.0, 0.88, 0.62][idx]
                    let frac = min(max(clamped * wave * weight, 0.18), 1.0)
                    Capsule()
                        .fill(color)
                        .frame(width: 2.4, height: max(3, 13 * frac))
                }
            }
        }
    }
}

/// Live Buddy right-wing progress indicator with icon, concise phase label, and animated shimmer bar.
struct BuddyWingProgressView: View {
    let progress: AIChatController.WingProgressSnapshot
    let color: Color

    private var tint: Color {
        if progress.isDone { return .green }
        if progress.isError { return .orange }
        return color
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2.5) {
            HStack(spacing: 3.5) {
                Image(systemName: progress.icon)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(tint)
                Text(progress.label)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(progress.isDone || progress.isError ? tint : .white.opacity(0.92))
                    .lineLimit(1)
            }
            if !progress.isDone && !progress.isError {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    GeometryReader { geo in
                        let w = geo.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.14))
                            if progress.isStreaming {
                                // Smooth pulsing streaming bar
                                let fill = w * (0.45 + 0.45 * (0.5 + 0.5 * sin(t * 4.5)))
                                Capsule()
                                    .fill(tint)
                                    .frame(width: max(8, fill))
                            } else {
                                // Indeterminate gliding bar
                                let barW = max(14, w * 0.42)
                                let phase = (t * 1.15).truncatingRemainder(dividingBy: 1.0)
                                let x = -barW + (w + barW) * phase
                                Capsule()
                                    .fill(tint)
                                    .frame(width: barW)
                                    .offset(x: x)
                            }
                        }
                        .clipShape(Capsule())
                    }
                    .frame(height: 2.5)
                }
            } else {
                Capsule()
                    .fill(tint.opacity(0.85))
                    .frame(height: 2.5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}


/// Hosts a subtree in its own NSHostingView so the parent's layout treats it as one
/// fixed-size platform view. The parent never measures the subtree, so animating the
/// parent's frames costs nothing inside it.
struct IsolatedLayoutHost: NSViewRepresentable {
    let content: AnyView

    func makeNSView(context: Context) -> NSHostingView<AnyView> {
        let view = NSHostingView(rootView: content)
        view.sizingOptions = []
        return view
    }

    func updateNSView(_ nsView: NSHostingView<AnyView>, context: Context) {
        nsView.rootView = content
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSHostingView<AnyView>, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
    }
}
