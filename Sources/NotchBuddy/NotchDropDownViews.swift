import AppKit
import SwiftUI

/// Renders hardware toasts, the interactive `~/Downloads` tray pill, and `notchbuddy://notify` pills below the notch.
struct NotchDynamicPillView: View {
    let state: BuddyState
    let pill: NotchPillKind
    let notchHeight: CGFloat

    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: notchHeight)
            content
                .padding(.horizontal, 22)
                .frame(height: pill.isInteractive ? 50 : 42)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private var content: some View {
        switch pill {
        case .hardware(let title, let subtitle, let icon, let tintName, let progress):
            let tint = NotchPillKind.resolveTint(tintName, fallback: accent)
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.62))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let progress {
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.16))
                        Capsule().fill(tint).frame(width: max(4, 46 * min(max(progress, 0), 1)))
                    }
                    .frame(width: 46, height: 5)
                }
            }

        case .download(let url, let fileName, let sizeText):
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.cyan)

                VStack(alignment: .leading, spacing: 1) {
                    Text(fileName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("Downloaded · \(sizeText)")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 4) {
                    pillActionButton("Open", tint: .cyan) {
                        NSWorkspace.shared.open(url)
                        state.pills.dismiss()
                    }
                    pillActionButton("Cache", tint: accent) {
                        state.fileCache.ingestFiles([url])
                        state.pills.dismiss()
                    }
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                        state.pills.dismiss()
                    } label: {
                        Image(systemName: "folder")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 22, height: 22)
                            .background(Color.white.opacity(0.10), in: Circle())
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                    .help("Reveal in Finder")

                    Button {
                        try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
                        state.pills.dismiss()
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 9.5, weight: .semibold))
                            .frame(width: 22, height: 22)
                            .background(Color.red.opacity(0.18), in: Circle())
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                    .help("Move to Trash")

                    Button { state.pills.dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                }
            }

        case .customNotify(let title, let subtitle, let icon, let tintName, let actionURL):
            let tint = NotchPillKind.resolveTint(tintName, fallback: accent)
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let actionURL {
                    pillActionButton("Open", tint: tint) {
                        NSWorkspace.shared.open(actionURL)
                        state.pills.dismiss()
                    }
                }
                Button { state.pills.dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func pillActionButton(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9.5, weight: .semibold))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(tint.opacity(0.24), in: Capsule())
                .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
        .fixedSize()
    }
}

/// Interactive `⌥⇧B` Selection Quick Actions card dropped cleanly below the notch.
struct SelectionQuickActionsDropDownView: View {
    let state: BuddyState
    let notchHeight: CGFloat

    private var accent: Color { state.prefs.accent.color }
    private var petColor: Color {
        state.prefs.activeCustomStyle?.primaryColor ?? state.prefs.buddyPetColor.resolvedColor(accent: accent)
    }
    private var session: ChatSession? {
        state.selectionActions.sessionID.flatMap { state.aiChat.session(withID: $0) }
    }
    private var replyText: String {
        session?.messages.last(where: { $0.role == .assistant })?.text ?? ""
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: notchHeight)

