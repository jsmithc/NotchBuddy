import SwiftUI

/// Permanent workspace tab that shows Apple Calendar events and Apple Reminders side by side.
struct CalendarRemindersTabView: View {
    let state: BuddyState
    @State private var newReminderTitle = ""
    @FocusState private var reminderFieldFocused: Bool

    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        Group {
            if state.prefs.calendarShowEvents && state.prefs.calendarShowReminders {
                HStack(alignment: .top, spacing: 8) {
                    calendarColumn
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    remindersColumn
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            } else if state.prefs.calendarShowEvents {
                calendarColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if state.prefs.calendarShowReminders {
                remindersColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.system(size: 20))
                        .foregroundStyle(.white.opacity(0.4))
                    Text("Calendar and Reminders are hidden")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                    Text("Turn columns on in Customize → Calendar.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            state.calendar.refresh()
            state.reminders.refresh()
        }
        .onChange(of: reminderFieldFocused) { _, focused in
            state.isTypingFieldActive = focused
            if focused { state.onRequestKeyFocus?() }
        }
    }

    // MARK: - Calendar column

    private var calendarColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            columnHeader(title: "Calendar", icon: "calendar", tint: .cyan) {
                state.calendar.refresh()
            }

            if !state.calendar.isAuthorized {
                connectBanner(
                    message: state.calendar.statusMessage,
                    connectTitle: "Connect Calendar",
                    onConnect: { state.calendar.requestAccess() },
                    onSettings: { state.calendar.openCalendarSettings() }
                )
            }
            if state.calendar.todayEvents.isEmpty {
                emptyNote(state.calendar.isAuthorized ? "No upcoming events today." : "No built-in events soon. Ask Buddy to add one.")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(state.calendar.todayEvents) { event in
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(event.calendarColor)
                                    .frame(width: 6, height: 6)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(event.title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(event.formattedTimeRange())
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.white.opacity(0.55))
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                                if state.prefs.calendarShowJoinButtons, event.joinURL != nil {
                                    Button { state.calendar.join(event) } label: {
                                        Text(event.joinButtonTitle)
                                            .font(.system(size: 9, weight: .bold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2.5)
                                            .background(Color.green, in: Capsule())
                                            .foregroundStyle(.black)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, state.prefs.calendarDenseRows ? 3 : 4.5)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(.vertical, 1)
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(9)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 0.7))
    }

    // MARK: - Reminders column

    private var remindersColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            columnHeader(title: "Reminders", icon: "checklist", tint: .orange) {
                state.reminders.refresh()
            }

            if !state.reminders.isAuthorized {
                connectBanner(
                    message: state.reminders.statusMessage,
                    connectTitle: "Connect Reminders",
                    onConnect: { state.reminders.requestAccess() },
                    onSettings: { state.reminders.openRemindersSettings() }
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
                emptyNote(state.reminders.isAuthorized ? "All reminders complete." : "No built-in reminders yet.")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(state.reminders.reminders) { item in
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
                                if state.prefs.calendarShowReminderDue, let due = item.dueBadge {
                                    Text(due)
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(item.isOverdue ? .red : .white.opacity(0.55))
                                }
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, state.prefs.calendarDenseRows ? 3 : 4.5)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(.vertical, 1)
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(9)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 0.7))
    }

    // MARK: - Shared pieces

    private func columnHeader(title: String, icon: String, tint: Color, onRefresh: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
            Spacer(minLength: 0)
            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.72))
            .help("Refresh \(title)")

            Button {
                state.settingsSection = .calendar
                state.selectedTab = .settings
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.72))
            .help("Manage in Settings → Calendar")
        }
    }

    private func connectBanner(
        message: String,
        connectTitle: String,
        onConnect: @escaping () -> Void,
        onSettings: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(message)
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.58))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 5) {
                Button(connectTitle, action: onConnect)
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .controlSize(.mini)
                Button("Settings", action: onSettings)
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }

    private func emptyNote(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(.white.opacity(0.55))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func submitNewReminder() {
        let clean = newReminderTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if state.reminders.addReminder(title: clean) {
            newReminderTitle = ""
        }
    }
}
