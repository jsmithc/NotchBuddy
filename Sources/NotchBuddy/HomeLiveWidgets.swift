import AppKit
import SwiftUI

/// Glanceable live tile rendered inside Home's 2×2 left grid for connected services
/// (Apple Calendar, Apple Reminders, Gmail, GitHub).
struct HomeLiveWidgetTile: View {
    let state: BuddyState
    let kind: HomeActionKind
    let isSelected: Bool
    let onTap: () -> Void

    @State private var hovered = false

    private var accent: Color { state.prefs.accent.color }

    private var upcomingEvent: UpcomingMeeting? {
        state.calendar.imminentMeeting ?? state.calendar.todayEvents.first
    }

    private var tint: Color {
        switch kind {
        case .calendar: return upcomingEvent?.calendarColor ?? .red
        case .reminders: return .orange
        case .gmail: return Color(red: 0.94, green: 0.34, blue: 0.32)
        case .github: return .purple
        default: return accent
        }
    }

    private var badgeText: String {
        switch kind {
        case .calendar:
            if let next = upcomingEvent { return next.wingCountdown() }
            if !state.calendar.isAuthorized { return "Local" }
            let count = state.calendar.todayEvents.count
            return count > 0 ? "\(count)" : "Free"
        case .reminders:
            return "\(state.reminders.incompleteCount)"
        case .gmail:
            if state.connections.gmailAccounts.isEmpty { return "Add" }
            return "\(state.connections.gmailUnreadCount)"
        case .github:
            if !state.connections.githubConnected { return "Add" }
            return "\(state.connections.githubUnreadCount)"
        default:
            return ""
        }
    }

    private var headline: String {
        switch kind {
        case .calendar:
            if let upcomingEvent { return upcomingEvent.title }
            return state.calendar.isAuthorized ? "Clear today" : "Built-in calendar"
        case .reminders:
            if let next = state.reminders.nextReminder { return next.title }
            return state.reminders.isAuthorized ? "All clear" : "Built-in reminders"
        case .gmail:
            if state.connections.gmailAccounts.isEmpty { return "Gmail" }
            return state.connections.gmailMessages.first?.subject ?? "Inbox zero"
        case .github:
            if !state.connections.githubConnected { return "GitHub" }
            return state.connections.githubItems.first?.title ?? "All caught up"
        default:
            return kind.rawValue
        }
    }

    private var subline: String {
        switch kind {
        case .calendar:
            if let next = upcomingEvent {
                if next.isAllDay { return "All day" }
                let df = DateFormatter()
                df.dateFormat = UserDefaults.standard.bool(forKey: "nb.calendarUse24Hour") ? "H:mm" : "h:mm a"
                return df.string(from: next.startDate)
            }
            return state.calendar.isAuthorized ? "Today" : "Tap to view or connect"
        case .reminders:
            if let next = state.reminders.nextReminder {
                return next.dueBadge ?? next.listName
            }
            return state.reminders.isAuthorized ? "0 open" : "Tap to view or connect"
        case .gmail:
            if state.connections.gmailAccounts.isEmpty { return "Tap to connect" }
            if let msg = state.connections.gmailMessages.first {
                return msg.accountLabel
            }
            return "\(state.connections.gmailAccounts.count) acct"
        case .github:
            if !state.connections.githubConnected { return "Tap to connect" }
            if let item = state.connections.githubItems.first {
                return item.repo.components(separatedBy: "/").last ?? item.repo
            }
            return state.connections.githubUsername.isEmpty ? "Connected" : "@\(state.connections.githubUsername)"
        default:
            return ""
        }
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Image(systemName: kind.icon)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(tint)
                    Spacer(minLength: 0)
                    Text(badgeText)
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(isSelected ? .black : tint)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule().fill(isSelected ? tint : tint.opacity(0.20))
                        )
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Text(headline)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text(subline)
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.56))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(isSelected ? tint.opacity(0.22) : Color.white.opacity(hovered ? 0.13 : 0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(isSelected ? tint.opacity(0.85) : Color.white.opacity(0.08), lineWidth: isSelected ? 1.1 : 0.6)
            )
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onHover { hovered = $0 }
        .help("\(kind.rawValue) — tap to view live details")
    }
}

/// Interactive detail card rendered on the right side of Home when the user clicks
/// one of the live service tile widgets (Calendar, Reminders, Gmail, GitHub).
struct HomeLiveWidgetDetailCard: View {
    let state: BuddyState
    let kind: HomeActionKind
    let onClose: () -> Void

