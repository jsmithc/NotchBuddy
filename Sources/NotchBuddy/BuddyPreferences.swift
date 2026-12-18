import SwiftUI
import Observation

enum BuddyTab: String, CaseIterable, Codable, Identifiable {
    case home = "Home"
    case calendar = "Calendar"
    case audio = "Audio"
    case clipboard = "Clipboard"
    case files = "Files"
    case buddy = "Buddy"
    case tools = "More"
    case settings = "Customize"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .calendar: return "calendar"
        case .audio: return "waveform"
        case .clipboard: return "doc.on.clipboard"
        case .files: return "folder.fill"
        case .buddy: return "pawprint.fill"
        case .tools: return "square.grid.2x2"
        case .settings: return "slider.horizontal.3"
        }
    }

    var shortTitle: String {
        switch self {
        case .home: return "Home"
        case .calendar: return "Cal"
        case .audio: return "Audio"
        case .clipboard: return "Clip"
        case .files: return "Files"
        case .buddy: return "Buddy"
        case .tools: return "More"
        case .settings: return "Edit"
        }
    }

    static var mainTabs: [BuddyTab] {
        [.home, .calendar, .audio, .clipboard, .files, .buddy, .tools]
    }

    /// Tabs that are always shown and cannot be hidden.
    static let permanentTabs: [BuddyTab] = [.home]
}

enum HomeActionKind: String, CaseIterable, Codable, Identifiable {
    case mute = "Mute"
    case screenshot = "Screenshot"
    case mirror = "Mirror"
    case sleep = "Sleep"
    case caffeine = "Keep Awake"
    case darkMode = "Dark Mode"
    case hideDesktop = "Desktop"
    case muteMic = "Mute Mic"
    case calendar = "Calendar"
    case reminders = "Reminders"
    case gmail = "Gmail"
    case github = "GitHub"
    case resumeChat = "Last Conversation"
    case help = "Help"

    var id: String { rawValue }

    static func fromStored(_ raw: String) -> HomeActionKind? {
        HomeActionKind(rawValue: raw == "Last Chat" ? "Last Conversation" : raw)
    }

    var icon: String {
        switch self {
        case .mute: return "speaker.wave.2.fill"
        case .screenshot: return "viewfinder"
        case .mirror: return "camera.viewfinder"
        case .sleep: return "moon.fill"
        case .caffeine: return "cup.and.saucer.fill"
        case .darkMode: return "circle.lefthalf.filled"
        case .hideDesktop: return "macwindow"
        case .muteMic: return "mic.fill"
        case .calendar: return "calendar"
        case .reminders: return "checklist"
        case .gmail: return "envelope.fill"
        case .github: return "chevron.left.forwardslash.chevron.right"
        case .resumeChat: return "bubble.left.fill"
        case .help: return "questionmark.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .mute: return .blue
        case .screenshot: return .cyan
        case .mirror: return .green
        case .sleep: return .indigo
        case .caffeine: return .orange
        case .darkMode: return .purple
        case .hideDesktop: return .teal
        case .muteMic: return .pink
        case .calendar: return .cyan
        case .reminders: return .orange
        case .gmail: return .red
        case .github: return .purple
        case .resumeChat: return .purple
        case .help: return .blue
        }
    }

    var isLiveWidget: Bool {
        switch self {
        case .calendar, .reminders, .gmail, .github: return true
        default: return false
        }
    }

    static let defaultFour: [HomeActionKind] = [.mute, .screenshot, .mirror, .sleep]
}

enum BuddyAccent: String, CaseIterable, Identifiable {
    case blue = "Blue"
    case purple = "Purple"
    case orange = "Orange"
    case green = "Green"
    case pink = "Pink"
    case cyan = "Cyan"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .blue: return Color(red: 0.20, green: 0.56, blue: 1.00)
        case .purple: return Color(red: 0.68, green: 0.42, blue: 1.00)
        case .orange: return Color(red: 1.00, green: 0.58, blue: 0.12)
        case .green: return Color(red: 0.22, green: 0.80, blue: 0.42)
        case .pink: return Color(red: 1.00, green: 0.30, blue: 0.54)
        case .cyan: return Color(red: 0.20, green: 0.82, blue: 0.96)
        }
    }
}

enum BuddyWidthPreset: String, CaseIterable, Identifiable {
    case compact = "Compact"
    case standard = "Standard"
    case wide = "Wide"

    var id: String { rawValue }

    var width: CGFloat {
        switch self {
        case .compact: return 540
        case .standard: return 620
        case .wide: return 700
        }
    }

    var height: CGFloat {
        switch self {
        case .compact: return 244
        case .standard: return 266
        case .wide: return 288
        }
    }
}

enum AudioArtworkSize: String, CaseIterable, Identifiable {
    case small = "Small"
    case medium = "Medium"
    case large = "Large"

