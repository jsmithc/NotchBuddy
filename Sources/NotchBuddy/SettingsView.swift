import AppKit
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General", accounts = "Accounts", connections = "Connections", automations = "Automations", appearance = "Appearance", buddy = "Buddy", memory = "Memory", home = "Home", calendar = "Calendar", audio = "Audio", clipboard = "Clipboard", files = "Files", more = "More", tabs = "Tabs", wings = "Wings", other = "Other", permissions = "Permissions", help = "Help & What's New"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .accounts: return "person.crop.circle"
        case .connections: return "link.circle"
        case .automations: return "clock.badge.checkmark"
        case .appearance: return "paintbrush"
        case .buddy: return "bubble.left"
        case .memory: return "brain"
        case .home: return "house"
        case .calendar: return "calendar"
        case .audio: return "waveform"
        case .clipboard: return "doc.on.clipboard"
        case .files: return "folder.fill"
        case .more: return "square.grid.2x2"
        case .tabs: return "square.grid.2x2"
        case .wings: return "rectangle.expand.vertical"
        case .other: return "switch.2"
        case .permissions: return "lock.shield"
        case .help: return "questionmark.circle"
        }
    }
}

struct ProviderModelSwitchers: View {
    let state: BuddyState
    var compact: Bool = false
    var vertical: Bool = false

    private var models: [DiscoveredModel] {
        state.modelScanner.discoveredModels.filter {
            switch state.prefs.aiProvider {
            case .local: return !["Lapis", "Lapis Crew", "OpenAI", "Claude", "Gemini"].contains($0.source)
            default: return $0.source == state.prefs.aiProvider.rawValue
            }
        }
    }

    private var providerLabel: String {
        if compact {
            let short: String
            switch state.prefs.aiProvider {
            case .lapis: short = "Lapis"
            case .lapisCrew: short = "Crew"
            default: short = state.prefs.aiProvider.displayName
            }
            return state.prefs.automaticBuddyRouting ? "Auto·\(short)" : short
        }
        return state.prefs.automaticBuddyRouting ? "Auto · \(state.prefs.aiProvider.displayName)" : state.prefs.aiProvider.displayName
    }

    private var modelLabel: String {
        let raw = state.prefs.aiModel
        if raw == "auto" { return compact ? "Auto" : "Auto · Strongest" }
        if raw.isEmpty { return compact ? "Model" : "Choose model" }
        guard compact else { return raw }
        return raw
            .components(separatedBy: "/").last!
            .replacingOccurrences(of: ".gguf", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "(?i)[-_](?:IQ[1-4]|Q[2-8]|BF16|FP16|F16|F32)(?:[._-][A-Z0-9]+)*$", with: "", options: .regularExpression)
            .replacingOccurrences(of: "-64k", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "-", with: " ")
    }

