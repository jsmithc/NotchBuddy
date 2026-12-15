import SwiftUI
import Observation

enum BuddyTab: String, CaseIterable, Codable, Identifiable {
    case home = "Home"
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
        case .audio: return "Audio"
        case .clipboard: return "Clip"
        case .files: return "Files"
        case .buddy: return "Buddy"
        case .tools: return "More"
        case .settings: return "Edit"
        }
    }

    static var mainTabs: [BuddyTab] {
        [.home, .audio, .clipboard, .files, .buddy, .tools]
    }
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

    var id: String { rawValue }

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
    case webBrowser = "Browser"
    case openAICompatible = "OpenAI"
    case anthropic = "Claude"
    case gemini = "Gemini"

    var id: String { rawValue }

    var defaultEndpoint: String {
        switch self {
        case .local: return "http://localhost:11434/v1/chat/completions"
        case .lapis: return "http://localhost:8787/v1/chat/completions"
        case .webBrowser: return "https://chatgpt.com"
        case .openAICompatible: return "https://api.openai.com/v1/chat/completions"
        case .anthropic: return "https://api.anthropic.com/v1/messages"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta/models"
        }
    }

    var defaultModel: String {
        switch self {
        case .local: return "qwen2.5:7b"
        case .lapis: return "gpt-oss-20b"
        case .webBrowser: return "ChatGPT"
        case .openAICompatible: return "gpt-4o-mini"
        case .anthropic: return "claude-sonnet-4-20250514"
        case .gemini: return "gemini-2.5-flash"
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
        case .local, .lapis, .openAICompatible: return true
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
    var aiApiKey: String {
        didSet { UserDefaults.standard.set(aiApiKey, forKey: "nb.aiApiKey") }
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

    init() {
        let d = UserDefaults.standard
        self.hoverToOpen = d.object(forKey: "nb.hoverToOpen") as? Bool ?? true
        self.showWings = d.object(forKey: "nb.showWings") as? Bool ?? true
        self.enableHUDs = d.object(forKey: "nb.enableHUDs") as? Bool ?? true
        self.showTelemetry = d.object(forKey: "nb.showTelemetry") as? Bool ?? false
        self.followActiveScreen = d.object(forKey: "nb.followActiveScreen") as? Bool ?? false
        self.hideInFullscreen = d.object(forKey: "nb.hideInFullscreen") as? Bool ?? true
        if let savedActions = d.stringArray(forKey: "nb.homeActions") {
            let parsed = savedActions.compactMap(HomeActionKind.init(rawValue:))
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
            self.enabledTabs = parsed.isEmpty ? Set(BuddyTab.mainTabs) : parsed
        } else {
            d.set(true, forKey: "nb.migratedHomeTabV2")
            d.set(true, forKey: "nb.migratedBuddyTab")
            self.enabledTabs = Set(BuddyTab.mainTabs)
        }

        let savedProvRaw = d.string(forKey: "nb.aiProvider") ?? ""
        let provider: AIProviderKind
        if savedProvRaw == "OpenAI / Local" {
            provider = .local
        } else if savedProvRaw == "Anthropic" {
            provider = .anthropic
        } else {
            provider = AIProviderKind(rawValue: savedProvRaw) ?? .local
        }
        self.aiProvider = provider
        self.webAgent = WebAgentService(rawValue: d.string(forKey: "nb.webAgent") ?? "") ?? .chatgpt
        self.aiEndpoint = d.string(forKey: "nb.aiEndpoint") ?? provider.defaultEndpoint
        self.aiModel = d.string(forKey: "nb.aiModel") ?? provider.defaultModel
        self.aiApiKey = d.string(forKey: "nb.aiApiKey") ?? ""
        self.buddyPetKind = BuddyPetKind(rawValue: d.string(forKey: "nb.buddyPetKind") ?? "") ?? .orb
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
    }

    var visibleMainTabs: [BuddyTab] {
        let list = BuddyTab.mainTabs.filter { enabledTabs.contains($0) }
        return list.isEmpty ? [.home] : list
    }

    func toggleTab(_ tab: BuddyTab) {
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

    func switchProvider(_ provider: AIProviderKind) {
        aiProvider = provider
        if provider == .webBrowser {
            aiEndpoint = webAgent.signInURL.absoluteString
            aiModel = webAgent.rawValue
        } else {
            aiEndpoint = provider.defaultEndpoint
            aiModel = provider.defaultModel
        }
    }

    func selectDiscoveredModel(_ model: DiscoveredModel) {
        if model.source == "Lapis" {
            aiProvider = .lapis
        } else {
            aiProvider = .local
        }
        aiEndpoint = model.chatEndpoint
        aiModel = model.name
    }
}