    var id: String { rawValue }

    var side: CGFloat {
        switch self {
        case .small: return 88
        case .medium: return 114
        case .large: return 136
        }
    }
}

enum FilesDefaultPane: String, CaseIterable, Identifiable {
    case folders = "Folders"
    case actions = "Actions"

    var id: String { rawValue }
}

enum WebAgentService: String, CaseIterable, Identifiable {
    case chatgpt = "ChatGPT"
    case claude = "Claude"
    case gemini = "Gemini"

    var id: String { rawValue }

    var signInURL: URL {
        switch self {
        case .chatgpt: return URL(string: "https://chatgpt.com")!
        case .claude: return URL(string: "https://claude.ai")!
        case .gemini: return URL(string: "https://gemini.google.com/app")!
        }
    }

    func promptURL(for prompt: String) -> URL {
        let encoded = prompt.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        switch self {
        case .chatgpt: return URL(string: "https://chatgpt.com/?q=\(encoded)") ?? signInURL
        case .claude: return URL(string: "https://claude.ai/new?q=\(encoded)") ?? signInURL
        case .gemini: return signInURL
        }
    }
}

enum AIProviderKind: String, CaseIterable, Identifiable {
    case local = "Local"
    case lapis = "Lapis"
    case lapisCrew = "Lapis Crew"
    case webBrowser = "Browser"
    case openAICompatible = "OpenAI"
    case anthropic = "Claude"
    case gemini = "Gemini"

    var id: String { rawValue }

    static let recommendedModelName = "ornith-1.5-9b-64k"
    static let recommendedModelNote = "32K+ context · target 10+ tok/s; speed depends on your Mac"

    var displayName: String {
        switch self {
        case .local: return "Local"
        case .lapis: return "Lapis API"
        case .lapisCrew: return "Crew API"
        case .webBrowser: return "Browser"
        case .openAICompatible: return "OpenAI"
        case .anthropic: return "Claude"
        case .gemini: return "Gemini"
        }
    }

    var routeDescription: String {
        switch self {
        case .local: return "On-device models on this Mac"
        case .lapis: return "Lapis Desktop models (Ornith 1.5 9B, GPT-OSS 20B)"
        case .lapisCrew: return "Multi-API routing & strong frontier models"
        case .webBrowser: return "Open ChatGPT, Claude, or Gemini in browser"
        case .openAICompatible: return "ChatGPT account or OpenAI API key"
        case .anthropic: return "Anthropic Claude API"
        case .gemini: return "Google Gemini API"
        }
    }

    var defaultModel: String {
        switch self {
        case .local: return AIProviderKind.recommendedModelName
        case .lapis: return "ornith-1.5-9b-64k"
        case .lapisCrew: return "auto"
        case .webBrowser: return "ChatGPT"
        case .openAICompatible: return "gpt-4o-mini"
        case .anthropic: return "claude-sonnet-4-20250514"
        case .gemini: return "gemini-2.5-flash"
        }
    }

    var defaultEndpoint: String {
        switch self {
        case .local: return "http://localhost:11434/v1/chat/completions"
        case .lapis: return "https://lapis.im/v1/local/chat/completions"
        case .lapisCrew: return "https://lapis.im/api/crew/v1/chat/completions"
        case .webBrowser: return "https://chatgpt.com"
        case .openAICompatible: return "https://api.openai.com/v1/chat/completions"
        case .anthropic: return "https://api.anthropic.com/v1/messages"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta/models"
        }
    }

    var apiKeyConsoleURL: URL? {
        switch self {
        case .openAICompatible: return URL(string: "https://platform.openai.com/api-keys")
        case .anthropic: return URL(string: "https://console.anthropic.com/settings/keys")
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")
        default: return nil
        }
    }

    var isOpenAICompatible: Bool {
        switch self {
        case .local, .lapis, .lapisCrew, .openAICompatible: return true
        default: return false
        }
    }
}