    private var providerMenu: some View {
        Menu {
            Button {
                state.prefs.automaticBuddyRouting = true
                state.buddyRouter.resetProbeCache()
                Task {
                    await state.accounts.refreshLapis(prefs: state.prefs, scanner: state.modelScanner)
                    await state.buddyRouter.prepare(state: state)
                }
            } label: {
                Label("Automatic · Crew (junior/apprentice) online / Local offline", systemImage: state.prefs.automaticBuddyRouting ? "checkmark" : "circle")
            }
            Divider()
            ForEach([AIProviderKind.local, .lapis, .lapisCrew]) { provider in
                Button {
                    state.prefs.automaticBuddyRouting = false
                    state.prefs.switchProvider(provider)
                    state.configureLocalDefaults()
                    if provider == .lapis || provider == .lapisCrew {
                        Task { await state.accounts.refreshLapis(prefs: state.prefs, scanner: state.modelScanner) }
                    }
                } label: {
                    Label("\(provider.displayName) · \(provider.routeDescription)", systemImage: !state.prefs.automaticBuddyRouting && state.prefs.aiProvider == provider ? "checkmark" : "circle")
                }
            }
            Divider()
            ForEach([AIProviderKind.openAICompatible, .anthropic, .gemini, .webBrowser]) { provider in
                Button {
                    state.prefs.automaticBuddyRouting = false
                    state.prefs.switchProvider(provider)
                    state.configureLocalDefaults()
                } label: {
                    Label(provider.displayName, systemImage: !state.prefs.automaticBuddyRouting && state.prefs.aiProvider == provider ? "checkmark" : "circle")
                }
            }
        } label: {
            HStack(spacing: 2) {
                Text(providerLabel)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if vertical {
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 7, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .padding(.horizontal, compact ? 6 : 0)
            .padding(.vertical, compact ? 2.5 : 0)
            .frame(maxWidth: vertical ? .infinity : nil, alignment: .leading)
            .background(compact ? Color.white.opacity(0.08) : .clear, in: Capsule())
        }
        .fixedSize(horizontal: !vertical, vertical: true)
        .frame(maxWidth: vertical ? .infinity : nil, alignment: .leading)
        .help("Provider: \(state.prefs.aiProvider.displayName)")
    }

    private var modelMenu: some View {
        Menu {
            if state.prefs.aiProvider == .webBrowser {
                ForEach(WebAgentService.allCases) { service in
                    Button(service.rawValue) { state.prefs.webAgent = service; state.prefs.aiModel = service.rawValue }
                }
            } else {
                if state.prefs.aiProvider == .lapisCrew {
                    Button("Auto · Strongest fast route") { state.prefs.aiModel = "auto" }
                    Divider()
                }
                ForEach(models) { model in
                    Button {
                        state.prefs.automaticBuddyRouting = false
                        if state.prefs.aiProvider == .local || state.prefs.aiProvider == .lapis || state.prefs.aiProvider == .lapisCrew {
                            state.prefs.selectDiscoveredModel(model)
                        } else { state.prefs.aiModel = model.name }
                    } label: {
                        let badge = model.readiness == "configured_unverified" ? "Unverified" : (model.source == "Lapis" ? "Lapis Desktop" : model.source == "Lapis Crew" ? "Crew" : model.source)
                        Label("\(model.name) · \(badge)", systemImage: state.prefs.aiModel == model.name ? "checkmark" : "circle")
                    }
                }
                if models.isEmpty { Text("No models loaded. Open settings to connect or scan.") }
                Divider()
                Button("Refresh models") { state.refreshProviderModels() }
            }
            Button("Model settings…") { state.settingsSection = .buddy; state.selectedTab = .settings }
        } label: {
            HStack(spacing: 2) {
                Text(modelLabel)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if vertical {
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 7, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .padding(.horizontal, vertical ? 6 : 0)
            .padding(.vertical, vertical ? 2.5 : 0)
            .frame(maxWidth: vertical ? .infinity : (compact ? 104 : 150), alignment: .leading)
            .background(vertical ? Color.white.opacity(0.08) : .clear, in: Capsule())
        }
        .frame(maxWidth: vertical ? .infinity : (compact ? 104 : 150), alignment: .leading)
        .help("Model: \(state.prefs.aiModel.isEmpty ? "Not selected" : state.prefs.aiModel)")
    }

    var body: some View {
        Group {
            if vertical {
                VStack(alignment: .leading, spacing: 4) {
                    providerMenu
                    modelMenu
                }
            } else {
                HStack(spacing: compact ? 4 : 5) {
                    providerMenu
                    modelMenu
                }
            }
        }
        .menuStyle(.borderlessButton)
        .font(.system(size: compact ? 9.5 : 10, weight: .medium))
        .foregroundStyle(.white.opacity(0.78))
    }
}

struct ModelLoadingBar: View {
    let status: String
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(status).font(.system(size: 10)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
            ProgressView().progressViewStyle(.linear).tint(color).frame(height: 3)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(status)
    }
}

struct CustomizeTabView: View {
    let state: BuddyState
    @FocusState private var fieldFocused: Bool
    private var accent: Color { state.prefs.accent.color }
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2.5) {
                    ForEach(SettingsSection.allCases) { section in
                        Button { state.settingsSection = section } label: {
                            Label(section.rawValue, systemImage: section.icon)
                                .font(.system(size: 10.5, weight: state.settingsSection == section ? .semibold : .regular))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 8).padding(.vertical, state.prefs.widthPreset == .standard ? 3.5 : 5)
                                .background(state.settingsSection == section ? accent.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 7))
                                .foregroundStyle(state.settingsSection == section ? .white : .white.opacity(0.55))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(width: 130)
            Rectangle().fill(.white.opacity(0.1)).frame(width: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    Text(state.settingsSection.rawValue).font(.system(size: 16, weight: .semibold))
                    settingsContent
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 5).padding(.bottom, 10)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(.white.opacity(0.9))
        .onChange(of: fieldFocused) { _, focused in state.isTypingFieldActive = focused }
    }

    @ViewBuilder private var settingsContent: some View {
        switch state.settingsSection {
        case .general: general
        case .accounts: accounts
        case .connections: ConnectionsSettingsView(state: state)
        case .automations: AutomationsSettingsView(state: state)
        case .appearance: appearance
        case .buddy: buddy
        case .memory: MemorySettingsView(state: state)
        case .home: home
        case .calendar: calendarSettings
        case .audio: audio
        case .clipboard: clipboardSettings
        case .files: filesSettings
        case .more: moreSettings
        case .tabs: tabs
        case .wings: wings
        case .other: other
        case .permissions: PermissionsSettingsView(state: state)
        case .help: HelpSettingsView(state: state)
        }
    }
    private func subheading(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium))
    }
    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).fixedSize(horizontal: false, vertical: true)
    }
    private func field(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text).textFieldStyle(.plain).font(.system(size: 11))
            .padding(8).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7)).focused($fieldFocused)
    }
    private func toggle(_ title: String, _ binding: Binding<Bool>) -> some View {
        Toggle(title, isOn: binding).toggleStyle(.switch).controlSize(.mini).font(.system(size: 11))
    }
    private var accounts: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Lapis").font(.system(size: 12, weight: .semibold))
                Spacer()
                if state.accounts.isConnecting {
                    Button("Cancel") { state.accounts.cancelConnection() }
                } else if !(CredentialStore.read("Lapis") ?? "").isEmpty {
                    Button("Refresh") { Task { await state.accounts.refreshLapis(prefs: state.prefs, scanner: state.modelScanner) } }
                    Button("Disconnect") { state.accounts.disconnectLapis(prefs: state.prefs, scanner: state.modelScanner) }
                } else {
                    Button("Connect account") { state.accounts.connectLapis(prefs: state.prefs, scanner: state.modelScanner) }
                }
            }
            note(state.accounts.lapisStatus)
            if CredentialStore.read("Lapis") == nil && CredentialStore.hasSavedKey("Lapis") {
                Button("Unlock saved Lapis connection") {
                    _ = CredentialStore.read("Lapis", allowInteraction: true)
                    state.prefs.credentialsChanged()
                    Task { await state.accounts.refreshLapis(prefs: state.prefs, scanner: state.modelScanner) }
                }
            }
            if let url = state.accounts.verificationURL { Link("Open approval page · \(state.accounts.userCode)", destination: url).font(.system(size: 11)) }
            ForEach(state.accounts.catalogErrors, id: \.self) { note($0) }
            note("Routes: Local runs models on this Mac; Lapis API serves Lapis Desktop models (Ornith 1.5 9B, GPT-OSS 20B); Crew API uses multi-API routing across strong frontier models.")
            note("NotchBuddy signs in with the one active key on your Lapis account. Lapis API desktop models need Lapis Ultra. Crew API hosted models need Plus, Pro, or Ultra (see lapis.im/subscriptions).")
            Divider().overlay(.white.opacity(0.1))
            ProviderModelSwitchers(state: state)
            if state.prefs.aiProvider == .openAICompatible {
                Button("Continue with ChatGPT") { state.openAIAccount.connect() }
                note(state.openAIAccount.status)
                    .onChange(of: state.openAIAccount.status) { _, _ in if OpenAIAccount.isConnected { state.refreshProviderModels() } }
                if !OpenAIAccount.isConnected && CredentialStore.hasSavedKey("OpenAI.oauth") {
                    Button("Unlock saved ChatGPT connection") {
                        _ = CredentialStore.read("OpenAI.oauth", allowInteraction: true)
                        state.openAIAccount.status = OpenAIAccount.isConnected ? "ChatGPT connected" : "Not connected"
                    }
                }
                if OpenAIAccount.isConnected { Button("Disconnect ChatGPT") { state.openAIAccount.disconnect() } }
                note("A connected ChatGPT account is used when the API key field is empty.")
            }
            if let url = state.prefs.aiProvider.apiKeyConsoleURL {
                HStack {
                    Link("Open \(state.prefs.aiProvider.rawValue) account", destination: url)
                    Button("Paste API key") {
                        if let key = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty { state.prefs.aiApiKey = key }
                    }
                }.font(.system(size: 11))
            }
            if state.prefs.aiProvider != .local && state.prefs.aiProvider != .webBrowser {
                let account = state.prefs.aiProvider == .lapisCrew ? "Lapis" : state.prefs.aiProvider.rawValue
                if state.prefs.aiApiKey.isEmpty && CredentialStore.hasSavedKey(account) {
                    Button("Unlock saved API key") {
                        _ = CredentialStore.read(account, allowInteraction: true)
                        state.prefs.credentialsChanged()
                    }
                }
                SecureField("API key", text: Binding(get: { state.prefs.aiApiKey }, set: { state.prefs.aiApiKey = $0 }))
                    .textFieldStyle(.plain).font(.system(size: 11)).padding(8)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7)).focused($fieldFocused)
                field("Endpoint", text: Binding(get: { state.prefs.aiEndpoint }, set: { state.prefs.aiEndpoint = $0 }))
                field("Model ID", text: Binding(get: { state.prefs.aiModel }, set: { state.prefs.aiModel = $0 }))
            }
            if state.prefs.aiProvider == .anthropic {
                note("Use an Anthropic API key for conversation inside Buddy. Organization OAuth needs a registered application and backend.")
            }
            if state.prefs.aiProvider == .webBrowser {
                Button("Open \(state.prefs.webAgent.rawValue)") { NSWorkspace.shared.open(state.prefs.webAgent.signInURL) }
                note("Browser mode opens the provider's website. Replies stay in that browser.")
            }
            note("API keys are saved separately for each provider in macOS Keychain.")
        }
        .buttonStyle(.bordered).controlSize(.small)
    }
    private var appearance: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Accent").font(.system(size: 12, weight: .medium))
            HStack(spacing: 10) {
                ForEach(BuddyAccent.allCases) { item in
                    Button { state.prefs.accent = item } label: {
                        Circle().fill(item.color).frame(width: 20, height: 20).overlay(Circle().stroke(.white, lineWidth: state.prefs.accent == item ? 2 : 0))
                    }.buttonStyle(.plain).help(item.rawValue)
                }
            }
            Picker("Workspace size", selection: Binding(get: { state.prefs.widthPreset }, set: { state.prefs.widthPreset = $0 })) {
                ForEach(BuddyWidthPreset.allCases) { Text($0.rawValue).tag($0) }
            }.font(.system(size: 11))
            note("Buddy's tab icon follows the companion you choose.")
            HStack(spacing: 6) {
                Button("Copy my Buddy style") {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(StyleShare.summary(prefs: state.prefs), forType: .string)
                }
                Button("Share on GitHub") {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(StyleShare.summary(prefs: state.prefs), forType: .string)
                    if let url = StyleShare.issueURL(prefs: state.prefs) { NSWorkspace.shared.open(url) }
                }
            }
            .controlSize(.small)
            note("Share copies your style details and opens the community style gallery on GitHub.")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(BuddyPetKind.allCases) { kind in
                    Button { state.prefs.buddyPetKind = kind; state.prefs.activeCustomStyleID = nil } label: {
                        VStack(spacing: 4) {
                            BuddyGlyph(name: kind.glyphName, color: accent).frame(width: 22, height: 22)
                            Text(kind.rawValue).font(.system(size: 9.5)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(state.prefs.buddyPetKind == kind && state.prefs.activeCustomStyleID == nil ? accent.opacity(0.2) : Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
    private var buddy: some View {
        VStack(alignment: .leading, spacing: 9) {
            ProviderModelSwitchers(state: state)
            Toggle("Automatically use Crew (junior/apprentice) online and Local offline", isOn: Binding(get: { state.prefs.automaticBuddyRouting }, set: { enabled in
                state.prefs.automaticBuddyRouting = enabled
                if enabled { state.buddyRouter.resetProbeCache() }
                Task {
                    if enabled { await state.accounts.refreshLapis(prefs: state.prefs, scanner: state.modelScanner) }
                    await state.buddyRouter.prepare(state: state)
                }
            })).font(.system(size: 11))
            note(state.buddyRouter.status)
            Divider().overlay(.white.opacity(0.1))
            toggle("Microphone key (F5) push-to-talk", Binding(get: { state.prefs.micKeyPushToTalk }, set: { enabled in
                state.prefs.micKeyPushToTalk = enabled
                state.voice.enabled = enabled
            }))
            toggle("Speak Buddy replies aloud", Binding(get: { state.prefs.speakReplies }, set: { state.prefs.speakReplies = $0 }))
            note(state.voice.statusMessage)
            if state.prefs.micKeyPushToTalk && (!state.voice.isKeyTapActive || !state.voice.micAuthorized || !state.voice.speechAuthorized) {
                HStack(spacing: 6) {
                    if !state.voice.isKeyTapActive {
                        Button("Open Accessibility") { state.hud.requestAccessibilityForHUDSuppression() }
                    }
                    if !state.voice.micAuthorized || !state.voice.speechAuthorized {
                        Button("Enable Mic & Speech") { state.voice.requestVoicePermissions() }
                    }
                    Button("Recheck") {
                        state.hud.recheckAccessibility()
                        state.voice.recheckAccessibilityAndPermissions()
                    }
                }
                .controlSize(.small)
            }
            if state.prefs.aiProvider == .lapisCrew {
                note("Auto ranks routes by response speed and failures. Models marked Unverified are configured in Crew but have not passed a live availability check.")
            }
            HStack {
                note(state.modelScanner.hardwareSummary)
                Spacer()
                Button(state.modelScanner.isScanning ? "Scanning…" : "Scan machine") { state.scanModels() }.disabled(state.modelScanner.isScanning)
                Button("Choose folder") { chooseModelFolder() }
            }.controlSize(.small)
            note(state.modelScanner.scanMessage)
            if state.modelScanner.isScanning { ProgressView().progressViewStyle(.linear).tint(accent) }
            note("Recommended: Ornith 1.5 9B Q4 on 16+ GB Macs. Aim for 32K context and 10 tok/s; measure on your hardware.")
            Link("Get Ornith GGUF", destination: URL(string: "https://huggingface.co/ornith-ai/Ornith-1.5-9B-GGUF")!).font(.system(size: 11))
            ForEach(state.modelScanner.discoveredModels.filter { $0.filePath != nil }) { model in
                Button { state.prefs.automaticBuddyRouting = false; state.prefs.selectDiscoveredModel(model) } label: {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: state.prefs.localModelPath == model.filePath ? "checkmark.circle.fill" : "circle").foregroundStyle(accent)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(model.name).font(.system(size: 11, weight: .medium)).lineLimit(2)
                            Text("\(model.source) · \(model.sizeLabel ?? "")").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(7)
                    .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                }.buttonStyle(.plain).help(model.filePath ?? "")
            }
            Divider()
            Picker("llama.cpp runtime", selection: Binding(get: { state.prefs.localServerPath }, set: { state.prefs.localServerPath = $0 })) {
                Text("Choose a runtime").tag("")
                ForEach(state.modelScanner.serverBinaries, id: \.self) { Text($0.replacingOccurrences(of: NSHomeDirectory(), with: "~")).tag($0) }
            }.font(.system(size: 11))
            field("Server endpoint", text: Binding(get: { state.prefs.aiEndpoint }, set: { state.prefs.aiEndpoint = $0 }))
            Picker("Maximum context", selection: Binding(get: { state.prefs.localContext }, set: { state.prefs.localContext = $0 })) {
                Text("32K").tag(32768); Text("64K").tag(65536); Text("100K").tag(102400); Text("200K").tag(204800)
            }.font(.system(size: 11))
            note("Context effort by mode (low / med / high): Assistant 8K / 16K / 32K, Concise 32K / 64K / 100K, Coder 32K / 100K / 200K. /effort overrides this per conversation for Local and Lapis API models. Local models are capped by the model's context length and available RAM.")
            Picker("Release local memory after", selection: Binding(get: { state.prefs.localIdleSeconds }, set: { state.prefs.localIdleSeconds = $0 })) {
                Text("1 minute idle").tag(60.0); Text("5 minutes idle").tag(300.0); Text("15 minutes idle").tag(900.0)
            }.font(.system(size: 11))
            note(LocalModelRuntime.shared.status)
            Button("Unload Buddy's local model") { LocalModelRuntime.shared.unload() }.controlSize(.small)
            note("Models start only when you send. Compatible llama.cpp runtimes sleep after 60 seconds and resume on the next request. Buddy unloads only processes it started.")
        }
    }
    private var home: some View {
        VStack(alignment: .leading, spacing: 10) {
            note("Choose any mix of quick actions or live tile widgets (Calendar, Reminders, Gmail, GitHub). Tap a live widget tile on Home to view details, join meetings, or check off reminders.")
            ForEach(0..<4, id: \.self) { slot in
                Picker("Home tile \(slot + 1)", selection: Binding(get: { state.prefs.homeActions[slot] }, set: { state.prefs.setHomeAction($0, at: slot) })) {
                    ForEach(HomeActionKind.allCases) { Text($0.isLiveWidget ? "\($0.rawValue) (Live Widget)" : $0.rawValue).tag($0) }
                }.font(.system(size: 11))
            }
        }
    }
    private var audio: some View {
        VStack(alignment: .leading, spacing: 11) {
            subheading("Media player")
            Button("Enable player access") { state.audio.requestMediaAccess() }.controlSize(.small)
            note(state.audio.detectionNote)
            Divider().overlay(.white.opacity(0.1))
            toggle("Detect sound from other apps", Binding(get: { state.audio.detectAllAppSound }, set: { state.audio.setAllAppSoundDetection($0) }))
            note(state.audio.soundDetectionStatus)
            if state.audio.detectAllAppSound {
                HStack {
                    Button("Retry sound detection") { state.audio.setAllAppSoundDetection(false); state.audio.setAllAppSoundDetection(true) }
                    Link("Audio permissions", destination: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")!)
                }.font(.system(size: 11)).controlSize(.small)
            }
            Divider().overlay(.white.opacity(0.1))
            subheading("Now Playing card")
            toggle("Show album art", Binding(get: { state.prefs.audioShowArtwork }, set: { state.prefs.audioShowArtwork = $0 }))
            if state.prefs.audioShowArtwork {
                Picker("Album art size", selection: Binding(get: { state.prefs.audioArtworkSize }, set: { state.prefs.audioArtworkSize = $0 })) {
                    ForEach(AudioArtworkSize.allCases) { Text($0.rawValue).tag($0) }
                }.font(.system(size: 11))
            }
            toggle("Show equalizer bars", Binding(get: { state.prefs.audioShowEqualizer }, set: { state.prefs.audioShowEqualizer = $0 }))
            toggle("Show timeline and progress", Binding(get: { state.prefs.audioShowTimeline }, set: { state.prefs.audioShowTimeline = $0 }))
            toggle("Show playback controls", Binding(get: { state.prefs.audioShowPlaybackControls }, set: { state.prefs.audioShowPlaybackControls = $0 }))
            toggle("Tint card with album art color", Binding(get: { state.prefs.audioUseArtworkTint }, set: { state.prefs.audioUseArtworkTint = $0 }))
            Divider().overlay(.white.opacity(0.1))
            subheading("Audio controls")
            toggle("Output device switcher", Binding(get: { state.prefs.audioShowOutputSwitcher }, set: { state.prefs.audioShowOutputSwitcher = $0 }))
            toggle("Input microphone switcher", Binding(get: { state.prefs.audioShowInputSwitcher }, set: { state.prefs.audioShowInputSwitcher = $0 }))
            toggle("Volume slider", Binding(get: { state.prefs.audioShowVolumeSlider }, set: { state.prefs.audioShowVolumeSlider = $0 }))
            toggle("Mute and microphone buttons", Binding(get: { state.prefs.audioShowMuteButtons }, set: { state.prefs.audioShowMuteButtons = $0 }))
            Button("Reset audio page to defaults") { resetAudioPage() }.controlSize(.small)
        }
        .buttonStyle(.bordered)
    }
    private func resetAudioPage() {
        state.prefs.audioShowArtwork = true
        state.prefs.audioArtworkSize = .medium
        state.prefs.audioShowEqualizer = true
        state.prefs.audioShowTimeline = true
        state.prefs.audioUseArtworkTint = true
        state.prefs.audioShowOutputSwitcher = true
        state.prefs.audioShowInputSwitcher = true
        state.prefs.audioShowVolumeSlider = true
        state.prefs.audioShowPlaybackControls = true
        state.prefs.audioShowMuteButtons = true
    }
    private var calendarSettings: some View {
        VStack(alignment: .leading, spacing: 11) {
            subheading("Layout")
            toggle("Show Calendar column", Binding(get: { state.prefs.calendarShowEvents }, set: { state.prefs.calendarShowEvents = $0 }))
            toggle("Show Reminders column", Binding(get: { state.prefs.calendarShowReminders }, set: { state.prefs.calendarShowReminders = $0 }))
            toggle("Compact rows", Binding(get: { state.prefs.calendarDenseRows }, set: { state.prefs.calendarDenseRows = $0 }))
            Divider().overlay(.white.opacity(0.1))
            subheading("Calendar")
            note(state.calendar.statusMessage)
            note("Buddy's calendar tools and the Calendar page use the built-in calendar when Apple Calendar is not connected.")
            HStack(spacing: 6) {
                if !state.calendar.isAuthorized {
                    Button("Connect Calendar") { state.calendar.requestAccess() }
                    Button("Calendar Settings") { state.calendar.openCalendarSettings() }
                } else {
                    Button("Refresh Events") { state.calendar.refresh() }
                }
            }.controlSize(.small)
            Picker("Show events for", selection: Binding(get: { state.prefs.calendarLookAheadHours }, set: { state.prefs.calendarLookAheadHours = $0; state.calendar.refresh() })) {
                Text("Next 4 hours").tag(4)
                Text("Next 8 hours").tag(8)
                Text("Next 14 hours").tag(14)
            }.font(.system(size: 11))
            toggle("Include events already in progress", Binding(get: { state.prefs.calendarIncludeOngoing }, set: { state.prefs.calendarIncludeOngoing = $0; state.calendar.refresh() }))
            toggle("Show join buttons", Binding(get: { state.prefs.calendarShowJoinButtons }, set: { state.prefs.calendarShowJoinButtons = $0 }))
            toggle("Use 24-hour time", Binding(get: { state.prefs.calendarUse24Hour }, set: { state.prefs.calendarUse24Hour = $0 }))
            toggle("Next-Up meeting wing countdown", Binding(get: { state.prefs.enableCalendarWing }, set: { state.prefs.enableCalendarWing = $0 }))
            Divider().overlay(.white.opacity(0.1))
            subheading("Reminders")
            note(state.reminders.statusMessage)
            note("Buddy's reminder tools and the Reminders page use built-in reminders when Apple Reminders is not connected.")
            HStack(spacing: 6) {
                if !state.reminders.isAuthorized {
                    Button("Connect Reminders") { state.reminders.requestAccess() }
                    Button("Reminders Settings") { state.reminders.openRemindersSettings() }
                } else {
                    Button("Refresh Reminders") { state.reminders.refresh() }
                }
            }.controlSize(.small)
            Picker("Show up to", selection: Binding(get: { state.prefs.remindersFetchLimit }, set: { state.prefs.remindersFetchLimit = $0; state.reminders.refresh() })) {
                Text("10 reminders").tag(10)
                Text("20 reminders").tag(20)
                Text("40 reminders").tag(40)
            }.font(.system(size: 11))
            toggle("Show due dates", Binding(get: { state.prefs.calendarShowReminderDue }, set: { state.prefs.calendarShowReminderDue = $0 }))
            Button("Reset calendar page to defaults") { resetCalendarPage() }.controlSize(.small)
        }
        .buttonStyle(.bordered)
    }
    private func resetCalendarPage() {
        state.prefs.calendarShowEvents = true
        state.prefs.calendarShowReminders = true
        state.prefs.calendarShowJoinButtons = true
        state.prefs.calendarUse24Hour = false
        state.prefs.calendarIncludeOngoing = true
        state.prefs.calendarLookAheadHours = 14
        state.prefs.calendarDenseRows = false
        state.prefs.calendarShowReminderDue = true
        state.prefs.remindersFetchLimit = 40
        state.prefs.enableCalendarWing = true
        state.calendar.refresh()
    }
    private var clipboardSettings: some View {
        VStack(alignment: .leading, spacing: 11) {
            subheading("Capture")
            toggle("Capture copied text and images", Binding(get: { state.clipboard.isCaptureEnabled }, set: { state.clipboard.setCaptureEnabled($0) }))
            note("When off, the Clipboard page stops adding new items. Existing items stay until you clear them.")
            HStack(spacing: 6) {
                Button("Clear unpinned") { state.clipboard.clearUnpinned() }
                Button("Capture current clipboard") { state.clipboard.captureCurrentNow() }
            }.controlSize(.small)
            Divider().overlay(.white.opacity(0.1))
            subheading("Page layout")
            Picker("Grid columns", selection: Binding(get: { state.prefs.clipboardColumns }, set: { state.prefs.clipboardColumns = $0 })) {
                Text("1 column").tag(1)
                Text("2 columns").tag(2)
                Text("3 columns").tag(3)
            }.font(.system(size: 11))
            Picker("History size", selection: Binding(get: { state.prefs.clipboardMaxEntries }, set: { state.prefs.clipboardMaxEntries = $0; state.clipboard.applyPreferences() })) {
                Text("12 items").tag(12)
                Text("24 items").tag(24)
                Text("36 items").tag(36)
                Text("72 items").tag(72)
            }.font(.system(size: 11))
            toggle("Compact tiles", Binding(get: { state.prefs.clipboardCompactTiles }, set: { state.prefs.clipboardCompactTiles = $0 }))
            Divider().overlay(.white.opacity(0.1))
            subheading("Item types")
            toggle("Show text and links", Binding(get: { state.prefs.clipboardShowText }, set: { state.prefs.clipboardShowText = $0 }))
            toggle("Show images", Binding(get: { state.prefs.clipboardShowImages }, set: { state.prefs.clipboardShowImages = $0 }))
            note("Pinned items stay at the top and are kept when you clear unpinned items.")
            Button("Reset clipboard page to defaults") { resetClipboardPage() }.controlSize(.small)
        }
        .buttonStyle(.bordered)
    }
    private func resetClipboardPage() {
        state.prefs.clipboardMaxEntries = 36
        state.prefs.clipboardShowText = true
        state.prefs.clipboardShowImages = true
        state.prefs.clipboardColumns = 2
        state.prefs.clipboardCompactTiles = false
        state.clipboard.setCaptureEnabled(true)
    }
    private var filesSettings: some View {
        VStack(alignment: .leading, spacing: 11) {
            subheading("Layout")
            Picker("Open with pane", selection: Binding(get: { state.prefs.filesDefaultPane }, set: { state.prefs.filesDefaultPane = $0 })) {
                ForEach(FilesDefaultPane.allCases) { Text($0.rawValue).tag($0) }
            }.font(.system(size: 11))
            toggle("Show Cache column", Binding(get: { state.prefs.filesShowCache }, set: { state.prefs.filesShowCache = $0 }))
            toggle("Show AirDrop all button", Binding(get: { state.prefs.filesShowAirDrop }, set: { state.prefs.filesShowAirDrop = $0 }))
            toggle("Compact cache cards", Binding(get: { state.prefs.filesCompactCards }, set: { state.prefs.filesCompactCards = $0 }))
            Divider().overlay(.white.opacity(0.1))
            subheading("Drop folders")
            note("Folders appear on the Files page. Drop files on them to move or trash files.")
            ForEach(state.dropFolders.folders) { folder in
                HStack(spacing: 8) {
                    Image(systemName: folder.icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 16)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(folder.name).font(.system(size: 11, weight: .medium))
                        Text(folder.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                            .font(.system(size: 9.5))
                            .foregroundStyle(.white.opacity(0.45))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Button { state.dropFolders.remove(folder) } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .help("Remove \(folder.name)")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            }
            HStack(spacing: 6) {
                Button("Add folder") { state.dropFolders.addCustomFolder() }
                Button("Reset folders") { state.dropFolders.resetDefaults() }
                Button("Reset files page to defaults") { resetFilesPage() }
            }.controlSize(.small)
        }
        .buttonStyle(.bordered)
    }
    private func resetFilesPage() {
        state.prefs.filesDefaultPane = .folders
        state.prefs.filesShowCache = true
        state.prefs.filesShowAirDrop = true
        state.prefs.filesCompactCards = false
    }
    private var moreSettings: some View {
        VStack(alignment: .leading, spacing: 11) {
            subheading("Scratchpad")
            Picker("Editor text size", selection: Binding(get: { state.prefs.moreScratchFontSize }, set: { state.prefs.moreScratchFontSize = $0 })) {
                Text("Small").tag(10.0)
                Text("Medium").tag(12.0)
                Text("Large").tag(15.0)
                Text("Extra large").tag(18.0)
            }.font(.system(size: 11))
            toggle("Monospaced editor text", Binding(get: { state.prefs.moreScratchMonospaced }, set: { state.prefs.moreScratchMonospaced = $0 }))
            Divider().overlay(.white.opacity(0.1))
            subheading("Timer")
            ForEach(0..<3, id: \.self) { index in
                Picker("Timer preset \(index + 1)", selection: Binding(
                    get: { state.prefs.moreTimerPresets.indices.contains(index) ? state.prefs.moreTimerPresets[index] : [5, 15, 25][index] },
                    set: { state.prefs.setMoreTimerPreset(at: index, minutes: $0) }
                )) {
                    ForEach([1, 3, 5, 10, 15, 20, 25, 30, 45, 60], id: \.self) { minutes in
                        Text("\(minutes) min").tag(minutes)
                    }
                }.font(.system(size: 11))
            }
            Divider().overlay(.white.opacity(0.1))
            subheading("Mirror")
            toggle("Open More page with Mirror", Binding(get: { state.prefs.moreShowMirrorOnOpen }, set: { state.prefs.moreShowMirrorOnOpen = $0 }))
            note("Mirror uses the camera only while the Mirror panel is open.")
            Button("Reset More page to defaults") { resetMorePage() }.controlSize(.small)
        }
        .buttonStyle(.bordered)
    }
    private func resetMorePage() {
        state.prefs.moreScratchFontSize = 12
        state.prefs.moreScratchMonospaced = false
        state.prefs.moreTimerPresets = [5, 15, 25]
        state.prefs.moreShowMirrorOnOpen = false
    }
    private var tabs: some View {
        VStack(alignment: .leading, spacing: 8) {
            note("Choose which buttons appear at the top of the notch. Home and Calendar are always shown.")
            ForEach(BuddyTab.mainTabs) { tab in
                HStack(spacing: 8) {
                    Image(systemName: tab.icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 16)
                    Text(tab.rawValue)
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer(minLength: 0)
                    if BuddyTab.permanentTabs.contains(tab) {
                        Text("Always on")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.45))
                    } else {
                        Toggle("", isOn: Binding(
                            get: { state.prefs.visibleMainTabs.contains(tab) },
                            set: { isOn in
                                if isOn != state.prefs.visibleMainTabs.contains(tab) {
                                    state.prefs.toggleTab(tab)
                                }
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            }
            note("Shortcuts: ⌥Space toggle · ⌥⇧V clipboard · ⌥⇧B selection actions · Hold F5 mic key for voice.")
        }
    }
    private var wings: some View {
        VStack(alignment: .leading, spacing: 12) {
            toggle("Show activity wings", Binding(get: { state.prefs.showWings }, set: { state.prefs.showWings = $0 }))
            toggle("Animate Buddy in left wing while active", Binding(get: { state.prefs.showBuddyInLeftWing }, set: { state.prefs.showBuddyInLeftWing = $0 }))
            toggle("Scroll over notch for volume (⌥ brightness)", Binding(get: { state.prefs.enableNotchScroll }, set: { state.prefs.enableNotchScroll = $0 }))
            toggle("Hardware pills (Power, AirPods, Caps Lock)", Binding(get: { state.prefs.enableHardwarePills }, set: { state.prefs.enableHardwarePills = $0; state.pills.enableHardwarePills = $0 }))
            toggle("Live Downloads tray pill", Binding(get: { state.prefs.enableDownloadsPill }, set: { state.prefs.enableDownloadsPill = $0; state.pills.enableDownloadsPill = $0 }))
            toggle("Show system telemetry", Binding(get: { state.prefs.showTelemetry }, set: { state.prefs.showTelemetry = $0 }))
            Divider().overlay(.white.opacity(0.1))
            toggle("Calendar Next-Up meeting wing", Binding(get: { state.prefs.enableCalendarWing }, set: { state.prefs.enableCalendarWing = $0 }))
            note(state.calendar.statusMessage)
            HStack(spacing: 6) {
                if !state.calendar.isAuthorized {
                    Button("Connect Calendar") { state.calendar.requestAccess() }
                    Button("Calendar Settings") { state.calendar.openCalendarSettings() }
                } else {
                    Button("Refresh Events") { state.calendar.refresh() }
                }
            }.controlSize(.small)
            Divider().overlay(.white.opacity(0.1))
            Picker("Volume & brightness indicators", selection: Binding(get: { state.prefs.enableHUDs }, set: { state.prefs.enableHUDs = $0; state.hud.enabled = $0 })) {
                Text("macOS system").tag(false)
                Text("NotchBuddy").tag(true)
            }.font(.system(size: 11))
            note(state.prefs.enableHUDs && state.hud.isInterceptingNativeHUD ? "NotchBuddy handles media keys. The macOS indicators are suppressed." : "macOS handles media keys and displays its system indicators.")
            if state.prefs.enableHUDs && !state.hud.isInterceptingNativeHUD {
                note(state.hud.accessibilityStatus)
                Text(state.hud.runningAppPath).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55)).textSelection(.enabled)
                if !state.hud.hasAccessibilityPermission {
                    note("If NotchBuddy is already enabled there, remove the old row and add this copy from Applications. macOS needs your approval for the corrected app identity once.")
                }
                HStack {
                    Button("Open Accessibility") { state.hud.requestAccessibilityForHUDSuppression() }
                    Button("Show this copy") { state.hud.revealRunningApp() }
                    Button("Recheck") { state.hud.recheckAccessibility() }
                }.controlSize(.small)
            }
            note("Left wing shows animated Buddy while actively working, plus mic mute and steaming Keep Awake side by side. Right wing shows live Buddy progress.")
        }
    }
    private var updateStatusText: String {
        switch state.updater.status {
        case .idle: return "Not checked yet."
        case .checking: return "Checking for updates…"
        case .upToDate: return "You are on the latest version."
        case .available(let release): return "Version \(release.version) is available."
        case .downloading: return "Downloading update…"
        case .installing: return "Installing update. NotchBuddy will relaunch."
        case .failed(let message): return "Update check failed: \(message)"
        }
    }
    private var updateStatusColor: Color {
        switch state.updater.status {
        case .upToDate, .available: return .green
        case .failed: return .orange
        case .checking, .downloading, .installing: return accent
        case .idle: return .white.opacity(0.55)
        }
    }
    private var general: some View {
        VStack(alignment: .leading, spacing: 11) {
            subheading("Updates")
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("NotchBuddy \(state.updater.currentVersion)").font(.system(size: 12, weight: .semibold))
                    Text(updateStatusText).font(.system(size: 10.5)).foregroundStyle(updateStatusColor).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if let release = state.updater.availableRelease {
                    Button("Install v\(release.version)") { state.updater.installAvailableUpdate() }
                } else {
                    Button("Check for updates") { state.updater.checkForUpdates() }
                        .disabled(state.updater.status == .checking || state.updater.status == .downloading || state.updater.status == .installing)
                }
            }
            .controlSize(.small)
            if state.updater.status == .downloading || state.updater.status == .installing {
                ProgressView().progressViewStyle(.linear).tint(accent)
            }
            if let release = state.updater.availableRelease {
                VStack(alignment: .leading, spacing: 4) {
                    Text("What's new in v\(release.version)").font(.system(size: 11, weight: .semibold))
                    if release.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        note("Open the release page for details.")
                    } else {
                        Text(release.notes)
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.62))
                            .lineLimit(10)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button("Open release page") { NSWorkspace.shared.open(release.releaseURL) }.controlSize(.small)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            }
            toggle("Check for updates automatically", Binding(get: { state.updater.autoCheck }, set: { state.updater.autoCheck = $0 }))
            note("NotchBuddy checks GitHub Releases on launch and every 6 hours. Install downloads the update, replaces the app, and relaunches.")
            HStack(spacing: 6) {
                Button("Open releases") { NSWorkspace.shared.open(UpdateManager.releasesPageURL) }
                Button("Copy version") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(state.updater.currentVersion, forType: .string)
                }
            }.controlSize(.small)
            Divider().overlay(.white.opacity(0.1))
            subheading("About")
            note("Installed at \(Bundle.main.bundleURL.path)")
            note("Updates come from github.com/\(UpdateManager.githubOwner)/\(UpdateManager.githubRepo).")
        }
    }
    private var other: some View {
        VStack(alignment: .leading, spacing: 11) {
            subheading("Proactive helpers (opt-in)")
            toggle("Meeting starting soon", Binding(get: { state.prefs.proactiveMeetingAlert }, set: { state.prefs.proactiveMeetingAlert = $0 }))
            toggle("Reminder due now", Binding(get: { state.prefs.proactiveReminderAlert }, set: { state.prefs.proactiveReminderAlert = $0 }))
            toggle("Low battery (15% or less, unplugged)", Binding(get: { state.prefs.proactiveBatteryAlert }, set: { state.prefs.proactiveBatteryAlert = $0 }))
            note("NotchBuddy shows a small pill notice in the notch. Everything is checked on this Mac and can be turned off at any time.")
            Divider().overlay(.white.opacity(0.1))
            toggle("Open on hover", Binding(get: { state.prefs.hoverToOpen }, set: { state.prefs.hoverToOpen = $0 }))
            toggle("Follow active screen", Binding(get: { state.prefs.followActiveScreen }, set: { state.prefs.followActiveScreen = $0 }))
            toggle("Hide in fullscreen", Binding(get: { state.prefs.hideInFullscreen }, set: { state.prefs.hideInFullscreen = $0 }))
            toggle("Launch at login", Binding(get: { state.launchAtLogin }, set: { state.setLaunchAtLogin($0) }))
            HStack(spacing: 6) {
                Button("Test Notch Pill") {
                    state.isExpanded = false
                    state.pills.showCustomNotification(title: "Build Passed", subtitle: "0 errors · notchbuddy://notify", icon: "checkmark.circle.fill", tint: "green", duration: 3.5)
                }
                Button("Copy CLI Hook") {
                    let cmd = #"open "notchbuddy://notify?title=Build+Passed&subtitle=0+errors&icon=checkmark.circle.fill&tint=green""#
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(cmd, forType: .string)
                }
            }.controlSize(.small)
        }
    }
    private func chooseModelFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.allowsMultipleSelection = true
        panel.message = "Include model folders on this Mac or external disks."
        state.isPinned = true
        panel.begin { response in
            Task { @MainActor in
                if response == .OK {
                    for url in panel.urls where !state.prefs.modelSearchFolders.contains(url.path) { state.prefs.modelSearchFolders.append(url.path) }
                    state.scanModels()
                }
            }
        }
    }
}
