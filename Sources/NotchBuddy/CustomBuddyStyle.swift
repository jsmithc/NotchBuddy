import AppKit
import SwiftUI

enum CustomBodyShape: String, CaseIterable, Codable, Sendable {
    case round, squircle, oval, diamond, cloud, hex, pear, long
}

enum CustomPatternStyle: String, CaseIterable, Codable, Sendable {
    case none
    case zebraStripes = "zebra_stripes"
    case tigerStripes = "tiger_stripes"
    case spots
    case panda
    case belly
    case scales
    case gradientBands = "gradient_bands"
    case bandana
}

enum CustomTopFeature: String, CaseIterable, Codable, Sendable {
    case none
    case catEars = "cat_ears"
    case bunnyEars = "bunny_ears"
    case foxEars = "fox_ears"
    case horseEars = "horse_ears"
    case floppyEars = "floppy_ears"
    case bearEars = "bear_ears"
    case mane
    case horns
    case antlers
    case unicornHorn = "unicorn_horn"
    case antenna
    case sprout
    case flame
    case crest
    case crown
    case halo
}

enum CustomSideFeature: String, CaseIterable, Codable, Sendable {
    case none
    case angelWings = "angel_wings"
    case batWings = "bat_wings"
    case fins
    case blush
    case headphones
    case paws
    case tail
    case whiskers
    case cape
}

enum CustomMuzzleStyle: String, CaseIterable, Codable, Sendable {
    case smile
    case snout
    case catNose = "cat_nose"
    case pupNose = "pup_nose"
    case beak
    case fangs
    case cheeky
}

enum CustomEyeStyle: String, CaseIterable, Codable, Sendable {
    case kawaii
    case visor
    case sleepy
    case starry
    case cat
    case neonDots = "neon_dots"
    case roundBright = "round_bright"
    case glasses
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

enum CustomIconFace: String, CaseIterable, Codable, Sendable {
    case dots, visor, snout, beak, none
}

enum CustomIconPattern: String, CaseIterable, Codable, Sendable {
    case none, stripes, spots
}

/// Optional agent-authored vector layer for unlimited custom avatar detail (monocles, stripes, bows, badges, tufts, tails, etc.).
struct CustomVectorLayer: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var kind: String       // circle, ellipse, rect, capsule, triangle, stripe, diamond
    var x: Double          // -0.55 ... 0.55 (relative to pet size)
    var y: Double          // -0.55 ... 0.55
    var w: Double          // 0.04 ... 0.90
    var h: Double          // 0.04 ... 0.90
    var rotation: Double   // degrees
    var hex: String        // #RRGGBB (exact color preserved, including true black)
    var anim: String       // none, bob, sway, pulse, flap
    var behindBody: Bool

    var color: Color { Color(hexString: hex) ?? .white }

    static func parseList(from raw: String?) -> [CustomVectorLayer] {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let data = raw.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return arr.prefix(8).compactMap { dict in
            let kind = ((dict["kind"] as? String) ?? (dict["shape"] as? String) ?? "ellipse")
                .lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            guard ["circle", "ellipse", "rect", "capsule", "triangle", "stripe", "diamond"].contains(kind) else { return nil }
            let x = clamp(doubleVal(dict["x"]) ?? 0, -0.55, 0.55)
            let y = clamp(doubleVal(dict["y"]) ?? 0, -0.55, 0.55)
            let w = clamp(doubleVal(dict["w"]) ?? 0.20, 0.04, 0.90)
            let h = clamp(doubleVal(dict["h"]) ?? w, 0.04, 0.90)
            let rot = clamp(doubleVal(dict["rotation"] ?? dict["rot"]) ?? 0, -180, 180)
            let rawHex = (dict["hex"] as? String) ?? (dict["color"] as? String) ?? "#FFFFFF"
            let hex = CustomBuddyStyle.sanitizeHex(rawHex, ensureVisibleOnBlack: false)
            let anim = ((dict["anim"] as? String) ?? "none").lowercased()
            let behind = (dict["behind_body"] as? Bool) ?? (dict["behind"] as? Bool) ?? false
            return CustomVectorLayer(kind: kind, x: x, y: y, w: w, h: h, rotation: rot, hex: hex, anim: anim, behindBody: behind)
        }
    }