@MainActor
@Observable
final class BuddyPreferences {
    var hoverToOpen: Bool {
        didSet { UserDefaults.standard.set(hoverToOpen, forKey: "nb.hoverToOpen") }
    }
    var showWings: Bool {
        didSet { UserDefaults.standard.set(showWings, forKey: "nb.showWings") }
    }
    var enableHUDs: Bool {
        didSet { UserDefaults.standard.set(enableHUDs, forKey: "nb.enableHUDs") }
    }
    var showTelemetry: Bool {
        didSet { UserDefaults.standard.set(showTelemetry, forKey: "nb.showTelemetry") }
    }
    var showBuddyInLeftWing: Bool {
        didSet { UserDefaults.standard.set(showBuddyInLeftWing, forKey: "nb.showBuddyInLeftWing") }
    }
    var micKeyPushToTalk: Bool {
        didSet { UserDefaults.standard.set(micKeyPushToTalk, forKey: "nb.micKeyPushToTalk") }
    }
    var enableHardwarePills: Bool {
        didSet { UserDefaults.standard.set(enableHardwarePills, forKey: "nb.enableHardwarePills") }
    }
    var enableDownloadsPill: Bool {
        didSet { UserDefaults.standard.set(enableDownloadsPill, forKey: "nb.enableDownloadsPill") }
    }
    var enableNotchScroll: Bool {
        didSet { UserDefaults.standard.set(enableNotchScroll, forKey: "nb.enableNotchScroll") }
    }
    var enableCalendarWing: Bool {
        didSet { UserDefaults.standard.set(enableCalendarWing, forKey: "nb.enableCalendarWing") }
    }
    var proactiveMeetingAlert: Bool {
        didSet { UserDefaults.standard.set(proactiveMeetingAlert, forKey: "nb.proactiveMeetingAlert") }
    }
    var proactiveReminderAlert: Bool {
        didSet { UserDefaults.standard.set(proactiveReminderAlert, forKey: "nb.proactiveReminderAlert") }
    }
    var proactiveBatteryAlert: Bool {
        didSet { UserDefaults.standard.set(proactiveBatteryAlert, forKey: "nb.proactiveBatteryAlert") }
    }
    var speakReplies: Bool {
        didSet { UserDefaults.standard.set(speakReplies, forKey: "nb.speakReplies") }
    }
    /// City used for the weather line in the Morning Brief. Empty means no weather.
    var briefWeatherCity: String {
        didSet { UserDefaults.standard.set(briefWeatherCity, forKey: "nb.briefWeatherCity") }
    }
    var followActiveScreen: Bool {
        didSet { UserDefaults.standard.set(followActiveScreen, forKey: "nb.followActiveScreen") }
    }
    var hideInFullscreen: Bool {
        didSet { UserDefaults.standard.set(hideInFullscreen, forKey: "nb.hideInFullscreen") }
    }
    var homeActions: [HomeActionKind] {
        didSet {
            UserDefaults.standard.set(homeActions.map(\.rawValue), forKey: "nb.homeActions")
        }
    }
    var accent: BuddyAccent {
        didSet { UserDefaults.standard.set(accent.rawValue, forKey: "nb.accent") }
    }
    var widthPreset: BuddyWidthPreset {
        didSet { UserDefaults.standard.set(widthPreset.rawValue, forKey: "nb.widthPreset") }
    }
    var enabledTabs: Set<BuddyTab> {
        didSet {
            let raw = enabledTabs.map(\.rawValue)
            UserDefaults.standard.set(raw, forKey: "nb.enabledTabs")
        }
    }
    var automaticBuddyRouting = UserDefaults.standard.object(forKey: "nb.automaticBuddyRouting") as? Bool ?? true {
        didSet { UserDefaults.standard.set(automaticBuddyRouting, forKey: "nb.automaticBuddyRouting") }
    }
    var aiProvider: AIProviderKind {
        didSet { UserDefaults.standard.set(aiProvider.rawValue, forKey: "nb.aiProvider") }
    }
    var webAgent: WebAgentService {
        didSet { UserDefaults.standard.set(webAgent.rawValue, forKey: "nb.webAgent") }
    }
    var aiEndpoint: String {
        didSet { UserDefaults.standard.set(aiEndpoint, forKey: "nb.aiEndpoint") }
    }
    var aiModel: String {
        didSet { UserDefaults.standard.set(aiModel, forKey: "nb.aiModel") }
    }
    private var credentialRevision = 0
    func credentialsChanged() { credentialRevision += 1 }
    var aiApiKey: String {
        get { _ = credentialRevision; return CredentialStore.read(aiProvider == .lapisCrew ? "Lapis" : aiProvider.rawValue) ?? "" }
        set { CredentialStore.write(newValue, account: aiProvider == .lapisCrew ? "Lapis" : aiProvider.rawValue); credentialRevision += 1 }
    }
    var localModelPath: String = UserDefaults.standard.string(forKey: "nb.localModelPath") ?? "" {
        didSet { UserDefaults.standard.set(localModelPath, forKey: "nb.localModelPath") }
    }
    var localServerPath: String = UserDefaults.standard.string(forKey: "nb.localServerPath") ?? "" {
        didSet { UserDefaults.standard.set(localServerPath, forKey: "nb.localServerPath") }
    }
    var localContext: Int = UserDefaults.standard.integer(forKey: "nb.localContext") == 0 ? AgentContextBudget.defaultMaximumTokens : UserDefaults.standard.integer(forKey: "nb.localContext") {
        didSet { UserDefaults.standard.set(localContext, forKey: "nb.localContext") }
    }
    var localIdleSeconds: Double = UserDefaults.standard.object(forKey: "nb.localIdleSeconds") as? Double ?? 300 {
        didSet { UserDefaults.standard.set(localIdleSeconds, forKey: "nb.localIdleSeconds") }
    }
    var modelSearchFolders: [String] = UserDefaults.standard.stringArray(forKey: "nb.modelSearchFolders") ?? [] {
        didSet { UserDefaults.standard.set(modelSearchFolders, forKey: "nb.modelSearchFolders") }
    }
    var buddyIconName: String {
        if let style = activeCustomStyle {
            switch style.topFeature {
            case .catEars, .foxEars: return "cat"
            case .bunnyEars: return "hare"
            case .antenna: return "robot"
            case .flame: return "flame"
            default: return style.bodyShape == .cloud ? "cloud" : "orb"
            }
        }
        switch buddyPetKind {
        case .moon: return "moon"
        case .orb: return "orb"
        case .cat: return "cat"
        case .pup: return "dog"
        case .spirit: return "ghost"
        case .bot: return "robot"
        case .drake: return "drake"
        case .owl: return "owl"
        }
    }
    var buddyPetKind: BuddyPetKind {
        didSet { UserDefaults.standard.set(buddyPetKind.rawValue, forKey: "nb.buddyPetKind") }
    }
    var buddyAccessory: BuddyAccessory {
        didSet { UserDefaults.standard.set(buddyAccessory.rawValue, forKey: "nb.buddyAccessory") }
    }
    var buddyPetColor: BuddyPetColor {
        didSet { UserDefaults.standard.set(buddyPetColor.rawValue, forKey: "nb.buddyPetColor") }
    }
    var buddyName: String {
        didSet { UserDefaults.standard.set(buddyName, forKey: "nb.buddyName") }
    }
    var hasNamedBuddy: Bool {
        didSet { UserDefaults.standard.set(hasNamedBuddy, forKey: "nb.hasNamedBuddy") }
    }
    var customBuddyStyles: [CustomBuddyStyle] {
        didSet {
            if let data = try? JSONEncoder().encode(customBuddyStyles) {
                UserDefaults.standard.set(data, forKey: "nb.customBuddyStyles")
            }
        }
    }
    var activeCustomStyleID: UUID? {
        didSet {
            UserDefaults.standard.set(activeCustomStyleID?.uuidString ?? "", forKey: "nb.activeCustomStyleID")
        }
    }
    var scratchpadText: String {
        didSet { UserDefaults.standard.set(scratchpadText, forKey: "nb.scratchpad") }
    }

