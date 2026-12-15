import SwiftUI
import Observation

enum BuddyTab: String, CaseIterable, Codable, Identifiable {
    case home = "Home"
    case audio = "Audio"
    case clipboard = "Clipboard"
    case files = "Files"
    case aiChat = "AI Chat"
    case tools = "More"
    case settings = "Customize"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .audio: return "waveform"
        case .clipboard: return "doc.on.clipboard"
        case .files: return "folder.fill"
        case .aiChat: return "sparkles"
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
        case .aiChat: return "AI"
        case .tools: return "More"
        case .settings: return "Edit"
        }
    }

    static var mainTabs: [BuddyTab] {
        [.home, .audio, .clipboard, .files, .aiChat, .tools]
    }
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

enum AIProviderKind: String, CaseIterable, Identifiable {
    case openAICompatible = "OpenAI / Local"
    case anthropic = "Anthropic"
    case gemini = "Gemini"

    var id: String { rawValue }

    var defaultEndpoint: String {
        switch self {
        case .openAICompatible: return "http://localhost:11434/v1/chat/completions"
        case .anthropic: return "https://api.anthropic.com/v1/messages"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta/models"
        }
    }

    var defaultModel: String {
        switch self {
        case .openAICompatible: return "llama3.2"
        case .anthropic: return "claude-sonnet-4-20250514"
        case .gemini: return "gemini-2.5-flash"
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
    var aiEndpoint: String {
        didSet { UserDefaults.standard.set(aiEndpoint, forKey: "nb.aiEndpoint") }
    }
    var aiModel: String {
        didSet { UserDefaults.standard.set(aiModel, forKey: "nb.aiModel") }
    }
    var aiApiKey: String {
        didSet { UserDefaults.standard.set(aiApiKey, forKey: "nb.aiApiKey") }
    }
    var scratchpadText: String {
        didSet { UserDefaults.standard.set(scratchpadText, forKey: "nb.scratchpad") }
    }

    init() {
        let d = UserDefaults.standard
        self.hoverToOpen = d.object(forKey: "nb.hoverToOpen") as? Bool ?? true
        self.showWings = d.object(forKey: "nb.showWings") as? Bool ?? true
        self.accent = BuddyAccent(rawValue: d.string(forKey: "nb.accent") ?? "") ?? .purple
        self.widthPreset = BuddyWidthPreset(rawValue: d.string(forKey: "nb.widthPreset") ?? "") ?? .standard

        if let savedTabs = d.stringArray(forKey: "nb.enabledTabs") {
            var parsed = Set(savedTabs.compactMap { raw -> BuddyTab? in
                if raw == "RAM Shelf" { return .files }
                return BuddyTab(rawValue: raw)
            })
            if !d.bool(forKey: "nb.migratedHomeTabV2") {
                parsed.insert(.home)
                d.set(true, forKey: "nb.migratedHomeTabV2")
                d.set(parsed.map(\.rawValue), forKey: "nb.enabledTabs")
            }
            self.enabledTabs = parsed.isEmpty ? Set(BuddyTab.mainTabs) : parsed
        } else {
            d.set(true, forKey: "nb.migratedHomeTabV2")
            self.enabledTabs = Set(BuddyTab.mainTabs)
        }

        let provider = AIProviderKind(rawValue: d.string(forKey: "nb.aiProvider") ?? "") ?? .openAICompatible
        self.aiProvider = provider
        self.aiEndpoint = d.string(forKey: "nb.aiEndpoint") ?? provider.defaultEndpoint
        self.aiModel = d.string(forKey: "nb.aiModel") ?? provider.defaultModel
        self.aiApiKey = d.string(forKey: "nb.aiApiKey") ?? ""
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

    func switchProvider(_ provider: AIProviderKind) {
        aiProvider = provider
        aiEndpoint = provider.defaultEndpoint
        aiModel = provider.defaultModel
    }
}
