import SwiftUI

enum BuddyPetKind: String, CaseIterable, Codable, Identifiable {
    case orb = "Pip"
    case cat = "Mochi"
    case pup = "Biscuit"
    case spirit = "Bloop"
    case bot = "Byte"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .orb: return "Orb"
        case .cat: return "Cat"
        case .pup: return "Pup"
        case .spirit: return "Spirit"
        case .bot: return "Bot"
        }
    }
}

enum BuddyAccessory: String, CaseIterable, Codable, Identifiable {
    case none = "None"
    case halo = "Halo"
    case crown = "Crown"
    case headphones = "Phones"
    case bow = "Bow"

    var id: String { rawValue }
}

enum BuddyPetColor: String, CaseIterable, Codable, Identifiable {
    case matchAccent = "Accent"
    case lavender = "Lavender"
    case mint = "Mint"
    case coral = "Coral"
    case gold = "Gold"
    case sky = "Sky"

    var id: String { rawValue }

    func resolvedColor(accent: Color) -> Color {
        switch self {
        case .matchAccent: return accent
        case .lavender: return Color(red: 0.72, green: 0.52, blue: 1.00)
        case .mint: return Color(red: 0.24, green: 0.88, blue: 0.68)
        case .coral: return Color(red: 1.00, green: 0.45, blue: 0.45)
        case .gold: return Color(red: 1.00, green: 0.78, blue: 0.24)
        case .sky: return Color(red: 0.30, green: 0.78, blue: 1.00)
        }
    }
}

enum BuddyMood: Equatable {
    case idle
    case listening
    case thinking
    case searching
    case speaking
    case happy

    var label: String {
        switch self {
        case .idle: return "Ready"
        case .listening: return "Listening"
        case .thinking: return "Thinking"
        case .searching: return "Searching"
        case .speaking: return "Replying"
        case .happy: return "Happy!"
        }
    }
}

struct BuddyPetView: View {
    let kind: BuddyPetKind
    let accessory: BuddyAccessory
    let color: Color
    let mood: BuddyMood
    var customStyle: CustomBuddyStyle? = nil
    var size: CGFloat = 46
    var interactive: Bool = true

    @State private var floatPhase = false
    @State private var fastPhase = false
    @State private var isBlinking = false
    @State private var petBounce = false
    @State private var showHeart = false
    @State private var orbitAngle: Double = 0
    @State private var blinkTimer: Timer?

    private var effectiveMood: BuddyMood {
        showHeart ? .happy : mood
    }

    private var activePrimary: Color {
        customStyle?.primaryColor ?? color
    }

    private var activeSecondary: Color {
        customStyle?.secondaryColor ?? color.opacity(0.68)
    }

    private var activeAccent: Color {
        customStyle?.accentColor ?? .white
    }

    var body: some View {
        ZStack {
            // Ambient Aura Layer (always animated!)
            auraLayer

            // Orbiting status dots when thinking or searching
            if effectiveMood == .thinking || effectiveMood == .searching {
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(effectiveMood == .searching ? Color.cyan : Color.white.opacity(0.92))
                            .frame(width: max(3, size * 0.09), height: max(3, size * 0.09))
                            .offset(y: -size * 0.56)
                            .rotationEffect(.degrees(orbitAngle + Double(i) * 120))
                    }
                }
            }

            // Main Pet Body + Face + Accessory
            ZStack {
                if let custom = customStyle {
                    customPetBody(custom)
                    customPetFace(custom)
                } else {
                    presetPetBody
                    presetPetFace
                }
                accessoryOverlay
            }
            .frame(width: size, height: size)
            .offset(x: horizontalOffset, y: verticalOffset)
            .rotationEffect(.degrees(tiltDegrees))
            .scaleEffect(x: scaleX, y: scaleY)