            VStack(alignment: .leading, spacing: 7) {
                // Header
                HStack(spacing: 6) {
                    BuddyGlyph(name: state.prefs.buddyIconName, color: petColor, customStyle: state.prefs.activeCustomStyle)
                        .frame(width: 14, height: 14)
                    Text("Selection · \(state.selectionActions.sourceAppName)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                    if !state.selectionActions.selectedText.isEmpty {
                        Text("\(state.selectionActions.selectedText.count)c")
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    Spacer(minLength: 0)
                    if let note = state.selectionActions.statusNote {
                        Text(note)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(petColor)
                            .lineLimit(1)
                    }
                    Button { state.selectionActions.dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                }

                // Action Chips
                HStack(spacing: 4) {
                    ForEach(SelectionQuickAction.allCases) { action in
                        let isActive = state.selectionActions.activeAction == action
                        Button {
                            state.selectionActions.run(action, state: state)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: action.icon)
                                    .font(.system(size: 9, weight: .semibold))
                                Text(action.rawValue)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 4)
                            .background(isActive ? petColor.opacity(0.32) : Color.white.opacity(0.09), in: Capsule())
                            .overlay(Capsule().stroke(isActive ? petColor.opacity(0.75) : Color.clear, lineWidth: 0.8))
                            .foregroundStyle(isActive ? .white : .white.opacity(0.84))
                            .fixedSize()
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Preview or Live Reply Area
                ScrollView(.vertical, showsIndicators: false) {
                    Group {
                        if let session {
                            if !replyText.isEmpty {
                                ChatMarkdownView(
                                    text: replyText,
                                    isChatStyle: (session.persona == .assistant),
                                    isCompact: true,
                                    tint: petColor
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                            } else if let err = session.messages.last(where: { $0.role == .error }) {
                                Text(err.text)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.red)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.mini).tint(petColor)
                                    Text(activeStatusText(session))
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.white.opacity(0.7))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        } else if !state.selectionActions.selectedText.isEmpty {
                            Text(state.selectionActions.selectedText)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.65))
                                .lineLimit(4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            Text("Highlight text in any app and press ⌥⇧B to explain, rewrite, fix, summarize, or review.")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.5))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))

                // Footer Buttons when reply exists
                if !replyText.isEmpty && session?.isSending != true {
                    HStack(spacing: 6) {
                        Button {
                            state.selectionActions.replaceSelection(with: replyText)
                        } label: {
                            Label("Replace Selection", systemImage: "arrow.triangle.2.circlepath")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(petColor, in: Capsule())
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.plain)

                        Button {
                            state.selectionActions.copyResult(replyText)
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.11), in: Capsule())
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        .buttonStyle(.plain)

                        Spacer(minLength: 0)

                        if let id = state.selectionActions.sessionID {
                            Button {
                                state.aiChat.selectChat(id)
                                state.selectionActions.dismiss()
                                state.expand(tab: .buddy)
                            } label: {
                                Label("Open in Buddy", systemImage: "arrow.up.right.square")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 8)
            .frame(height: 174)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func activeStatusText(_ session: ChatSession) -> String {
        if let kind = session.activeToolKind, let status = session.activeToolStatus {
            return "\(kind) · \(status)"
        }
        return session.activeToolStatus ?? session.loadingStatus ?? "Thinking…"
    }
}

/// Interactive Calendar Pre-Flight pill dropped below the notch (Join + Mic Mute Check + Quick Mirror).
struct MeetingPreflightDropDownView: View {
    let state: BuddyState
    let meeting: UpcomingMeeting
    let notchHeight: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: notchHeight)

            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(meeting.calendarColor)
                    .frame(width: 3.5, height: 30)

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 5) {
                        Text(meeting.title)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(meeting.wingCountdown())
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(meeting.calendarColor.opacity(0.24), in: Capsule())
                            .foregroundStyle(meeting.calendarColor)
                    }
                    Text(meeting.formattedTimeRange())
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 5) {
                    // Mic pre-flight check
                    Button {
                        state.audio.toggleMicMute()
                    } label: {
                        Image(systemName: state.audio.isMicMuted ? "mic.slash.fill" : "mic.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .frame(width: 24, height: 24)
                            .background(state.audio.isMicMuted ? Color.red.opacity(0.28) : Color.white.opacity(0.10), in: Circle())
                            .foregroundStyle(state.audio.isMicMuted ? .red : .white.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                    .help(state.audio.isMicMuted ? "Mic muted (click to unmute)" : "Mic live (click to mute before joining)")

                    // Camera mirror pre-flight check
                    Button {
                        state.calendar.dismissPreflightPill()
                        state.showMirror = true
                        state.expand(tab: .home)
                    } label: {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 10.5, weight: .semibold))
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.10), in: Circle())
                            .foregroundStyle(.green)
                    }
                    .buttonStyle(.plain)
                    .help("Quick camera mirror check")

                    if meeting.joinURL != nil {
                        Button {
                            state.calendar.join(meeting)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "video.fill")
                                    .font(.system(size: 9.5, weight: .bold))
                                Text(meeting.joinButtonTitle)
                                    .font(.system(size: 10, weight: .bold))
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                            .padding(.horizontal, 9.5)
                            .padding(.vertical, 5)
                            .background(Color.green, in: Capsule())
                            .foregroundStyle(.black)
                            .fixedSize()
                        }
                        .buttonStyle(.plain)
                        .fixedSize()
                    }

                    Button { state.calendar.dismissPreflightPill() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 22)
            .frame(height: 60)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