    private static func doubleVal(_ any: Any?) -> Double? {
        if let d = any as? Double { return d }
        if let i = any as? Int { return Double(i) }
        if let s = any as? String { return Double(s) }
        return nil
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(hi, max(lo, v))
    }
}

struct CustomBuddyStyle: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    var bodyShape: CustomBodyShape
    var primaryHex: String
    var accentHex: String
    var pattern: CustomPatternStyle
    var patternHex: String
    var topFeature: CustomTopFeature
    var sideFeature: CustomSideFeature
    var muzzle: CustomMuzzleStyle
    var eyeStyle: CustomEyeStyle
    var motion: CustomMotionStyle
    var animSpeed: CustomAnimSpeed
    var aura: CustomAuraStyle
    var iconShape: CustomBodyShape
    var iconFeature: CustomTopFeature
    var iconPattern: CustomIconPattern
    var iconFace: CustomIconFace
    var customLayers: [CustomVectorLayer]

    init(
        id: UUID = UUID(),
        name: String,
        bodyShape: CustomBodyShape,
        primaryHex: String,
        accentHex: String,
        pattern: CustomPatternStyle = .none,
        patternHex: String? = nil,
        topFeature: CustomTopFeature,
        sideFeature: CustomSideFeature,
        muzzle: CustomMuzzleStyle = .smile,
        eyeStyle: CustomEyeStyle,
        motion: CustomMotionStyle,
        animSpeed: CustomAnimSpeed = .lively,
        aura: CustomAuraStyle,
        iconShape: CustomBodyShape? = nil,
        iconFeature: CustomTopFeature? = nil,
        iconPattern: CustomIconPattern? = nil,
        iconFace: CustomIconFace? = nil,
        customLayers: [CustomVectorLayer] = []
    ) {
        self.id = id
        self.name = name
        self.bodyShape = bodyShape
        // Keep primary body distinguishable on pure black, while preserving crisp whites AND true blacks in accent/pattern!
        self.primaryHex = Self.sanitizeHex(primaryHex, ensureVisibleOnBlack: true)
        self.accentHex = Self.sanitizeHex(accentHex, ensureVisibleOnBlack: false)
        self.pattern = pattern
        let rawPatHex = (patternHex?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? patternHex!
            : (pattern == .zebraStripes || pattern == .panda || pattern == .tigerStripes ? "#141418" : accentHex)
        self.patternHex = Self.sanitizeHex(rawPatHex, ensureVisibleOnBlack: false)
        self.topFeature = topFeature
        self.sideFeature = sideFeature
        self.muzzle = muzzle
        self.eyeStyle = eyeStyle
        self.motion = motion
        self.animSpeed = animSpeed
        self.aura = aura
        self.iconShape = iconShape ?? bodyShape
        self.iconFeature = iconFeature ?? topFeature
        self.iconPattern = iconPattern ?? Self.defaultIconPattern(for: pattern)
        self.iconFace = iconFace ?? Self.defaultIconFace(eyeStyle: eyeStyle, muzzle: muzzle)
        self.customLayers = customLayers
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        bodyShape = try c.decodeIfPresent(CustomBodyShape.self, forKey: .bodyShape) ?? .round
        primaryHex = try c.decode(String.self, forKey: .primaryHex)
        accentHex = try c.decode(String.self, forKey: .accentHex)
        pattern = try c.decodeIfPresent(CustomPatternStyle.self, forKey: .pattern) ?? .none
        patternHex = try c.decodeIfPresent(String.self, forKey: .patternHex) ?? accentHex
        topFeature = try c.decodeIfPresent(CustomTopFeature.self, forKey: .topFeature) ?? .none
        sideFeature = try c.decodeIfPresent(CustomSideFeature.self, forKey: .sideFeature) ?? .none
        muzzle = try c.decodeIfPresent(CustomMuzzleStyle.self, forKey: .muzzle) ?? .smile
        eyeStyle = try c.decodeIfPresent(CustomEyeStyle.self, forKey: .eyeStyle) ?? .kawaii
        motion = try c.decodeIfPresent(CustomMotionStyle.self, forKey: .motion) ?? .float
        animSpeed = try c.decodeIfPresent(CustomAnimSpeed.self, forKey: .animSpeed) ?? .lively
        aura = try c.decodeIfPresent(CustomAuraStyle.self, forKey: .aura) ?? .glow
        iconShape = try c.decodeIfPresent(CustomBodyShape.self, forKey: .iconShape) ?? bodyShape
        iconFeature = try c.decodeIfPresent(CustomTopFeature.self, forKey: .iconFeature) ?? topFeature
        iconPattern = try c.decodeIfPresent(CustomIconPattern.self, forKey: .iconPattern) ?? Self.defaultIconPattern(for: pattern)
        iconFace = try c.decodeIfPresent(CustomIconFace.self, forKey: .iconFace) ?? Self.defaultIconFace(eyeStyle: eyeStyle, muzzle: muzzle)
        customLayers = try c.decodeIfPresent([CustomVectorLayer].self, forKey: .customLayers) ?? []
    }

    var primaryColor: Color { Color(hexString: primaryHex) ?? Color.purple }
    var accentColor: Color { Color(hexString: accentHex) ?? Color.cyan }
    var patternColor: Color { Color(hexString: patternHex) ?? Color(red: 0.08, green: 0.08, blue: 0.10) }

    /// Clean shaded gradient stop derived from primaryHex (never muddies white into gray when accent is dark!).
    var secondaryColor: Color {
        let rgb = Self.parseRGB(primaryHex) ?? (0.55, 0.35, 0.95)
        let lum = 0.2126 * rgb.0 + 0.7152 * rgb.1 + 0.0722 * rgb.2
        if lum > 0.82 {
            // Crisp pearly shading for white/cream coats (zebra, panda, bunny, ghost)
            return Color(red: rgb.0 * 0.88, green: rgb.1 * 0.90, blue: min(1, rgb.2 * 0.94))
        }
        return Color(red: rgb.0 * 0.76, green: rgb.1 * 0.76, blue: min(1, rgb.2 * 0.82))
    }

    private static func defaultIconPattern(for pattern: CustomPatternStyle) -> CustomIconPattern {
        switch pattern {
        case .zebraStripes, .tigerStripes: return .stripes
        case .spots, .panda: return .spots
        default: return .none
        }
    }

    private static func defaultIconFace(eyeStyle: CustomEyeStyle, muzzle: CustomMuzzleStyle) -> CustomIconFace {
        if eyeStyle == .visor { return .visor }
        if muzzle == .snout { return .snout }
        if muzzle == .beak { return .beak }
        return .dots
    }

    /// Parses and sanitizes tool-call arguments with rich synonym + anatomy inference so small and large models alike produce unmistakable characters.
    static func from(arguments: [String: String]) -> CustomBuddyStyle {
        let rawName = (arguments["name"] ?? "Custom Buddy")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = rawName.isEmpty ? "Custom Buddy" : String(rawName.prefix(24))
        let nameLower = cleanName.lowercased()

        var shape = parseBodyShape(arguments["body_shape"] ?? "")
        var pattern = parsePattern(arguments["pattern"] ?? arguments["markings"] ?? "")
        var top = parseTopFeature(arguments["top_feature"] ?? arguments["ears_or_top"] ?? "")
        var side = parseSideFeature(arguments["side_feature"] ?? arguments["sides"] ?? "")
        var muzzle = parseMuzzle(arguments["muzzle"] ?? arguments["mouth"] ?? arguments["nose"] ?? "")
        let eyes = parseEyeStyle(arguments["eye_style"] ?? arguments["eyes"] ?? "")
        let motion = parseMotion(arguments["motion"] ?? "")
        let speed = parseAnimSpeed(arguments["anim_speed"] ?? arguments["speed"] ?? "", motion: motion)
        let aura = parseAura(arguments["aura"] ?? "")

        var primary = arguments["primary_hex"] ?? "#8B5CF6"
        var accent = arguments["accent_hex"] ?? "#22D3EE"
        var patternHex = arguments["pattern_hex"]

        // Helpful safety net ONLY if a small model omitted pattern/anatomy for an iconic animal name
        if pattern == .none {
            if nameLower.contains("zebra") {
                pattern = .zebraStripes
                if patternHex == nil { patternHex = "#121216" }
                if arguments["primary_hex"] == nil { primary = "#F8FAFC" }
            } else if nameLower.contains("tiger") {
                pattern = .tigerStripes
                if patternHex == nil { patternHex = "#181412" }
            } else if nameLower.contains("panda") {
                pattern = .panda
                if patternHex == nil { patternHex = "#151518" }
            } else if nameLower.contains("giraffe") || nameLower.contains("dalmatian") || nameLower.contains("cow") || nameLower.contains("leopard") {
                pattern = .spots
            } else if nameLower.contains("penguin") || nameLower.contains("frog") || nameLower.contains("owl") {
                pattern = .belly
            }
        }
        if top == .none {
            if nameLower.contains("zebra") || nameLower.contains("horse") || nameLower.contains("pony") { top = .mane }
            else if nameLower.contains("unicorn") { top = .unicornHorn }
            else if nameLower.contains("panda") || nameLower.contains("bear") { top = .bearEars }
            else if nameLower.contains("deer") || nameLower.contains("elk") || nameLower.contains("reindeer") { top = .antlers }
            else if nameLower.contains("tiger") || nameLower.contains("cat") || nameLower.contains("lion") { top = .catEars }
            else if nameLower.contains("dog") || nameLower.contains("pup") || nameLower.contains("corgi") { top = .floppyEars }
            else if nameLower.contains("owl") || nameLower.contains("phoenix") || nameLower.contains("bird") { top = .crest }
        }
        if muzzle == .smile && arguments["muzzle"] == nil {
            if nameLower.contains("zebra") || nameLower.contains("horse") || nameLower.contains("cow") || nameLower.contains("hippo") { muzzle = .snout }
            else if nameLower.contains("penguin") || nameLower.contains("owl") || nameLower.contains("bird") || nameLower.contains("duck") || nameLower.contains("phoenix") { muzzle = .beak }
            else if nameLower.contains("cat") || nameLower.contains("tiger") || nameLower.contains("fox") { muzzle = .catNose }
            else if nameLower.contains("pup") || nameLower.contains("dog") || nameLower.contains("panda") || nameLower.contains("bear") { muzzle = .pupNose }
        }
        if shape == .round && arguments["body_shape"] == nil {
            if nameLower.contains("zebra") || nameLower.contains("horse") || nameLower.contains("giraffe") { shape = .long }
            else if nameLower.contains("penguin") || nameLower.contains("pear") || nameLower.contains("owl") { shape = .pear }
        }
        if side == .none && arguments["side_feature"] == nil {
            if nameLower.contains("zebra") || nameLower.contains("horse") || nameLower.contains("tiger") || nameLower.contains("fox") { side = .tail }
        }
        if nameLower.contains("zebra") && (accent == "#22D3EE" || accent.lowercased() == "#474747") {
            accent = "#D8DEE9"
        }

        let layers = CustomVectorLayer.parseList(from: arguments["custom_layers"])
        let iconShape = arguments["icon_shape"].map(parseBodyShape) ?? shape
        let iconFeature = arguments["icon_feature"].map(parseTopFeature) ?? top
        let iconPattern = arguments["icon_pattern"].map(parseIconPattern) ?? defaultIconPattern(for: pattern)
        let iconFace = arguments["icon_face"].flatMap { parseIconFace($0) } ?? defaultIconFace(eyeStyle: eyes, muzzle: muzzle)

        return CustomBuddyStyle(
            name: cleanName,
            bodyShape: shape,
            primaryHex: primary,
            accentHex: accent,
            pattern: pattern,
            patternHex: patternHex,
            topFeature: top,
            sideFeature: side,
            muzzle: muzzle,
            eyeStyle: eyes,
            motion: motion,
            animSpeed: speed,
            aura: aura,
            iconShape: iconShape,
            iconFeature: iconFeature,
            iconPattern: iconPattern,
            iconFace: iconFace,
            customLayers: layers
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
        if s.contains("long") || s.contains("horse") || s.contains("zebra") || s.contains("tall") { return .long }
        if s.contains("pear") || s.contains("plump") || s.contains("penguin") || s.contains("frog") { return .pear }
        if s.contains("cloud") || s.contains("fluff") { return .cloud }
        if s.contains("crystal") || s.contains("diamond") || s.contains("gem") { return .diamond }
        if s.contains("hex") || s.contains("bot") || s.contains("cyber") { return .hex }
        if s.contains("oval") || s.contains("bean") || s.contains("ghost") || s.contains("egg") { return .oval }
        if s.contains("square") || s.contains("cube") || s.contains("squircle") { return .squircle }
        return .round
    }

    private static func parsePattern(_ raw: String) -> CustomPatternStyle {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomPatternStyle(rawValue: s) { return exact }
        if s.contains("zebra") || (s.contains("stripe") && !s.contains("tiger")) { return .zebraStripes }
        if s.contains("tiger") || s.contains("tabby") { return .tigerStripes }
        if s.contains("spot") || s.contains("dot") || s.contains("cow") || s.contains("dalmat") || s.contains("giraffe") || s.contains("leopard") { return .spots }
        if s.contains("panda") || s.contains("patch") { return .panda }
        if s.contains("belly") || s.contains("tux") || s.contains("chest") || s.contains("penguin") { return .belly }
        if s.contains("scale") || s.contains("dragon") || s.contains("mermaid") { return .scales }
        if s.contains("band") || s.contains("rainbow") || s.contains("gradient") { return .gradientBands }
        if s.contains("bandana") || s.contains("scarf") || s.contains("collar") { return .bandana }
        return .none
    }

    private static func parseTopFeature(_ raw: String) -> CustomTopFeature {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomTopFeature(rawValue: s) { return exact }
        if s.contains("mane") || s.contains("zebra") || s.contains("mohawk") { return .mane }
        if s.contains("unicorn") { return .unicornHorn }
        if s.contains("horse") || s.contains("pony") || s.contains("donkey") || s.contains("llama") { return .horseEars }
        if s.contains("floppy") || s.contains("dog") || s.contains("pup") || s.contains("lop") { return .floppyEars }
        if s.contains("antler") || s.contains("deer") || s.contains("elk") { return .antlers }
        if s.contains("fox") || s.contains("wolf") { return .foxEars }
        if s.contains("cat") || s.contains("kitty") || s.contains("tiger") { return .catEars }
        if s.contains("bunny") || s.contains("rabbit") || s.contains("hare") { return .bunnyEars }
        if s.contains("bear") || s.contains("panda") || s.contains("koala") { return .bearEars }
        if s.contains("crown") || s.contains("king") || s.contains("royal") { return .crown }
        if s.contains("halo") || s.contains("angel") { return .halo }
        if s.contains("crest") || s.contains("tuft") || s.contains("feather") || s.contains("bird") { return .crest }
        if s.contains("horn") || s.contains("dragon") || s.contains("demon") { return .horns }
        if s.contains("flame") || s.contains("fire") { return .flame }
        if s.contains("sprout") || s.contains("leaf") || s.contains("plant") { return .sprout }
        if s.contains("antenna") || s.contains("bot") { return .antenna }
        return .none
    }

    private static func parseSideFeature(_ raw: String) -> CustomSideFeature {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomSideFeature(rawValue: s) { return exact }
        if s.contains("tail") { return .tail }
        if s.contains("whisker") { return .whiskers }
        if s.contains("cape") || s.contains("cloak") { return .cape }
        if s.contains("angel") || s.contains("feather") { return .angelWings }
        if s.contains("bat") || s.contains("dragon") || s.contains("wing") { return .batWings }
        if s.contains("fin") || s.contains("gill") { return .fins }
        if s.contains("blush") || s.contains("cheek") { return .blush }
        if s.contains("headphone") || s.contains("earcup") { return .headphones }
        if s.contains("paw") || s.contains("hand") || s.contains("hoof") { return .paws }
        return .none
    }

    private static func parseMuzzle(_ raw: String) -> CustomMuzzleStyle {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomMuzzleStyle(rawValue: s) { return exact }
        if s.contains("snout") || s.contains("muzzle") || s.contains("horse") || s.contains("zebra") || s.contains("cow") || s.contains("nostril") { return .snout }
        if s.contains("beak") || s.contains("bill") || s.contains("bird") || s.contains("owl") || s.contains("penguin") { return .beak }
        if s.contains("cat") || s.contains("tiger") || s.contains("whisk") { return .catNose }
        if s.contains("pup") || s.contains("dog") || s.contains("bear") || s.contains("tongue") { return .pupNose }
        if s.contains("fang") || s.contains("vamp") || s.contains("shark") || s.contains("tooth") { return .fangs }
        if s.contains("cheek") || s.contains("cute") || s.contains("blush") { return .cheeky }
        return .smile
    }

    private static func parseEyeStyle(_ raw: String) -> CustomEyeStyle {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomEyeStyle(rawValue: s) { return exact }
        if s.contains("round") || s.contains("bright") || s.contains("animal") || s.contains("big") { return .roundBright }
        if s.contains("glass") || s.contains("nerd") || s.contains("spec") { return .glasses }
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
        if s.contains("bounce") || s.contains("hop") || s.contains("trot") || s.contains("gallop") { return .bounce }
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

    private static func parseIconPattern(_ raw: String) -> CustomIconPattern {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomIconPattern(rawValue: s) { return exact }
        if s.contains("stripe") || s.contains("zebra") || s.contains("tiger") { return .stripes }
        if s.contains("spot") || s.contains("dot") || s.contains("panda") { return .spots }
        return .none
    }

    private static func parseIconFace(_ raw: String) -> CustomIconFace? {
        let s = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = CustomIconFace(rawValue: s) { return exact }
        if s.contains("snout") || s.contains("muzzle") { return .snout }
        if s.contains("beak") { return .beak }
        if s.contains("visor") { return .visor }
        if s.contains("dot") || s.contains("eye") { return .dots }
        if s.contains("none") { return CustomIconFace.none }
        return nil
    }

    static func sanitizeHex(_ raw: String, ensureVisibleOnBlack: Bool) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .uppercased()
        if cleaned.count == 3 {
            cleaned = cleaned.map { "\($0)\($0)" }.joined()
        }
        guard cleaned.count == 6, let val = UInt32(cleaned, radix: 16) else {
            return ensureVisibleOnBlack ? "#8B5CF6" : "#141418"
        }
        var r = Double((val >> 16) & 0xFF) / 255.0
        var g = Double((val >> 8) & 0xFF) / 255.0
        var b = Double(val & 0xFF) / 255.0

        // Only lift pure-black primary bodies slightly to sleek charcoal so they stay visible against the black notch.
        // Never wash out dark markings/stripes/accents!
        if ensureVisibleOnBlack {
            let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
            if lum < 0.14 {
                let lift = 0.17 - lum
                r = min(1, r + lift)
                g = min(1, g + lift)
                b = min(1, b + lift * 1.15)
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