    // Audio page customization
    var audioShowArtwork: Bool {
        didSet { UserDefaults.standard.set(audioShowArtwork, forKey: "nb.audioShowArtwork") }
    }
    var audioArtworkSize: AudioArtworkSize {
        didSet { UserDefaults.standard.set(audioArtworkSize.rawValue, forKey: "nb.audioArtworkSize") }
    }
    var audioShowEqualizer: Bool {
        didSet { UserDefaults.standard.set(audioShowEqualizer, forKey: "nb.audioShowEqualizer") }
    }
    var audioShowTimeline: Bool {
        didSet { UserDefaults.standard.set(audioShowTimeline, forKey: "nb.audioShowTimeline") }
    }
    var audioUseArtworkTint: Bool {
        didSet { UserDefaults.standard.set(audioUseArtworkTint, forKey: "nb.audioUseArtworkTint") }
    }
    var audioShowOutputSwitcher: Bool {
        didSet { UserDefaults.standard.set(audioShowOutputSwitcher, forKey: "nb.audioShowOutputSwitcher") }
    }
    var audioShowInputSwitcher: Bool {
        didSet { UserDefaults.standard.set(audioShowInputSwitcher, forKey: "nb.audioShowInputSwitcher") }
    }
    var audioShowVolumeSlider: Bool {
        didSet { UserDefaults.standard.set(audioShowVolumeSlider, forKey: "nb.audioShowVolumeSlider") }
    }
    var audioShowPlaybackControls: Bool {
        didSet { UserDefaults.standard.set(audioShowPlaybackControls, forKey: "nb.audioShowPlaybackControls") }
    }
    var audioShowMuteButtons: Bool {
        didSet { UserDefaults.standard.set(audioShowMuteButtons, forKey: "nb.audioShowMuteButtons") }
    }

