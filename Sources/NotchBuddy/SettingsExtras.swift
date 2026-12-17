import AppKit
import SwiftUI

// MARK: - Memory Settings

struct MemorySettingsView: View {
    let state: BuddyState
    @State private var draft = ""
    @State private var status = ""
    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Facts Buddy keeps in mind between conversations. Stored only on this Mac. You can edit or delete any item.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                TextField("Add a fact, e.g. I prefer short answers", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(8)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                    .onSubmit(addFact)
                Button("Add", action: addFact).controlSize(.small)
            }
            if !status.isEmpty {
                Text(status).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
            }
            if state.memory.facts.isEmpty {
                Text("No saved memories yet. You can also say \"remember ...\" or use /remember <fact> in a message.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(state.memory.facts.enumerated()), id: \.offset) { index, fact in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "brain")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(accent)
                            .frame(width: 16)
                        Text(fact)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button {
                            state.memory.remove(at: index)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                        .buttonStyle(.plain)
                        .help("Forget this fact")
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                }
                HStack {
                    Text("\(state.memory.facts.count) of \(BuddyMemoryStore.maxFacts) facts")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                    Spacer()
                    Button("Forget all") {
                        state.memory.clear()
                        status = "Memory cleared."
                    }.controlSize(.small)
                }
            }
            Divider().overlay(.white.opacity(0.1))
            Text("Buddy also has memory tools: remember_fact, list_memories, and forget_fact.")
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.45))
                .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.bordered)
    }

    private func addFact() {
        let result = state.memory.remember(draft)
        status = result.message
        if result.ok { draft = "" }
    }
}

// MARK: - Permissions Settings

struct PermissionsSettingsView: View {
    let state: BuddyState
    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("One place to check and fix each macOS permission. NotchBuddy never asks at launch.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)

            permissionRow(
                icon: "keyboard",
                title: "Accessibility",
                detail: "Needed for HUD key capture, the voice key, and window snap.",
                ok: state.hud.hasAccessibilityPermission,
                primaryTitle: "Open Accessibility",
                primary: { state.hud.requestAccessibilityForHUDSuppression() }
            )
            permissionRow(
                icon: "calendar",
                title: "Calendar",
                detail: state.calendar.statusMessage,
                ok: state.calendar.isAuthorized,
                primaryTitle: "Connect Calendar",
                primary: { state.calendar.requestAccess() },
                secondaryTitle: "System Settings",
                secondary: { state.calendar.openCalendarSettings() }
            )
            permissionRow(
                icon: "checklist",
                title: "Reminders",
                detail: state.reminders.statusMessage,
                ok: state.reminders.isAuthorized,
                primaryTitle: "Connect Reminders",
                primary: { state.reminders.requestAccess() },
                secondaryTitle: "System Settings",
                secondary: { state.reminders.openRemindersSettings() }
            )
            permissionRow(
                icon: "mic.fill",
                title: "Microphone",
                detail: "Needed for voice input with Buddy.",
                ok: state.voice.micAuthorized,
                primaryTitle: "Enable Mic & Speech",
                primary: { state.voice.requestVoicePermissions() },
                secondaryTitle: "System Settings",
                secondary: { openPrivacy("Microphone") }
            )
            permissionRow(
                icon: "waveform",
                title: "Speech Recognition",
                detail: "Turns spoken words into text on this Mac.",
                ok: state.voice.speechAuthorized,
                primaryTitle: "Enable Mic & Speech",
                primary: { state.voice.requestVoicePermissions() },
                secondaryTitle: "System Settings",
                secondary: { openPrivacy("SpeechRecognition") }
            )

            Divider().overlay(.white.opacity(0.1))
            HStack(spacing: 6) {
                Button("Recheck all") {
                    state.hud.recheckAccessibility()
                    state.voice.recheckAccessibilityAndPermissions()
                    state.calendar.checkAuthorizationStatus()
                    state.reminders.checkAuthorizationStatus()
                }
                Link("Privacy & Security", destination: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")!)
            }
            .font(.system(size: 11))
            .controlSize(.small)
        }
        .buttonStyle(.bordered)
    }

