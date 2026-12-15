import AppKit
import SwiftUI

enum CustomBodyShape: String, CaseIterable, Codable, Sendable {
    case round, squircle, oval, diamond, cloud, hex
}

enum CustomTopFeature: String, CaseIterable, Codable, Sendable {
    case none
    case catEars = "cat_ears"
    case bunnyEars = "bunny_ears"
    case foxEars = "fox_ears"
    case horns
    case antenna
    case sprout
    case bearEars = "bear_ears"
    case flame
}

enum CustomSideFeature: String, CaseIterable, Codable, Sendable {
    case none
    case angelWings = "angel_wings"
    case batWings = "bat_wings"
    case fins
    case blush
    case headphones
    case paws
}

enum CustomEyeStyle: String, CaseIterable, Codable, Sendable {
    case kawaii
    case visor
    case sleepy
    case starry
    case cat
    case neonDots = "neon_dots"
}

enum CustomMotionStyle: String, CaseIterable, Codable, Sendable {
    case float, bounce, wiggle, pulse, orbit
}

enum CustomAnimSpeed: String, CaseIterable, Codable, Sendable {
    case calm, lively, energetic

    var multiplier: Double {
        switch self {
        case .calm: return 0.72
        case .lively: return 1.05
        case .energetic: return 1.45
        }
    }
}

enum CustomAuraStyle: String, CaseIterable, Codable, Sendable {
    case glow, sparkles, fireflies, embers, rings, hearts
}