    // Calendar page customization
    var calendarShowEvents: Bool {
        didSet { UserDefaults.standard.set(calendarShowEvents, forKey: "nb.calendarShowEvents") }
    }
    var calendarShowReminders: Bool {
        didSet { UserDefaults.standard.set(calendarShowReminders, forKey: "nb.calendarShowReminders") }
    }
    var calendarShowJoinButtons: Bool {
        didSet { UserDefaults.standard.set(calendarShowJoinButtons, forKey: "nb.calendarShowJoinButtons") }
    }
    var calendarUse24Hour: Bool {
        didSet { UserDefaults.standard.set(calendarUse24Hour, forKey: "nb.calendarUse24Hour") }
    }
    var calendarIncludeOngoing: Bool {
        didSet { UserDefaults.standard.set(calendarIncludeOngoing, forKey: "nb.calendarIncludeOngoing") }
    }
    var calendarLookAheadHours: Int {
        didSet { UserDefaults.standard.set(calendarLookAheadHours, forKey: "nb.calendarLookAheadHours") }
    }
    var calendarDenseRows: Bool {
        didSet { UserDefaults.standard.set(calendarDenseRows, forKey: "nb.calendarDenseRows") }
    }
    var calendarShowReminderDue: Bool {
        didSet { UserDefaults.standard.set(calendarShowReminderDue, forKey: "nb.calendarShowReminderDue") }
    }
    var remindersFetchLimit: Int {
        didSet { UserDefaults.standard.set(remindersFetchLimit, forKey: "nb.remindersFetchLimit") }
    }

    // Clipboard page customization
    var clipboardMaxEntries: Int {
        didSet { UserDefaults.standard.set(clipboardMaxEntries, forKey: "nb.clipboardMaxEntries") }
    }
    var clipboardShowText: Bool {
        didSet { UserDefaults.standard.set(clipboardShowText, forKey: "nb.clipboardShowText") }
    }
    var clipboardShowImages: Bool {
        didSet { UserDefaults.standard.set(clipboardShowImages, forKey: "nb.clipboardShowImages") }
    }
    var clipboardColumns: Int {
        didSet { UserDefaults.standard.set(clipboardColumns, forKey: "nb.clipboardColumns") }
    }
    var clipboardCompactTiles: Bool {
        didSet { UserDefaults.standard.set(clipboardCompactTiles, forKey: "nb.clipboardCompactTiles") }
    }

    // Files page customization
    var filesDefaultPane: FilesDefaultPane {
        didSet { UserDefaults.standard.set(filesDefaultPane.rawValue, forKey: "nb.filesDefaultPane") }
    }
    var filesShowCache: Bool {
        didSet { UserDefaults.standard.set(filesShowCache, forKey: "nb.filesShowCache") }
    }
    var filesShowAirDrop: Bool {
        didSet { UserDefaults.standard.set(filesShowAirDrop, forKey: "nb.filesShowAirDrop") }
    }
    var filesCompactCards: Bool {
        didSet { UserDefaults.standard.set(filesCompactCards, forKey: "nb.filesCompactCards") }
    }

    // More page customization
    var moreScratchFontSize: Double {
        didSet { UserDefaults.standard.set(moreScratchFontSize, forKey: "nb.moreScratchFontSize") }
    }
    var moreScratchMonospaced: Bool {
        didSet { UserDefaults.standard.set(moreScratchMonospaced, forKey: "nb.moreScratchMonospaced") }
    }
    var moreTimerPresets: [Int] {
        didSet { UserDefaults.standard.set(moreTimerPresets, forKey: "nb.moreTimerPresets") }
    }
    var moreShowMirrorOnOpen: Bool {
        didSet { UserDefaults.standard.set(moreShowMirrorOnOpen, forKey: "nb.moreShowMirrorOnOpen") }
    }

