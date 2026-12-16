import SwiftUI

enum PaletteAction: Equatable {
    case tab(BuddyTab)
    case settings(SettingsSection)
    case insertChatCommand(String)
    case macAction(String)
    case newChat
    case openBuddyWindow
    case openSettingsSection(SettingsSection)
}

struct PaletteCommand: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let keywords: String
    let action: PaletteAction
}

/// Searchable list of navigation targets, chat commands, and quick actions.
/// Pure data so it can be verified without UI or a keyboard.
enum CommandPaletteCatalog {
    static func all() -> [PaletteCommand] {
        var items: [PaletteCommand] = []

        for tab in BuddyTab.mainTabs {
            let subtitle: String
            switch tab {
            case .home: subtitle = "Quick actions and quick chat"
            case .calendar: subtitle = "Events and reminders"
            case .audio: subtitle = "Now playing and audio controls"
            case .clipboard: subtitle = "Clipboard history"
            case .files: subtitle = "Drop folders, cache, and smart actions"
            case .buddy: subtitle = "Full Buddy chat"
            case .tools: subtitle = "Scratchpad, timer, and mirror"
            default: subtitle = "Open page"
            }
            items.append(PaletteCommand(
                id: "tab-\(tab.rawValue)",
                title: "Go to \(tab.rawValue)",
                subtitle: subtitle,
                icon: tab.icon,
                keywords: "tab page open navigate \(tab.rawValue)",
                action: .tab(tab)
            ))
        }

        items.append(PaletteCommand(
            id: "tab-settings",
            title: "Open Customize",
            subtitle: "Settings for NotchBuddy",
            icon: BuddyTab.settings.icon,
            keywords: "settings preferences customize options",
            action: .tab(.settings)
        ))

        for section in SettingsSection.allCases {
            items.append(PaletteCommand(
                id: "settings-\(section.rawValue)",
                title: "Settings: \(section.rawValue)",
                subtitle: "Jump to the \(section.rawValue) settings page",
                icon: section.icon,
                keywords: "settings \(section.rawValue)",
                action: .settings(section)
            ))
        }

        for command in SlashCommands.all {
            items.append(PaletteCommand(
                id: "cmd-\(command.name)",
                title: command.usage,
                subtitle: command.summary,
                icon: command.icon,
                keywords: "command slash \(command.name) \(command.summary)",
                action: .insertChatCommand(command.token + (command.argsHint.isEmpty ? "" : " "))
            ))
        }

        items.append(PaletteCommand(
            id: "action-mute",
            title: "Mute audio",
            subtitle: "Mute system output",
            icon: "speaker.slash.fill",
            keywords: "mute sound audio quiet",
            action: .macAction("mute")
        ))
        items.append(PaletteCommand(
            id: "action-unmute",
            title: "Unmute audio",
            subtitle: "Unmute system output",
            icon: "speaker.wave.2.fill",
            keywords: "unmute sound audio",
            action: .macAction("unmute")
        ))
        items.append(PaletteCommand(
            id: "action-timer5",
            title: "Start a 5-minute timer",
            subtitle: "Quick timer in the More page",
            icon: "timer",
            keywords: "timer start countdown 5 minutes",
            action: .macAction("start_timer:5")
        ))
        items.append(PaletteCommand(
            id: "action-new-chat",
            title: "New Buddy chat",
            subtitle: "Start a fresh conversation",
            icon: "plus.bubble",
            keywords: "new chat buddy conversation",
            action: .newChat
        ))
        items.append(PaletteCommand(
            id: "action-buddy-window",
            title: "Open Buddy window",
            subtitle: "Full chat window",
            icon: "macwindow",
            keywords: "buddy window chat open",
            action: .openBuddyWindow
        ))
        return items
    }

    static func filter(_ query: String, items: [PaletteCommand]? = nil) -> [PaletteCommand] {
        let source = items ?? all()
        let tokens = query.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !tokens.isEmpty else { return source }
        let matches = source.filter { item in
            let haystack = "\(item.title) \(item.subtitle) \(item.keywords)".lowercased()
            return tokens.allSatisfy { haystack.contains($0) }
        }
        let q = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = matches.filter { $0.title.lowercased().hasPrefix(q) }
        let rest = matches.filter { !$0.title.lowercased().hasPrefix(q) }
        return prefix + rest
    }
}

struct CommandPaletteView: View {
    let state: BuddyState
    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var fieldFocused: Bool

    private var accent: Color { state.prefs.accent.color }
    private var items: [PaletteCommand] { Array(CommandPaletteCatalog.filter(query).prefix(8)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "command")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(accent)
                TextField("Search tabs, settings, commands, actions…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .focused($fieldFocused)
                    .onSubmit {
                        if let first = items.first { run(first) }
                    }
                Text("Esc")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.4))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))

            if items.isEmpty {
                Text("No matching actions")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 10)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 2) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            Button {
                                run(item)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: item.icon)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(index == selectedIndex ? .white : accent)
                                        .frame(width: 16)
                                    Text(item.title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.95))
                                        .lineLimit(1)
                                    Spacer(minLength: 8)
                                    Text(item.subtitle)
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.white.opacity(0.48))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(
                                    index == selectedIndex ? accent.opacity(0.38) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Text("Type to filter · Enter opens the first match · Esc closes")
                .font(.system(size: 8.5))
                .foregroundStyle(.white.opacity(0.36))
                .padding(.horizontal, 4)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.black.opacity(0.96), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
        )
        .onAppear {
            state.isTypingFieldActive = true
            DispatchQueue.main.async { fieldFocused = true }
        }
        .onChange(of: query) { _, _ in selectedIndex = 0 }
        .onExitCommand { state.closeCommandPalette() }
    }

    private func run(_ item: PaletteCommand) {
        state.performPaletteAction(item.action)
    }
}