struct CustomBuddyStyle: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    var bodyShape: CustomBodyShape
    var primaryHex: String
    var accentHex: String
    var topFeature: CustomTopFeature
    var sideFeature: CustomSideFeature
    var eyeStyle: CustomEyeStyle
    var motion: CustomMotionStyle
    var animSpeed: CustomAnimSpeed
    var aura: CustomAuraStyle

    init(
        id: UUID = UUID(),
        name: String,
        bodyShape: CustomBodyShape,
        primaryHex: String,
        accentHex: String,
        topFeature: CustomTopFeature,
        sideFeature: CustomSideFeature,
        eyeStyle: CustomEyeStyle,
        motion: CustomMotionStyle,
        animSpeed: CustomAnimSpeed = .lively,
        aura: CustomAuraStyle
    ) {
        self.id = id
        self.name = name
        self.bodyShape = bodyShape
        self.primaryHex = Self.sanitizeHex(primaryHex, ensureVisibleOnBlack: true)
        self.accentHex = Self.sanitizeHex(accentHex, ensureVisibleOnBlack: true)
        self.topFeature = topFeature
        self.sideFeature = sideFeature
        self.eyeStyle = eyeStyle
        self.motion = motion
        self.animSpeed = animSpeed
        self.aura = aura
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        bodyShape = try c.decode(CustomBodyShape.self, forKey: .bodyShape)
        primaryHex = try c.decode(String.self, forKey: .primaryHex)
        accentHex = try c.decode(String.self, forKey: .accentHex)
        topFeature = try c.decode(CustomTopFeature.self, forKey: .topFeature)
        sideFeature = try c.decode(CustomSideFeature.self, forKey: .sideFeature)
        eyeStyle = try c.decode(CustomEyeStyle.self, forKey: .eyeStyle)
        motion = try c.decode(CustomMotionStyle.self, forKey: .motion)
        animSpeed = try c.decodeIfPresent(CustomAnimSpeed.self, forKey: .animSpeed) ?? .lively
        aura = try c.decode(CustomAuraStyle.self, forKey: .aura)
    }

    var primaryColor: Color { Color(hexString: primaryHex) ?? Color.purple }
    var accentColor: Color { Color(hexString: accentHex) ?? Color.cyan }

    /// Harmonious deeper gradient stop derived automatically from primaryHex.
    var secondaryColor: Color {
        let rgb = Self.parseRGB(primaryHex) ?? (0.55, 0.35, 0.95)
        let acc = Self.parseRGB(accentHex) ?? (0.20, 0.80, 0.95)
        // Blend 75% deeper primary + 25% accent for rich luminous depth
        let r = min(1, max(0, rgb.0 * 0.62 + acc.0 * 0.25))
        let g = min(1, max(0, rgb.1 * 0.62 + acc.1 * 0.25))
        let b = min(1, max(0, rgb.2 * 0.62 + acc.2 * 0.25))
        return Color(red: r, green: g, blue: b)
    }

    /// Parses and sanitizes tool-call arguments with fuzzy synonym fallbacks so even 3B–9B models always yield a polished pet.
    static func from(arguments: [String: String]) -> CustomBuddyStyle {
        let rawName = (arguments["name"] ?? "Custom Buddy")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = rawName.isEmpty ? "Custom Buddy" : String(rawName.prefix(22))

        let shape = parseBodyShape(arguments["body_shape"] ?? "")
        let top = parseTopFeature(arguments["top_feature"] ?? arguments["ears_or_top"] ?? "")
        let side = parseSideFeature(arguments["side_feature"] ?? arguments["sides"] ?? "")
        let eyes = parseEyeStyle(arguments["eye_style"] ?? arguments["eyes"] ?? "")
        let motion = parseMotion(arguments["motion"] ?? "")
        let speed = parseAnimSpeed(arguments["anim_speed"] ?? arguments["speed"] ?? "", motion: motion)
        let aura = parseAura(arguments["aura"] ?? "")

        let primary = arguments["primary_hex"] ?? "#8B5CF6"
        let accent = arguments["accent_hex"] ?? "#22D3EE"

        return CustomBuddyStyle(
            name: cleanName,
            bodyShape: shape,
            primaryHex: primary,
            accentHex: accent,
            topFeature: top,
            sideFeature: side,
            eyeStyle: eyes,
            motion: motion,
            animSpeed: speed,
            aura: aura
        )
    }

    private static func parseAnimSpeed(_ raw: String, motion: CustomMotionStyle) -> CustomAnimSpeed {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomAnimSpeed(rawValue: s) { return exact }
        if s.contains("slow") || s.contains("chill") || s.contains("calm") || s.contains("sleep") { return .calm }
        if s.contains("fast") || s.contains("hyper") || s.contains("energ") || s.contains("quick") { return .energetic }
        return (motion == .bounce || motion == .wiggle) ? .lively : .calm
    }

    private static func parseBodyShape(_ raw: String) -> CustomBodyShape {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomBodyShape(rawValue: s) { return exact }
        if s.contains("cloud") || s.contains("fluff") { return .cloud }
        if s.contains("crystal") || s.contains("diamond") || s.contains("gem") { return .diamond }
        if s.contains("hex") || s.contains("bot") || s.contains("cyber") { return .hex }
        if s.contains("oval") || s.contains("bean") || s.contains("ghost") { return .oval }
        if s.contains("square") || s.contains("cube") || s.contains("squircle") { return .squircle }
        return .round
    }

    private static func parseTopFeature(_ raw: String) -> CustomTopFeature {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomTopFeature(rawValue: s) { return exact }
        if s.contains("fox") { return .foxEars }
        if s.contains("cat") || s.contains("kitty") { return .catEars }
        if s.contains("bunny") || s.contains("rabbit") { return .bunnyEars }
        if s.contains("bear") || s.contains("panda") { return .bearEars }
        if s.contains("horn") || s.contains("dragon") { return .horns }
        if s.contains("flame") || s.contains("fire") { return .flame }
        if s.contains("sprout") || s.contains("leaf") || s.contains("plant") { return .sprout }
        if s.contains("antenna") || s.contains("bot") { return .antenna }
        return .none
    }

    private static func parseSideFeature(_ raw: String) -> CustomSideFeature {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomSideFeature(rawValue: s) { return exact }
        if s.contains("angel") || s.contains("feather") { return .angelWings }
        if s.contains("bat") || s.contains("dragon") || s.contains("wing") { return .batWings }
        if s.contains("fin") || s.contains("gill") { return .fins }
        if s.contains("blush") || s.contains("cheek") { return .blush }
        if s.contains("headphone") || s.contains("earcup") { return .headphones }
        if s.contains("paw") || s.contains("hand") { return .paws }
        return .none
    }

    private static func parseEyeStyle(_ raw: String) -> CustomEyeStyle {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomEyeStyle(rawValue: s) { return exact }
        if s.contains("visor") || s.contains("cyber") { return .visor }
        if s.contains("sleep") || s.contains("chill") { return .sleepy }
        if s.contains("star") || s.contains("spark") { return .starry }
        if s.contains("cat") || s.contains("slit") { return .cat }
        if s.contains("neon") || s.contains("dot") || s.contains("led") { return .neonDots }
        return .kawaii
    }

    private static func parseMotion(_ raw: String) -> CustomMotionStyle {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomMotionStyle(rawValue: s) { return exact }
        if s.contains("bounce") || s.contains("hop") { return .bounce }
        if s.contains("wiggle") || s.contains("sway") { return .wiggle }
        if s.contains("pulse") || s.contains("breath") { return .pulse }
        if s.contains("orbit") || s.contains("drift") { return .orbit }
        return .float
    }

    private static func parseAura(_ raw: String) -> CustomAuraStyle {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomAuraStyle(rawValue: s) { return exact }
        if s.contains("ember") || s.contains("fire") || s.contains("flame") { return .embers }
        if s.contains("spark") || s.contains("star") { return .sparkles }
        if s.contains("firefl") || s.contains("orb") || s.contains("dot") { return .fireflies }
        if s.contains("ring") || s.contains("cyber") || s.contains("wave") { return .rings }
        if s.contains("heart") || s.contains("love") { return .hearts }
        return .glow
    }

    static func sanitizeHex(_ raw: String, ensureVisibleOnBlack: Bool) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .uppercased()
        if cleaned.count == 3 {
            cleaned = cleaned.map { "\($0)\($0)" }.joined()
        }
        guard cleaned.count == 6, let val = UInt32(cleaned, radix: 16) else {
            return "#8B5CF6"
        }
        var r = Double((val >> 16) & 0xFF) / 255.0
        var g = Double((val >> 8) & 0xFF) / 255.0
        var b = Double(val & 0xFF) / 255.0

        // Lift overly dark colors so the custom pet never vanishes on the pure black notch
        if ensureVisibleOnBlack {
            let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
            if lum < 0.22 {
                let lift = 0.28 - lum
                r = min(1, r + lift)
                g = min(1, g + lift)
                b = min(1, b + lift)
            }
        }
        return String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    static func parseRGB(_ hex: String) -> (Double, Double, Double)? {
        let cleaned = hex.replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let val = UInt32(cleaned, radix: 16) else { return nil }
        return (
            Double((val >> 16) & 0xFF) / 255.0,
            Double((val >> 8) & 0xFF) / 255.0,
            Double(val & 0xFF) / 255.0
        )
    }
}

extension Color {
    init?(hexString: String) {
        guard let rgb = CustomBuddyStyle.parseRGB(hexString) else { return nil }
        self.init(red: rgb.0, green: rgb.1, blue: rgb.2)
    }
}