    init() {
        let d = UserDefaults.standard
        self.hoverToOpen = d.object(forKey: "nb.hoverToOpen") as? Bool ?? true
        self.showWings = d.object(forKey: "nb.showWings") as? Bool ?? true
        self.enableHUDs = d.object(forKey: "nb.enableHUDs") as? Bool ?? true
        self.showTelemetry = d.object(forKey: "nb.showTelemetry") as? Bool ?? false
        self.showBuddyInLeftWing = d.object(forKey: "nb.showBuddyInLeftWing") as? Bool ?? true
        self.micKeyPushToTalk = d.object(forKey: "nb.micKeyPushToTalk") as? Bool ?? true
        self.enableHardwarePills = d.object(forKey: "nb.enableHardwarePills") as? Bool ?? true
        self.enableDownloadsPill = d.object(forKey: "nb.enableDownloadsPill") as? Bool ?? true
        self.enableNotchScroll = d.object(forKey: "nb.enableNotchScroll") as? Bool ?? true
        self.enableCalendarWing = d.object(forKey: "nb.enableCalendarWing") as? Bool ?? true
        self.proactiveMeetingAlert = d.object(forKey: "nb.proactiveMeetingAlert") as? Bool ?? false
        self.proactiveReminderAlert = d.object(forKey: "nb.proactiveReminderAlert") as? Bool ?? false
        self.proactiveBatteryAlert = d.object(forKey: "nb.proactiveBatteryAlert") as? Bool ?? false
        self.speakReplies = d.object(forKey: "nb.speakReplies") as? Bool ?? false
        self.briefWeatherCity = d.string(forKey: "nb.briefWeatherCity") ?? ""
        self.followActiveScreen = d.object(forKey: "nb.followActiveScreen") as? Bool ?? false
        self.hideInFullscreen = d.object(forKey: "nb.hideInFullscreen") as? Bool ?? true
        if let savedActions = d.stringArray(forKey: "nb.homeActions") {
            let parsed = savedActions.compactMap(HomeActionKind.fromStored)
            self.homeActions = parsed.count == 4 ? parsed : HomeActionKind.defaultFour
        } else {
            self.homeActions = HomeActionKind.defaultFour
        }
        self.accent = BuddyAccent(rawValue: d.string(forKey: "nb.accent") ?? "") ?? .purple
        self.widthPreset = BuddyWidthPreset(rawValue: d.string(forKey: "nb.widthPreset") ?? "") ?? .standard

        if let savedTabs = d.stringArray(forKey: "nb.enabledTabs") {
            var parsed = Set(savedTabs.compactMap { raw -> BuddyTab? in
                if raw == "RAM Shelf" { return .files }
                if raw == "AI Chat" { return .buddy }
                return BuddyTab(rawValue: raw)
            })
            if !d.bool(forKey: "nb.migratedHomeTabV2") {
                parsed.insert(.home)
                d.set(true, forKey: "nb.migratedHomeTabV2")
                d.set(parsed.map(\.rawValue), forKey: "nb.enabledTabs")
            }
            if !d.bool(forKey: "nb.migratedBuddyTab") {
                parsed.insert(.buddy)
                d.set(true, forKey: "nb.migratedBuddyTab")
                d.set(parsed.map(\.rawValue), forKey: "nb.enabledTabs")
            }
            // Calendar used to be a permanent tab. Turn it on once for existing users,
            // then respect their choice so it can be hidden like the others.
            if !d.bool(forKey: "nb.migratedCalendarToggleable") {
                parsed.insert(.calendar)
                d.set(true, forKey: "nb.migratedCalendarToggleable")
                d.set(parsed.map(\.rawValue), forKey: "nb.enabledTabs")
            }
            self.enabledTabs = parsed.isEmpty ? Set(BuddyTab.mainTabs) : parsed
        } else {
            d.set(true, forKey: "nb.migratedHomeTabV2")
            d.set(true, forKey: "nb.migratedBuddyTab")
            d.set(true, forKey: "nb.migratedCalendarToggleable")
            self.enabledTabs = Set(BuddyTab.mainTabs)
        }

        let savedProvRaw = d.string(forKey: "nb.aiProvider") ?? ""
        let storedKey = (d.string(forKey: "nb.aiApiKey") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackProvider: AIProviderKind = (CredentialStore.read("Lapis") ?? "").isEmpty ? .local : .lapisCrew
        let provider: AIProviderKind
        if savedProvRaw == "OpenAI / Local" {
            provider = .local
        } else if savedProvRaw == "Anthropic" {
            provider = .anthropic
        } else {
            provider = AIProviderKind(rawValue: savedProvRaw) ?? fallbackProvider
        }
        self.aiProvider = provider
        self.webAgent = WebAgentService(rawValue: d.string(forKey: "nb.webAgent") ?? "") ?? .chatgpt
        let savedEndpoint = d.string(forKey: "nb.aiEndpoint") ?? provider.defaultEndpoint
        let migratedLapisEndpoint = Self.migrateLapisEndpoint(savedEndpoint)
        if let storedLapisEP = d.string(forKey: "nb.endpoint.Lapis") {
            let clean = Self.migrateLapisEndpoint(storedLapisEP)
            if clean != storedLapisEP { d.set(clean, forKey: "nb.endpoint.Lapis") }
        }
        if let storedLapisModel = d.string(forKey: "nb.model.Lapis"), Self.isLegacyHostedLapisModel(storedLapisModel) {
            d.set(AIProviderKind.lapis.defaultModel, forKey: "nb.model.Lapis")
        }
        self.aiEndpoint = provider == .lapis ? migratedLapisEndpoint : savedEndpoint
        let savedModel = d.string(forKey: "nb.aiModel") ?? provider.defaultModel
        self.aiModel = (provider == .lapis && Self.isLegacyHostedLapisModel(savedModel)) ? AIProviderKind.lapis.defaultModel : savedModel
        if !storedKey.isEmpty {
            CredentialStore.write(storedKey, account: provider == .lapisCrew ? "Lapis" : provider.rawValue)
            d.removeObject(forKey: "nb.aiApiKey")
        }
        self.buddyPetKind = BuddyPetKind.migrated(d.string(forKey: "nb.buddyPetKind") ?? "")
        self.buddyAccessory = BuddyAccessory(rawValue: d.string(forKey: "nb.buddyAccessory") ?? "") ?? .none
        self.buddyPetColor = BuddyPetColor(rawValue: d.string(forKey: "nb.buddyPetColor") ?? "") ?? .matchAccent
        self.buddyName = d.string(forKey: "nb.buddyName") ?? "Buddy"
        self.hasNamedBuddy = d.bool(forKey: "nb.hasNamedBuddy")
        if let styleData = d.data(forKey: "nb.customBuddyStyles"),
           let decoded = try? JSONDecoder().decode([CustomBuddyStyle].self, from: styleData) {
            self.customBuddyStyles = decoded
        } else {
            self.customBuddyStyles = []
        }
        if let idStr = d.string(forKey: "nb.activeCustomStyleID"), !idStr.isEmpty {
            self.activeCustomStyleID = UUID(uuidString: idStr)
        } else {
            self.activeCustomStyleID = nil
        }
        self.scratchpadText = d.string(forKey: "nb.scratchpad") ?? ""

        self.audioShowArtwork = d.object(forKey: "nb.audioShowArtwork") as? Bool ?? true
        self.audioArtworkSize = AudioArtworkSize(rawValue: d.string(forKey: "nb.audioArtworkSize") ?? "") ?? .medium
        self.audioShowEqualizer = d.object(forKey: "nb.audioShowEqualizer") as? Bool ?? true
        self.audioShowTimeline = d.object(forKey: "nb.audioShowTimeline") as? Bool ?? true
        self.audioUseArtworkTint = d.object(forKey: "nb.audioUseArtworkTint") as? Bool ?? true
        self.audioShowOutputSwitcher = d.object(forKey: "nb.audioShowOutputSwitcher") as? Bool ?? true
        self.audioShowInputSwitcher = d.object(forKey: "nb.audioShowInputSwitcher") as? Bool ?? true
        self.audioShowVolumeSlider = d.object(forKey: "nb.audioShowVolumeSlider") as? Bool ?? true
        self.audioShowPlaybackControls = d.object(forKey: "nb.audioShowPlaybackControls") as? Bool ?? true
        self.audioShowMuteButtons = d.object(forKey: "nb.audioShowMuteButtons") as? Bool ?? true

        self.calendarShowEvents = d.object(forKey: "nb.calendarShowEvents") as? Bool ?? true
        self.calendarShowReminders = d.object(forKey: "nb.calendarShowReminders") as? Bool ?? true
        self.calendarShowJoinButtons = d.object(forKey: "nb.calendarShowJoinButtons") as? Bool ?? true
        self.calendarUse24Hour = d.object(forKey: "nb.calendarUse24Hour") as? Bool ?? false
        self.calendarIncludeOngoing = d.object(forKey: "nb.calendarIncludeOngoing") as? Bool ?? true
        let storedLookAhead = d.integer(forKey: "nb.calendarLookAheadHours")
        self.calendarLookAheadHours = [4, 8, 14].contains(storedLookAhead) ? storedLookAhead : 14
        self.calendarDenseRows = d.object(forKey: "nb.calendarDenseRows") as? Bool ?? false
        self.calendarShowReminderDue = d.object(forKey: "nb.calendarShowReminderDue") as? Bool ?? true
        let storedReminderLimit = d.integer(forKey: "nb.remindersFetchLimit")
        self.remindersFetchLimit = [10, 20, 40].contains(storedReminderLimit) ? storedReminderLimit : 40

        let storedClipboardMax = d.integer(forKey: "nb.clipboardMaxEntries")
        self.clipboardMaxEntries = [12, 24, 36, 72].contains(storedClipboardMax) ? storedClipboardMax : 36
        self.clipboardShowText = d.object(forKey: "nb.clipboardShowText") as? Bool ?? true
        self.clipboardShowImages = d.object(forKey: "nb.clipboardShowImages") as? Bool ?? true
        let storedColumns = d.integer(forKey: "nb.clipboardColumns")
        self.clipboardColumns = (1...3).contains(storedColumns) ? storedColumns : 2
        self.clipboardCompactTiles = d.object(forKey: "nb.clipboardCompactTiles") as? Bool ?? false

        self.filesDefaultPane = FilesDefaultPane(rawValue: d.string(forKey: "nb.filesDefaultPane") ?? "") ?? .folders
        self.filesShowCache = d.object(forKey: "nb.filesShowCache") as? Bool ?? true
        self.filesShowAirDrop = d.object(forKey: "nb.filesShowAirDrop") as? Bool ?? true
        self.filesCompactCards = d.object(forKey: "nb.filesCompactCards") as? Bool ?? false

        let storedFontSize = d.double(forKey: "nb.moreScratchFontSize")
        self.moreScratchFontSize = storedFontSize > 0 ? storedFontSize : 12
        self.moreScratchMonospaced = d.object(forKey: "nb.moreScratchMonospaced") as? Bool ?? false
        let storedPresets = (d.array(forKey: "nb.moreTimerPresets") as? [NSNumber])?.map(\.intValue)
        self.moreTimerPresets = (storedPresets?.count == 3 && storedPresets!.allSatisfy { $0 >= 1 && $0 <= 120 }) ? storedPresets! : [5, 15, 25]
        self.moreShowMirrorOnOpen = d.object(forKey: "nb.moreShowMirrorOnOpen") as? Bool ?? false
    }

    func setMoreTimerPreset(at index: Int, minutes: Int) {
        guard moreTimerPresets.indices.contains(index) else { return }
        moreTimerPresets[index] = max(1, min(minutes, 120))
    }

    var visibleMainTabs: [BuddyTab] {
        let list = BuddyTab.mainTabs.filter { enabledTabs.contains($0) || BuddyTab.permanentTabs.contains($0) }
        return list.isEmpty ? [.home] : list
    }

    var hasAttachedKey: Bool {
        !aiApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var preferredDefaultProvider: AIProviderKind {
        (CredentialStore.read("Lapis") ?? "").isEmpty ? .local : .lapisCrew
    }

    func toggleTab(_ tab: BuddyTab) {
        guard !BuddyTab.permanentTabs.contains(tab) else { return }
        if enabledTabs.contains(tab) {
            if enabledTabs.count > 1 {
                enabledTabs.remove(tab)
            }
        } else {
            enabledTabs.insert(tab)
        }
    }

    var activeCustomStyle: CustomBuddyStyle? {
        guard let id = activeCustomStyleID else { return nil }
        return customBuddyStyles.first(where: { $0.id == id })
    }

    func saveAndEquipCustomStyle(_ style: CustomBuddyStyle) {
        if let idx = customBuddyStyles.firstIndex(where: { $0.name.lowercased() == style.name.lowercased() }) {
            customBuddyStyles[idx] = style
        } else {
            customBuddyStyles.insert(style, at: 0)
            if customBuddyStyles.count > 12 {
                customBuddyStyles = Array(customBuddyStyles.prefix(12))
            }
        }
        activeCustomStyleID = style.id
    }

    func deleteCustomStyle(_ id: UUID) {
        customBuddyStyles.removeAll { $0.id == id }
        if activeCustomStyleID == id {
            activeCustomStyleID = nil
        }
    }

    func setHomeAction(_ action: HomeActionKind, at slot: Int) {
        guard slot >= 0 && slot < homeActions.count else { return }
        homeActions[slot] = action
    }

    static func migrateLapisEndpoint(_ endpoint: String) -> String {
        let trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty
            || trimmed == "http://localhost:8787/v1/chat/completions"
            || trimmed == "https://lapis.im/v1/chat/completions" {
            return AIProviderKind.lapis.defaultEndpoint
        }
        return trimmed
    }

    static func isLegacyHostedLapisModel(_ model: String) -> Bool {
        let lower = model.lowercased()
        return lower == "lapis/space-bunny"
            || lower.hasPrefix("opencode/")
            || lower.hasPrefix("openrouter/")
    }

    func savedEndpoint(for provider: AIProviderKind) -> String {
        if aiProvider == provider {
            return provider == .lapis ? Self.migrateLapisEndpoint(aiEndpoint) : aiEndpoint
        }
        let stored = UserDefaults.standard.string(forKey: "nb.endpoint.\(provider.rawValue)") ?? provider.defaultEndpoint
        return provider == .lapis ? Self.migrateLapisEndpoint(stored) : stored
    }

    func switchProvider(_ provider: AIProviderKind) {
        let d = UserDefaults.standard
        d.set(aiEndpoint, forKey: "nb.endpoint.\(aiProvider.rawValue)")
        d.set(aiModel, forKey: "nb.model.\(aiProvider.rawValue)")
        aiProvider = provider
        let rawEndpoint = d.string(forKey: "nb.endpoint.\(provider.rawValue)") ?? provider.defaultEndpoint
        aiEndpoint = provider == .lapis ? Self.migrateLapisEndpoint(rawEndpoint) : rawEndpoint
        let rawModel = d.string(forKey: "nb.model.\(provider.rawValue)") ?? provider.defaultModel
        aiModel = (provider == .lapis && Self.isLegacyHostedLapisModel(rawModel)) ? provider.defaultModel : rawModel
        if provider == .webBrowser {
            aiEndpoint = webAgent.signInURL.absoluteString
            aiModel = webAgent.rawValue
        }
    }

    func selectDiscoveredModel(_ model: DiscoveredModel) {
        let provider: AIProviderKind = model.source == "Lapis" ? .lapis : model.source == "Lapis Crew" ? .lapisCrew : .local
        if aiProvider != provider { switchProvider(provider) }
        aiEndpoint = model.chatEndpoint
        aiModel = model.name
        if provider == .local { localModelPath = model.filePath ?? "" }
    }
}