    @State private var newReminderTitle = ""
    @FocusState private var reminderFieldFocused: Bool

    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            headerRow

            switch kind {
            case .calendar:
                calendarBody
            case .reminders:
                remindersBody
            case .gmail:
                gmailBody
            case .github:
                githubBody
            default:
                EmptyView()
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        .onChange(of: reminderFieldFocused) { _, focused in
            state.isTypingFieldActive = focused
            if focused { state.onRequestKeyFocus?() }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: kind.icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(accent)
            Text(headerTitle)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button {
                refreshCurrent()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .help("Refresh \(kind.rawValue)")

            Button {
                state.settingsSection = .connections
                state.selectedTab = .settings
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .help("Manage in Settings → Connections")

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .help("Back to Buddy quick conversation")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(0.82))
    }

    private var headerTitle: String {
        switch kind {
        case .calendar: return "Today's Calendar"
        case .reminders: return "Reminders (\(state.reminders.incompleteCount))"
        case .gmail: return "Gmail (\(state.connections.gmailUnreadCount) unread)"
        case .github: return state.connections.githubUsername.isEmpty ? "GitHub" : "GitHub · @\(state.connections.githubUsername)"
        default: return kind.rawValue
        }
    }

    private func refreshCurrent() {
        switch kind {
        case .calendar: state.calendar.refresh()
        case .reminders: state.reminders.refresh()
        case .gmail: Task { await state.connections.refreshAllGmail() }
        case .github: Task { await state.connections.refreshGitHub() }
        default: break
        }
    }

    @ViewBuilder
    private var calendarBody: some View {
        if !state.calendar.isAuthorized && state.calendar.todayEvents.isEmpty {
            emptyConnectCard(
                message: state.calendar.statusMessage,
                primaryTitle: "Connect Apple Calendar",
                primaryAction: { state.calendar.requestAccess() },
                secondaryTitle: "Privacy Settings",
                secondaryAction: { state.calendar.openCalendarSettings() }
            )
        } else {
            if !state.calendar.isAuthorized {
                compactConnectRow(
                    message: state.calendar.statusMessage,
                    primaryTitle: "Connect Apple Calendar",
                    primaryAction: { state.calendar.requestAccess() },
                    secondaryTitle: "Privacy Settings",
                    secondaryAction: { state.calendar.openCalendarSettings() }
                )
            }
            if state.calendar.todayEvents.isEmpty {
                centeredNote("No remaining events on your calendar today.")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(state.calendar.todayEvents.prefix(8)) { event in
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(event.calendarColor)
                                    .frame(width: 6, height: 6)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(event.title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(eventTimeText(event))
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.white.opacity(0.55))
                                }
                                Spacer(minLength: 0)
                                if event.joinURL != nil {
                                    Button { state.calendar.join(event) } label: {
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
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    @ViewBuilder
    private var remindersBody: some View {
        if !state.reminders.isAuthorized {
            compactConnectRow(
                message: state.reminders.statusMessage,
                primaryTitle: "Connect Apple Reminders",
                primaryAction: { state.reminders.requestAccess() },
                secondaryTitle: "Privacy Settings",
                secondaryAction: { state.reminders.openRemindersSettings() }
            )
        }
        HStack(spacing: 6) {
            TextField(state.reminders.isAuthorized ? "New reminder…" : "New built-in reminder…", text: $newReminderTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .focused($reminderFieldFocused)
                .onSubmit { submitNewReminder() }
            Button { submitNewReminder() } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(accent)
            }
            .buttonStyle(.plain)
            .disabled(newReminderTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

        if state.reminders.reminders.isEmpty {
            centeredNote(state.reminders.isAuthorized ? "All reminders complete!" : "No built-in reminders yet.")
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(state.reminders.reminders.prefix(10)) { item in
                        HStack(spacing: 7) {
                            Button { state.reminders.toggleComplete(id: item.id) } label: {
                                Image(systemName: "circle")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.orange)
                            }
                            .buttonStyle(.plain)
                            .help("Mark complete")

                            Text(item.title)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            if let due = item.dueBadge {
                                Text(due)
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(item.isOverdue ? .red : .white.opacity(0.55))
                            }
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4.5)
                        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder
    private var gmailBody: some View {
        if state.connections.gmailAccounts.isEmpty {
            emptyConnectCard(
                message: "Add one or more Gmail accounts in Settings → Connections.",
                primaryTitle: "Open Connections",
                primaryAction: {
                    state.settingsSection = .connections
                    state.selectedTab = .settings
                }
            )
        } else if state.connections.gmailMessages.isEmpty {
            centeredNote("Inbox zero across \(state.connections.gmailAccounts.count) Gmail account\(state.connections.gmailAccounts.count == 1 ? "" : "s").")
        } else {
            if let note = state.connections.gmailActionNote {
                Text(note)
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(state.connections.gmailMessages.prefix(8)) { msg in
                        GmailTriageRow(state: state, message: msg)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder
    private var githubBody: some View {
        if !state.connections.githubConnected {
            emptyConnectCard(
                message: "Connect GitHub via PAT or `gh` CLI in Settings → Connections.",
                primaryTitle: "Open Connections",
                primaryAction: {
                    state.settingsSection = .connections
                    state.selectedTab = .settings
                }
            )
        } else if state.connections.githubItems.isEmpty {
            centeredNote("No unread notifications or open PRs.")
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(state.connections.githubItems.prefix(8)) { item in
                        Button {
                            if let url = item.url { NSWorkspace.shared.open(url) }
                        } label: {
                            HStack(spacing: 6) {
                                Text(item.kind == "PR" ? "PR" : "Notif")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Color.purple.opacity(0.26), in: Capsule())
                                    .foregroundStyle(.purple)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(item.repo)
                                        .font(.system(size: 9))
                                        .foregroundStyle(.white.opacity(0.55))
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4.5)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func submitNewReminder() {
        let title = newReminderTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        if state.reminders.addReminder(title: title) {
            newReminderTitle = ""
        }
    }

    private func eventTimeText(_ event: UpcomingMeeting) -> String {
        if let loc = event.location, !loc.isEmpty {
            return "\(event.formattedTimeRange()) · \(loc)"
        }
        return event.formattedTimeRange()
    }

    private func compactConnectRow(
        message: String,
        primaryTitle: String,
        primaryAction: @escaping () -> Void,
        secondaryTitle: String? = nil,
        secondaryAction: (() -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(message)
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.58))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 5) {
                Button(primaryTitle, action: primaryAction)
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .controlSize(.mini)
                if let secondaryTitle, let secondaryAction {
                    Button(secondaryTitle, action: secondaryAction)
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                }
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }

    private func emptyConnectCard(
        message: String,
        primaryTitle: String,
        primaryAction: @escaping () -> Void,
        secondaryTitle: String? = nil,
        secondaryAction: (() -> Void)? = nil
    ) -> some View {
        VStack(spacing: 8) {
            Text(message)
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.62))
                .multilineTextAlignment(.center)
                .lineLimit(3)
            HStack(spacing: 8) {
                Button(primaryTitle, action: primaryAction)
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .controlSize(.small)
                if let secondaryTitle, let secondaryAction {
                    Button(secondaryTitle, action: secondaryAction)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func centeredNote(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(.white.opacity(0.52))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .multilineTextAlignment(.center)
    }
}

/// One unread email in the Gmail tile: tap to open it in Gmail, or triage it in place.
/// Archive and Mark read change Gmail only on these explicit taps; syncing never does.
struct GmailTriageRow: View {
    let state: BuddyState
    let message: GmailMessageSummary

    @State private var hovering = false

    private var busy: Bool { state.connections.gmailBusyMessageIDs.contains(message.id) }

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Button {
                if let url = message.webURL ?? URL(string: "https://mail.google.com") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                HStack(alignment: .top, spacing: 6) {
                    Text(message.accountLabel)
                        .font(.system(size: 8.5, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.red.opacity(0.24), in: Capsule())
                        .foregroundStyle(Color(red: 1.0, green: 0.55, blue: 0.52))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(message.subject)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(message.from)
                            .font(.system(size: 9))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open in Gmail")

            if busy {
                ProgressView()
                    .controlSize(.mini)
                    .frame(width: 18, height: 18)
            } else if message.canTriage {
                HStack(spacing: 2) {
                    actionButton("sparkles", help: "Buddy, draft a reply") {
                        state.draftGmailReply(to: message)
                    }
                    actionButton("envelope.open", help: "Mark read") {
                        Task { await state.connections.markGmailRead(message) }
                    }
                    actionButton("archivebox", help: "Archive") {
                        Task { await state.connections.archiveGmail(message) }
                    }
                }
                .opacity(hovering ? 1 : 0.55)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4.5)
        .background(Color.white.opacity(hovering ? 0.09 : 0.05), in: RoundedRectangle(cornerRadius: 8))
        .onHover { hovering = $0 }
    }

    private func actionButton(_ icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 20, height: 20)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}