            // Heart pop when petted
            if showHeart {
                Image(systemName: "heart.fill")
                    .font(.system(size: max(9, size * 0.24)))
                    .foregroundStyle(.pink)
                    .offset(x: size * 0.36, y: -size * 0.42)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: size * 1.22, height: size * 1.22)
        .contentShape(Circle())
        .onTapGesture {
            guard interactive else { return }
            triggerPetReaction()
        }
        .onAppear { startAnimations() }
        .onDisappear {
            blinkTimer?.invalidate()
            blinkTimer = nil
        }
    }

    // MARK: - Continuous Animation Kinematics

    private var horizontalOffset: CGFloat {
        guard let custom = customStyle else { return 0 }
        switch custom.motion {
        case .orbit: return floatPhase ? size * 0.05 : -size * 0.05
        case .wiggle: return fastPhase ? size * 0.03 : -size * 0.03
        default: return 0
        }
    }

    private var verticalOffset: CGFloat {
        if effectiveMood == .happy { return -size * 0.11 }
        if effectiveMood == .searching { return floatPhase ? -size * 0.09 : size * 0.02 }
        if effectiveMood == .speaking { return fastPhase ? -size * 0.08 : size * 0.03 }

        if let custom = customStyle {
            switch custom.motion {
            case .bounce: return fastPhase ? -size * 0.11 : size * 0.04
            case .float: return floatPhase ? -size * 0.07 : size * 0.04
            case .orbit: return fastPhase ? -size * 0.06 : size * 0.05
            case .pulse: return floatPhase ? -size * 0.03 : size * 0.02
            case .wiggle: return floatPhase ? -size * 0.04 : size * 0.02
            }
        }
        switch effectiveMood {
        case .listening: return -size * 0.04
        case .thinking: return floatPhase ? -size * 0.06 : 0
        default: return floatPhase ? -size * 0.05 : size * 0.03
        }
    }

    private var tiltDegrees: Double {
        switch effectiveMood {
        case .thinking: return floatPhase ? -7 : 7
        case .searching: return fastPhase ? 9 : -9
        case .listening: return -4
        case .happy: return fastPhase ? -6 : 6
        default:
            if let custom = customStyle {
                switch custom.motion {
                case .wiggle: return fastPhase ? -8 : 8
                case .orbit: return floatPhase ? 5 : -5
                default: return 0
                }
            }
            return 0
        }
    }

    private var scaleX: CGFloat {
        if petBounce { return 1.15 }
        if let custom = customStyle {
            switch custom.motion {
            case .bounce: return fastPhase ? 0.94 : 1.07
            case .pulse: return floatPhase ? 1.07 : 0.95
            default: break
            }
        }
        return (effectiveMood == .speaking && fastPhase) ? 1.05 : 1.0
    }

    private var scaleY: CGFloat {
        if petBounce { return 1.15 }
        if let custom = customStyle {
            switch custom.motion {
            case .bounce: return fastPhase ? 1.08 : 0.93
            case .pulse: return floatPhase ? 1.07 : 0.95
            default: break
            }
        }
        return (effectiveMood == .speaking && fastPhase) ? 1.05 : 1.0
    }

    // MARK: - Ambient Animated Aura Layer

    @ViewBuilder
    private var auraLayer: some View {
        let aura = customStyle?.aura ?? .glow
        ZStack {
            Circle()
                .fill(activePrimary.opacity(effectiveMood == .thinking || effectiveMood == .searching ? 0.36 : 0.22))
                .frame(width: size * 1.12, height: size * 1.12)
                .blur(radius: size * 0.16)
                .scaleEffect(floatPhase ? 1.08 : 0.92)

            if size >= 24 {
                switch aura {
                case .glow:
                    EmptyView()
                case .sparkles:
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: "sparkle")
                            .font(.system(size: max(6, size * 0.16), weight: .bold))
                            .foregroundStyle(activeAccent.opacity(floatPhase ? 0.95 : 0.45))
                            .offset(y: -size * 0.56)
                            .rotationEffect(.degrees(orbitAngle * 0.6 + Double(i) * 120))
                    }
                case .fireflies:
                    ForEach(0..<4, id: \.self) { i in
                        Circle()
                            .fill(activeAccent.opacity(fastPhase ? 0.95 : 0.45))
                            .frame(width: max(3, size * 0.085), height: max(3, size * 0.085))
                            .blur(radius: 0.6)
                            .offset(y: -size * 0.54)
                            .rotationEffect(.degrees(orbitAngle * 0.5 + Double(i) * 90))
                    }
                case .embers:
                    ForEach(0..<4, id: \.self) { i in
                        let xOff = CGFloat([-0.34, -0.14, 0.16, 0.36][i]) * size
                        let yTravel = floatPhase ? -size * 0.54 : size * 0.18
                        Circle()
                            .fill(i % 2 == 0 ? activeAccent : Color.orange)
                            .frame(width: max(2.5, size * 0.08), height: max(2.5, size * 0.08))
                            .offset(x: xOff, y: yTravel + CGFloat(i % 2) * size * 0.12)
                            .opacity(floatPhase ? 0.2 : 0.95)
                    }
                case .rings:
                    Circle()
                        .stroke(activeAccent.opacity(floatPhase ? 0.15 : 0.65), lineWidth: max(1, size * 0.03))
                        .frame(width: size * (floatPhase ? 1.16 : 0.88), height: size * (floatPhase ? 1.16 : 0.88))
                case .hearts:
                    ForEach(0..<2, id: \.self) { i in
                        Image(systemName: "heart.fill")
                            .font(.system(size: max(6, size * 0.15)))
                            .foregroundStyle(activeAccent.opacity(floatPhase ? 0.85 : 0.35))
                            .offset(
                                x: (i == 0 ? -0.44 : 0.44) * size,
                                y: (floatPhase ? -0.34 : -0.12) * size
                            )
                    }
                }
            }
        }
    }

    // MARK: - Custom Designed Pet Renderer

    @ViewBuilder
    private func customPetBody(_ style: CustomBuddyStyle) -> some View {
        let grad = LinearGradient(
            colors: [style.primaryColor, style.secondaryColor],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        ZStack {
            // 1. Animated Side Features (behind body)
            customSideFeature(style.sideFeature, primary: style.primaryColor, accent: style.accentColor)

            // 2. Animated Top Features (ears/horns/sprout/flame/antenna)
            customTopFeature(style.topFeature, primary: style.primaryColor, accent: style.accentColor)

            // 3. Body Silhouette
            Group {
                switch style.bodyShape {
                case .round:
                    Circle()
                        .fill(grad)
                        .frame(width: size * 0.80, height: size * 0.80)
                        .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: max(0.8, size * 0.025)))
                case .squircle:
                    RoundedRectangle(cornerRadius: size * 0.26)
                        .fill(grad)
                        .frame(width: size * 0.78, height: size * 0.74)
                        .overlay(RoundedRectangle(cornerRadius: size * 0.26).stroke(Color.white.opacity(0.26), lineWidth: max(0.8, size * 0.024)))
                case .oval:
                    Capsule()
                        .fill(grad)
                        .frame(width: size * 0.68, height: size * 0.84)
                        .overlay(Capsule().stroke(Color.white.opacity(0.26), lineWidth: max(0.8, size * 0.024)))
                case .diamond:
                    PetDiamondShape()
                        .fill(grad)
                        .frame(width: size * 0.82, height: size * 0.84)
                        .overlay(PetDiamondShape().stroke(style.accentColor.opacity(0.55), lineWidth: max(0.9, size * 0.026)))
                case .cloud:
                    PetCloudShape()
                        .fill(grad)
                        .frame(width: size * 0.88, height: size * 0.74)
                        .overlay(PetCloudShape().stroke(Color.white.opacity(0.32), lineWidth: max(0.8, size * 0.022)))
                case .hex:
                    PetHexShape()
                        .fill(grad)
                        .frame(width: size * 0.82, height: size * 0.78)
                        .overlay(PetHexShape().stroke(style.accentColor.opacity(0.5), lineWidth: max(0.9, size * 0.026)))
                }
            }

            // Gloss highlight
            Ellipse()
                .fill(Color.white.opacity(0.22))
                .frame(width: size * 0.30, height: size * 0.13)
                .offset(x: -size * 0.10, y: -size * 0.22)
                .rotationEffect(.degrees(-16))

            // 4. Foreground side accents (blush, headphones, paws)
            if style.sideFeature == .blush {
                HStack(spacing: size * 0.36) {
                    Ellipse().fill(style.accentColor.opacity(0.55)).frame(width: size * 0.14, height: size * 0.08)
                    Ellipse().fill(style.accentColor.opacity(0.55)).frame(width: size * 0.14, height: size * 0.08)
                }
                .offset(y: size * 0.12)
            } else if style.sideFeature == .headphones {
                ZStack {
                    Circle()
                        .trim(from: 0.56, to: 0.94)
                        .stroke(style.accentColor, style: StrokeStyle(lineWidth: max(1.8, size * 0.065), lineCap: .round))
                        .frame(width: size * 0.90, height: size * 0.90)
                    Capsule().fill(style.accentColor).frame(width: size * 0.13, height: size * 0.28).offset(x: -size * 0.43, y: size * 0.03)
                    Capsule().fill(style.accentColor).frame(width: size * 0.13, height: size * 0.28).offset(x: size * 0.43, y: size * 0.03)
                }
            } else if style.sideFeature == .paws {
                HStack(spacing: size * 0.48) {
                    Circle().fill(style.accentColor).frame(width: size * 0.16, height: size * 0.16).offset(y: fastPhase ? -size * 0.04 : size * 0.04)
                    Circle().fill(style.accentColor).frame(width: size * 0.16, height: size * 0.16).offset(y: fastPhase ? size * 0.04 : -size * 0.04)
                }
                .offset(y: size * 0.20)
            }
        }
    }

    @ViewBuilder
    private func customTopFeature(_ feature: CustomTopFeature, primary: Color, accent: Color) -> some View {
        switch feature {
        case .none:
            EmptyView()
        case .catEars:
            ZStack {
                PetTriangle().fill(primary).frame(width: size * 0.26, height: size * 0.28)
                    .overlay(PetTriangle().fill(accent.opacity(0.6)).scaleEffect(0.55).offset(y: size * 0.03))
                    .rotationEffect(.degrees(fastPhase ? -20 : -13)).offset(x: -size * 0.24, y: -size * 0.33)
                PetTriangle().fill(primary).frame(width: size * 0.26, height: size * 0.28)
                    .overlay(PetTriangle().fill(accent.opacity(0.6)).scaleEffect(0.55).offset(y: size * 0.03))
                    .rotationEffect(.degrees(fastPhase ? 20 : 13)).offset(x: size * 0.24, y: -size * 0.33)
            }
        case .foxEars:
            ZStack {
                PetTriangle().fill(primary).frame(width: size * 0.32, height: size * 0.36)
                    .overlay(PetTriangle().fill(accent).scaleEffect(0.45).offset(y: -size * 0.06))
                    .rotationEffect(.degrees(fastPhase ? -24 : -16)).offset(x: -size * 0.26, y: -size * 0.34)
                PetTriangle().fill(primary).frame(width: size * 0.32, height: size * 0.36)
                    .overlay(PetTriangle().fill(accent).scaleEffect(0.45).offset(y: -size * 0.06))
                    .rotationEffect(.degrees(fastPhase ? 24 : 16)).offset(x: size * 0.26, y: -size * 0.34)
            }
        case .bunnyEars:
            ZStack {
                Capsule().fill(primary).frame(width: size * 0.16, height: size * 0.40)
                    .overlay(Capsule().fill(accent.opacity(0.65)).frame(width: size * 0.07, height: size * 0.26))
                    .rotationEffect(.degrees(fastPhase ? -16 : -8)).offset(x: -size * 0.18, y: -size * 0.42)
                Capsule().fill(primary).frame(width: size * 0.16, height: size * 0.40)
                    .overlay(Capsule().fill(accent.opacity(0.65)).frame(width: size * 0.07, height: size * 0.26))
                    .rotationEffect(.degrees(fastPhase ? 16 : 8)).offset(x: size * 0.18, y: -size * 0.42)
            }
        case .bearEars:
            ZStack {
                Circle().fill(primary).frame(width: size * 0.26, height: size * 0.26)
                    .overlay(Circle().fill(accent.opacity(0.55)).scaleEffect(0.52))
                    .offset(x: -size * 0.28, y: -size * 0.30)
                Circle().fill(primary).frame(width: size * 0.26, height: size * 0.26)
                    .overlay(Circle().fill(accent.opacity(0.55)).scaleEffect(0.52))
                    .offset(x: size * 0.28, y: -size * 0.30)
            }
        case .horns:
            ZStack {
                PetTriangle().fill(accent).frame(width: size * 0.18, height: size * 0.30)
                    .rotationEffect(.degrees(-28)).offset(x: -size * 0.22, y: -size * 0.38)
                PetTriangle().fill(accent).frame(width: size * 0.18, height: size * 0.30)
                    .rotationEffect(.degrees(28)).offset(x: size * 0.22, y: -size * 0.38)
            }
        case .antenna:
            ZStack {
                Rectangle().fill(Color.white.opacity(0.65)).frame(width: max(1.5, size * 0.045), height: size * 0.20)
                    .offset(y: -size * 0.44)
                Circle().fill(accent).frame(width: size * 0.14, height: size * 0.14)
                    .shadow(color: accent, radius: 4)
                    .scaleEffect(fastPhase ? 1.15 : 0.9)
                    .offset(y: -size * 0.54)
            }
            .rotationEffect(.degrees(floatPhase ? 6 : -6), anchor: .center)
        case .sprout:
            ZStack {
                Rectangle().fill(Color.green).frame(width: max(1.6, size * 0.045), height: size * 0.18)
                    .offset(y: -size * 0.43)
                Ellipse().fill(Color.green).frame(width: size * 0.20, height: size * 0.11)
                    .rotationEffect(.degrees(floatPhase ? -30 : -18))
                    .offset(x: -size * 0.09, y: -size * 0.51)
                Ellipse().fill(accent).frame(width: size * 0.18, height: size * 0.10)
                    .rotationEffect(.degrees(floatPhase ? 30 : 18))
                    .offset(x: size * 0.08, y: -size * 0.52)
            }
        case .flame:
            ZStack {
                PetTriangle().fill(Color.orange).frame(width: size * 0.30, height: size * 0.34)
                    .scaleEffect(x: fastPhase ? 1.08 : 0.92, y: fastPhase ? 1.16 : 0.88)
                    .offset(y: -size * 0.44)
                PetTriangle().fill(accent).frame(width: size * 0.17, height: size * 0.22)
                    .scaleEffect(x: fastPhase ? 0.92 : 1.10, y: fastPhase ? 0.90 : 1.15)
                    .offset(y: -size * 0.41)
            }
        }
    }

    @ViewBuilder
    private func customSideFeature(_ feature: CustomSideFeature, primary: Color, accent: Color) -> some View {
        switch feature {
        case .angelWings:
            HStack(spacing: size * 0.58) {
                Ellipse().fill(Color.white.opacity(0.92)).frame(width: size * 0.28, height: size * 0.18)
                    .rotationEffect(.degrees(fastPhase ? -30 : -8))
                Ellipse().fill(Color.white.opacity(0.92)).frame(width: size * 0.28, height: size * 0.18)
                    .rotationEffect(.degrees(fastPhase ? 30 : 8))
            }
            .offset(y: -size * 0.04)
        case .batWings:
            HStack(spacing: size * 0.56) {
                PetTriangle().fill(accent.opacity(0.88)).frame(width: size * 0.30, height: size * 0.24)
                    .rotationEffect(.degrees(fastPhase ? -105 : -78))
                PetTriangle().fill(accent.opacity(0.88)).frame(width: size * 0.30, height: size * 0.24)
                    .rotationEffect(.degrees(fastPhase ? 105 : 78))
            }
            .offset(y: -size * 0.02)
        case .fins:
            HStack(spacing: size * 0.64) {
                VStack(spacing: size * 0.04) {
                    Capsule().fill(accent).frame(width: size * 0.16, height: size * 0.06)
                    Capsule().fill(primary.opacity(0.85)).frame(width: size * 0.18, height: size * 0.06)
                }
                .rotationEffect(.degrees(fastPhase ? -16 : -4))
                VStack(spacing: size * 0.04) {
                    Capsule().fill(accent).frame(width: size * 0.16, height: size * 0.06)
                    Capsule().fill(primary.opacity(0.85)).frame(width: size * 0.18, height: size * 0.06)
                }
                .rotationEffect(.degrees(fastPhase ? 16 : 4))
            }
        case .none, .blush, .headphones, .paws:
            EmptyView()
        }
    }

    @ViewBuilder
    private func customPetFace(_ style: CustomBuddyStyle) -> some View {
        let lookX: CGFloat = effectiveMood == .searching ? (fastPhase ? size * 0.05 : -size * 0.05) : (effectiveMood == .thinking ? size * 0.03 : 0)

        ZStack {
            if style.eyeStyle == .visor {
                RoundedRectangle(cornerRadius: size * 0.14)
                    .fill(Color.black.opacity(0.82))
                    .frame(width: size * 0.60, height: size * 0.26)
                    .overlay(
                        HStack(spacing: size * 0.14) {
                            Capsule().fill(style.accentColor).frame(width: size * 0.13, height: isBlinking ? 1.5 : size * 0.07)
                            Capsule().fill(style.accentColor).frame(width: size * 0.13, height: isBlinking ? 1.5 : size * 0.07)
                        }
                        .offset(x: lookX)
                    )
            } else {
                VStack(spacing: size * 0.05) {
                    HStack(spacing: size * 0.16) {
                        ForEach(0..<2, id: \.self) { _ in
                            customEye(style.eyeStyle, accent: style.accentColor)
                        }
                    }
                    .offset(x: lookX)

                    if size >= 24 {
                        if effectiveMood == .speaking {
                            Capsule().fill(Color.black.opacity(0.75))
                                .frame(width: size * 0.12, height: fastPhase ? size * 0.09 : size * 0.04)
                        } else if effectiveMood == .thinking || effectiveMood == .searching {
                            Circle().fill(Color.black.opacity(0.65)).frame(width: size * 0.065, height: size * 0.065)
                        } else {
                            PetSmileArc().stroke(Color.black.opacity(0.72), style: StrokeStyle(lineWidth: max(1.2, size * 0.036), lineCap: .round))
                                .frame(width: size * 0.14, height: size * 0.06)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func customEye(_ eyeStyle: CustomEyeStyle, accent: Color) -> some View {
        let w = max(2.5, size * 0.115)
        if effectiveMood == .happy {
            PetHappyArc()
                .stroke(Color.black.opacity(0.85), style: StrokeStyle(lineWidth: max(1.5, size * 0.05), lineCap: .round))
                .frame(width: w * 1.15, height: w * 0.7)
        } else if isBlinking {
            Capsule().fill(Color.black.opacity(0.85)).frame(width: w, height: max(1.2, size * 0.025))
        } else {
            switch eyeStyle {
            case .kawaii:
                ZStack(alignment: .topTrailing) {
                    Capsule().fill(Color.black.opacity(0.88)).frame(width: w, height: max(3, size * 0.14))
                    if size >= 22 {
                        Circle().fill(Color.white.opacity(0.95)).frame(width: max(1.5, w * 0.38), height: max(1.5, w * 0.38))
                            .offset(x: -w * 0.14, y: size * 0.025)
                    }
                }
            case .sleepy:
                ZStack(alignment: .bottom) {
                    Capsule().fill(Color.black.opacity(0.85)).frame(width: w * 1.1, height: max(2.2, size * 0.065))
                }
            case .starry:
                ZStack {
                    Circle().fill(Color.black.opacity(0.88)).frame(width: w * 1.15, height: w * 1.15)
                    Image(systemName: "sparkle")
                        .font(.system(size: max(4, w * 0.78), weight: .bold))
                        .foregroundStyle(accent)
                }
            case .cat:
                ZStack {
                    Ellipse().fill(accent).frame(width: w * 1.15, height: max(3, size * 0.13))
                    Capsule().fill(Color.black.opacity(0.9)).frame(width: max(1.6, w * 0.35), height: max(2.6, size * 0.11))
                }
            case .neonDots:
                Circle()
                    .fill(accent)
                    .frame(width: w, height: w)
                    .shadow(color: accent, radius: 3)
            case .visor:
                EmptyView()
            }
        }
    }

    // MARK: - Built-in Preset Pets (Pip, Mochi, Biscuit, Bloop, Byte)

    @ViewBuilder
    private var presetPetBody: some View {
        let grad = LinearGradient(
            colors: [color, color.opacity(0.68)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        switch kind {
        case .orb:
            ZStack {
                Circle()
                    .fill(grad)
                    .frame(width: size * 0.84, height: size * 0.84)
                    .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: max(0.8, size * 0.025)))
                Ellipse()
                    .fill(Color.white.opacity(0.26))
                    .frame(width: size * 0.34, height: size * 0.16)
                    .offset(x: -size * 0.12, y: -size * 0.22)
                    .rotationEffect(.degrees(-20))
            }
        case .cat:
            ZStack {
                PetTriangle().fill(color).frame(width: size * 0.28, height: size * 0.30)
                    .rotationEffect(.degrees(floatPhase ? -18 : -12)).offset(x: -size * 0.24, y: -size * 0.30)
                PetTriangle().fill(color).frame(width: size * 0.28, height: size * 0.30)
                    .rotationEffect(.degrees(floatPhase ? 18 : 12)).offset(x: size * 0.24, y: -size * 0.30)
                RoundedRectangle(cornerRadius: size * 0.36).fill(grad).frame(width: size * 0.82, height: size * 0.72).offset(y: size * 0.05)
                    .overlay(RoundedRectangle(cornerRadius: size * 0.36).stroke(Color.white.opacity(0.22), lineWidth: max(0.7, size * 0.02)).offset(y: size * 0.05))
            }
        case .pup:
            ZStack {
                Capsule().fill(color.opacity(0.72)).frame(width: size * 0.22, height: size * 0.44)
                    .rotationEffect(.degrees(floatPhase ? 16 : 10)).offset(x: -size * 0.36, y: size * 0.05)
                Capsule().fill(color.opacity(0.72)).frame(width: size * 0.22, height: size * 0.44)
                    .rotationEffect(.degrees(floatPhase ? -16 : -10)).offset(x: size * 0.36, y: size * 0.05)
                RoundedRectangle(cornerRadius: size * 0.38).fill(grad).frame(width: size * 0.76, height: size * 0.74)
                    .overlay(RoundedRectangle(cornerRadius: size * 0.38).stroke(Color.white.opacity(0.22), lineWidth: max(0.7, size * 0.02)))
                Ellipse().fill(Color.white.opacity(0.22)).frame(width: size * 0.34, height: size * 0.22).offset(y: size * 0.16)
            }
        case .spirit:
            ZStack {
                ForEach([-1.0, 1.0], id: \.self) { side in
                    VStack(spacing: size * 0.04) {
                        Capsule().fill(color.opacity(0.8)).frame(width: size * 0.16, height: size * 0.06)
                        Capsule().fill(color.opacity(0.8)).frame(width: size * 0.18, height: size * 0.06)
                    }
                    .rotationEffect(.degrees(side * (floatPhase ? 14 : 4)))
                    .offset(x: side * size * 0.41, y: -size * 0.02)
                }
                RoundedRectangle(cornerRadius: size * 0.42).fill(grad).frame(width: size * 0.80, height: size * 0.80)
                    .overlay(RoundedRectangle(cornerRadius: size * 0.42).stroke(Color.white.opacity(0.25), lineWidth: max(0.8, size * 0.02)))
            }
        case .bot:
            ZStack {
                Rectangle().fill(Color.white.opacity(0.55)).frame(width: max(1.5, size * 0.045), height: size * 0.16).offset(y: -size * 0.40)
                Circle().fill(effectiveMood == .thinking ? Color.orange : (effectiveMood == .searching ? Color.cyan : Color.green))
                    .frame(width: size * 0.13, height: size * 0.13).offset(y: -size * 0.48)
                RoundedRectangle(cornerRadius: size * 0.24).fill(grad).frame(width: size * 0.84, height: size * 0.68).offset(y: size * 0.05)
                    .overlay(RoundedRectangle(cornerRadius: size * 0.24).stroke(Color.white.opacity(0.25), lineWidth: max(0.8, size * 0.022)).offset(y: size * 0.05))
                RoundedRectangle(cornerRadius: size * 0.14).fill(Color.black.opacity(0.75)).frame(width: size * 0.64, height: size * 0.34).offset(y: size * 0.04)
            }
        }
    }

    @ViewBuilder
    private var presetPetFace: some View {
        let eyeColor: Color = (kind == .bot) ? .cyan : .black.opacity(0.88)
        let eyeW = max(2.5, size * 0.11)
        let eyeH: CGFloat = isBlinking ? max(1.2, size * 0.025) : (effectiveMood == .happy ? max(2.0, size * 0.06) : max(3.0, size * 0.14))
        let lookOffsetX: CGFloat = effectiveMood == .searching ? (floatPhase ? size * 0.05 : -size * 0.05) : (effectiveMood == .thinking ? size * 0.03 : 0)

        VStack(spacing: size * 0.05) {
            HStack(spacing: size * 0.16) {
                ForEach(0..<2, id: \.self) { _ in
                    if effectiveMood == .happy {
                        PetHappyArc()
                            .stroke(eyeColor, style: StrokeStyle(lineWidth: max(1.5, size * 0.05), lineCap: .round))
                            .frame(width: eyeW * 1.15, height: eyeW * 0.7)
                    } else {
                        ZStack(alignment: .topTrailing) {
                            Capsule().fill(eyeColor).frame(width: eyeW, height: eyeH)
                            if !isBlinking && kind != .bot && size >= 24 {
                                Circle().fill(Color.white.opacity(0.9))
                                    .frame(width: max(1.5, eyeW * 0.36), height: max(1.5, eyeW * 0.36))
                                    .offset(x: -eyeW * 0.15, y: eyeH * 0.16)
                            }
                        }
                    }
                }
            }
            .offset(x: lookOffsetX)

            if kind != .bot && size >= 24 {
                if effectiveMood == .speaking {
                    Capsule().fill(Color.black.opacity(0.75)).frame(width: size * 0.12, height: floatPhase ? size * 0.09 : size * 0.04)
                } else if effectiveMood == .happy || effectiveMood == .listening {
                    PetSmileArc().stroke(Color.black.opacity(0.75), style: StrokeStyle(lineWidth: max(1.2, size * 0.038), lineCap: .round))
                        .frame(width: size * 0.16, height: size * 0.07)
                } else if effectiveMood == .thinking || effectiveMood == .searching {
                    Circle().fill(Color.black.opacity(0.65)).frame(width: size * 0.07, height: size * 0.07)
                } else {
                    PetSmileArc().stroke(Color.black.opacity(0.6), style: StrokeStyle(lineWidth: max(1.1, size * 0.032), lineCap: .round))
                        .frame(width: size * 0.12, height: size * 0.05)
                }
            }
        }
        .offset(y: kind == .cat || kind == .bot ? size * 0.05 : size * 0.02)
    }

    @ViewBuilder
    private var accessoryOverlay: some View {
        switch accessory {
        case .none:
            EmptyView()
        case .halo:
            Ellipse()
                .stroke(Color.yellow.opacity(0.9), lineWidth: max(1.5, size * 0.05))
                .frame(width: size * 0.56, height: size * 0.16)
                .offset(y: -size * 0.52)
        case .crown:
            Image(systemName: "crown.fill")
                .font(.system(size: size * 0.28))
                .foregroundStyle(Color.yellow)
                .offset(y: -size * 0.46)
        case .headphones:
            ZStack {
                Circle()
                    .trim(from: 0.55, to: 0.95)
                    .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: max(2, size * 0.07), lineCap: .round))
                    .frame(width: size * 0.92, height: size * 0.92)
                Capsule().fill(Color.white.opacity(0.9)).frame(width: size * 0.12, height: size * 0.26).offset(x: -size * 0.44, y: size * 0.04)
                Capsule().fill(Color.white.opacity(0.9)).frame(width: size * 0.12, height: size * 0.26).offset(x: size * 0.44, y: size * 0.04)
            }
        case .bow:
            Image(systemName: "sparkle")
                .font(.system(size: size * 0.24, weight: .bold))
                .foregroundStyle(.pink)
                .offset(x: size * 0.26, y: -size * 0.34)
        }
    }

    private func startAnimations() {
        withAnimation(.easeInOut(duration: 1.55).repeatForever(autoreverses: true)) {
            floatPhase = true
        }
        withAnimation(.easeInOut(duration: 0.72).repeatForever(autoreverses: true)) {
            fastPhase = true
        }
        withAnimation(.linear(duration: 4.5).repeatForever(autoreverses: false)) {
            orbitAngle = 360
        }

        blinkTimer?.invalidate()
        blinkTimer = Timer.scheduledTimer(withTimeInterval: 3.6, repeats: true) { _ in
            Task { @MainActor in
                withAnimation(.easeInOut(duration: 0.08)) { isBlinking = true }
                try? await Task.sleep(for: .milliseconds(130))
                withAnimation(.easeInOut(duration: 0.08)) { isBlinking = false }
            }
        }
        if let blinkTimer { RunLoop.main.add(blinkTimer, forMode: .common) }
    }

    private func triggerPetReaction() {
        withAnimation(.spring(response: 0.24, dampingFraction: 0.55)) {
            petBounce = true
            showHeart = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.72)) { petBounce = false }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            withAnimation(.easeOut(duration: 0.25)) { showHeart = false }
        }
    }
}

// MARK: - Custom Vector Shapes

private struct PetTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct PetDiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = rect.width * 0.08
        p.move(to: CGPoint(x: rect.midX, y: rect.minY + r))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.midY), control: CGPoint(x: rect.maxX - r * 0.4, y: rect.minY + rect.height * 0.25))
        p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY - r), control: CGPoint(x: rect.maxX - r * 0.4, y: rect.maxY - rect.height * 0.25))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.midY), control: CGPoint(x: rect.minX + r * 0.4, y: rect.maxY - rect.height * 0.25))
        p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY + r), control: CGPoint(x: rect.minX + r * 0.4, y: rect.minY + rect.height * 0.25))
        p.closeSubpath()
        return p
    }
}