    @ViewBuilder
    private func permissionRow(icon: String, title: String, detail: String, ok: Bool, primaryTitle: String, primary: @escaping () -> Void, secondaryTitle: String? = nil, secondary: (() -> Void)? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 16)
                Text(title).font(.system(size: 11.5, weight: .semibold))
                Spacer(minLength: 0)
                Label(ok ? "Allowed" : "Not connected", systemImage: ok ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(ok ? Color.green : Color.orange)
            }
            if !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.48))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !ok {
                HStack(spacing: 6) {
                    Button(primaryTitle, action: primary).controlSize(.small)
                    if let secondaryTitle, let secondary {
                        Button(secondaryTitle, action: secondary).controlSize(.small)
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }

    private func openPrivacy(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Help, Commands & What's New

struct HelpSettingsView: View {
    let state: BuddyState
    @State private var status = ""
    private var accent: Color { state.prefs.accent.color }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            subheading("What Buddy can do")
            VStack(alignment: .leading, spacing: 5) {
                ForEach(BuddySkillLibrary.all) { skill in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: skill.icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(accent)
                            .frame(width: 16)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(skill.name).font(.system(size: 11, weight: .semibold))
                            Text(skill.summary).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                            Text("Try: \(skill.example)").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.42))
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                }
            }

            Divider().overlay(.white.opacity(0.1))
            subheading("Slash commands")
            VStack(alignment: .leading, spacing: 3) {
                ForEach(SlashCommands.all) { command in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(command.usage)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(accent)
                        Spacer(minLength: 8)
                        Text(command.summary)
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.55))
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            note("In the quick conversation, type / for inline suggestions. In the full Buddy conversation, type / for the popup list. Tab completes the first option, Left/Right choose, Enter sends what you typed.")

            Divider().overlay(.white.opacity(0.1))
            subheading("Keyboard shortcuts")
            VStack(alignment: .leading, spacing: 4) {
                shortcutRow("⌥ Space", "Open or close NotchBuddy")
                shortcutRow("⌥ ⇧ V", "Open Clipboard history")
                shortcutRow("⌥ ⇧ B", "Selection quick actions")
                shortcutRow("⌥ ⇧ P", "Command palette")
                shortcutRow("Hold F5", "Push-to-talk voice input")
            }

            Divider().overlay(.white.opacity(0.1))
            subheading("What's new in v\(WhatsNew.version)")
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(WhatsNew.highlights.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9.5))
                            .foregroundStyle(accent)
                            .frame(width: 14)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title).font(.system(size: 11, weight: .semibold))
                            Text(item.detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            Divider().overlay(.white.opacity(0.1))
            subheading("Report a problem")
            note("Diagnostics include version, permission states, and the recent log. They never include API keys or conversation text.")
            HStack(spacing: 6) {
                Button("Copy diagnostics") {
                    DiagnosticsReport.copy(DiagnosticsReport.build(state: state))
                    status = "Diagnostics copied to clipboard."
                }
                Button("Save diagnostics") {
                    let report = DiagnosticsReport.build(state: state)
                    if let url = DiagnosticsReport.save(report) {
                        status = "Saved to \(url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))"
                    } else {
                        status = "Could not save diagnostics."
                    }
                }
            }
            .controlSize(.small)
            HStack(spacing: 6) {
                Button("Report on GitHub") {
                    DiagnosticsReport.copy(DiagnosticsReport.build(state: state))
                    DiagnosticsReport.openIssuePage()
                    status = "Copied diagnostics. Paste them into the GitHub issue."
                }
                Button("Open logs folder") { DiagnosticsReport.revealLogsFolder() }
            }
            .controlSize(.small)
            if !status.isEmpty {
                note(status)
            }
            note("NotchBuddy \(DiagnosticsReport.appVersionString())")
        }
        .buttonStyle(.bordered)
    }

    private func subheading(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium))
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).fixedSize(horizontal: false, vertical: true)
    }

    private func shortcutRow(_ keys: String, _ detail: String) -> some View {
        HStack(spacing: 8) {
            Text(keys)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
                .frame(width: 78, alignment: .leading)
            Text(detail).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.6))
        }
    }
}