private struct PetHexShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width
        let h = rect.height
        let pts = [
            CGPoint(x: rect.minX + w * 0.24, y: rect.minY + h * 0.06),
            CGPoint(x: rect.maxX - w * 0.24, y: rect.minY + h * 0.06),
            CGPoint(x: rect.maxX - w * 0.04, y: rect.midY),
            CGPoint(x: rect.maxX - w * 0.24, y: rect.maxY - h * 0.06),
            CGPoint(x: rect.minX + w * 0.24, y: rect.maxY - h * 0.06),
            CGPoint(x: rect.minX + w * 0.04, y: rect.midY)
        ]
        p.move(to: pts[0])
        for pt in pts.dropFirst() { p.addLine(to: pt) }
        p.closeSubpath()
        return p
    }
}

private struct PetCloudShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width
        let h = rect.height
        p.addEllipse(in: CGRect(x: rect.minX + w * 0.04, y: rect.minY + h * 0.30, width: w * 0.44, height: h * 0.56))
        p.addEllipse(in: CGRect(x: rect.minX + w * 0.52, y: rect.minY + h * 0.30, width: w * 0.44, height: h * 0.56))
        p.addEllipse(in: CGRect(x: rect.minX + w * 0.20, y: rect.minY + h * 0.08, width: w * 0.60, height: h * 0.72))
        p.addRoundedRect(in: CGRect(x: rect.minX + w * 0.14, y: rect.minY + h * 0.44, width: w * 0.72, height: h * 0.44), cornerSize: CGSize(width: h * 0.22, height: h * 0.22))
        return p
    }
}

private struct PetHappyArc: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.2))
        return p
    }
}

private struct PetSmileArc: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.maxY * 1.4))
        return p
    }
}
