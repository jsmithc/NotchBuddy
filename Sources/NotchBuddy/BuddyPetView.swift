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
    var size: CGFloat = 46
    var interactive: Bool = true

    @State private var floatPhase = false
    @State private var isBlinking = false
    @State private var petBounce = false
    @State private var showHeart = false
    @State private var orbitAngle: Double = 0
    @State private var blinkTimer: Timer?

    private var effectiveMood: BuddyMood {
        showHeart ? .happy : mood
    }

    var body: some View {
        ZStack {
            // Soft ambient glow behind pet
            Circle()
                .fill(color.opacity(effectiveMood == .thinking || effectiveMood == .searching ? 0.36 : 0.20))
                .frame(width: size * 1.12, height: size * 1.12)
                .blur(radius: size * 0.16)
                .scaleEffect(floatPhase ? 1.06 : 0.94)

            // Orbiting indicator dots when thinking or searching
            if effectiveMood == .thinking || effectiveMood == .searching {
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(effectiveMood == .searching ? Color.cyan : Color.white.opacity(0.9))
                            .frame(width: max(3, size * 0.09), height: max(3, size * 0.09))
                            .offset(y: -size * 0.56)
                            .rotationEffect(.degrees(orbitAngle + Double(i) * 120))
                    }
                }
            }

            // Main pet silhouette + face + accessory
            ZStack {
                petBody
                petFace
                accessoryOverlay
            }
            .frame(width: size, height: size)
            .offset(y: verticalOffset)
            .rotationEffect(.degrees(tiltDegrees))
            .scaleEffect(petBounce ? 1.14 : (effectiveMood == .speaking && floatPhase ? 1.05 : 1.0))

            // Heart/Sparkle pop when petted
            if showHeart {
                Image(systemName: "heart.fill")
                    .font(.system(size: max(9, size * 0.24)))
                    .foregroundStyle(.pink)
                    .offset(x: size * 0.36, y: -size * 0.42)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: size * 1.18, height: size * 1.18)
        .contentShape(Circle())
        .onTapGesture {
            guard interactive else { return }
            triggerPetReaction()
        }
        .onAppear {
            startAnimations()
        }
        .onDisappear {
            blinkTimer?.invalidate()
            blinkTimer = nil
        }
        .onChange(of: mood) { _, newMood in
            if newMood == .thinking || newMood == .searching {
                withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) {
                    orbitAngle = 360
                }
            } else {
                orbitAngle = 0
            }
        }
    }

    private var verticalOffset: CGFloat {
        switch effectiveMood {
        case .idle: return floatPhase ? -size * 0.05 : size * 0.03
        case .listening: return -size * 0.04
        case .thinking: return floatPhase ? -size * 0.06 : 0
        case .searching: return floatPhase ? -size * 0.09 : size * 0.02
        case .speaking: return floatPhase ? -size * 0.08 : size * 0.03
        case .happy: return -size * 0.10
        }
    }

    private var tiltDegrees: Double {
        switch effectiveMood {
        case .thinking: return floatPhase ? -6 : 6
        case .searching: return floatPhase ? 8 : -8
        case .listening: return -4
        case .happy: return floatPhase ? -5 : 5
        default: return 0
        }
    }

    @ViewBuilder
    private var petBody: some View {
        let grad = LinearGradient(
            colors: [color, color.opacity(0.68)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        switch kind {
        case .orb:
            // Sleek ChatGPT-style floating glossy orb
            ZStack {
                Circle()
                    .fill(grad)
                    .frame(width: size * 0.84, height: size * 0.84)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.28), lineWidth: max(0.8, size * 0.025))
                    )
                // Gloss highlight
                Ellipse()
                    .fill(Color.white.opacity(0.26))
                    .frame(width: size * 0.34, height: size * 0.16)
                    .offset(x: -size * 0.12, y: -size * 0.22)
                    .rotationEffect(.degrees(-20))
            }

        case .cat:
            // Mochi: Cute cat with animated ears
            ZStack {
                // Left & Right Ears
                PetTriangle()
                    .fill(color)
                    .frame(width: size * 0.28, height: size * 0.30)
                    .rotationEffect(.degrees(floatPhase ? -18 : -12))
                    .offset(x: -size * 0.24, y: -size * 0.30)
                PetTriangle()
                    .fill(color)
                    .frame(width: size * 0.28, height: size * 0.30)
                    .rotationEffect(.degrees(floatPhase ? 18 : 12))
                    .offset(x: size * 0.24, y: -size * 0.30)
                // Head
                RoundedRectangle(cornerRadius: size * 0.36)
                    .fill(grad)
                    .frame(width: size * 0.82, height: size * 0.72)
                    .offset(y: size * 0.05)
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.36)
                            .stroke(Color.white.opacity(0.22), lineWidth: max(0.7, size * 0.02))
                            .offset(y: size * 0.05)
                    )
            }

        case .pup:
            // Biscuit: Cheerful pup with floppy ears
            ZStack {
                // Floppy Ears
                Capsule()
                    .fill(color.opacity(0.72))
                    .frame(width: size * 0.22, height: size * 0.44)
                    .rotationEffect(.degrees(floatPhase ? 16 : 10))
                    .offset(x: -size * 0.36, y: size * 0.05)
                Capsule()
                    .fill(color.opacity(0.72))
                    .frame(width: size * 0.22, height: size * 0.44)
                    .rotationEffect(.degrees(floatPhase ? -16 : -10))
                    .offset(x: size * 0.36, y: size * 0.05)
                // Head
                RoundedRectangle(cornerRadius: size * 0.38)
                    .fill(grad)
                    .frame(width: size * 0.76, height: size * 0.74)
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.38)
                            .stroke(Color.white.opacity(0.22), lineWidth: max(0.7, size * 0.02))
                    )
                // Snout patch
                Ellipse()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: size * 0.34, height: size * 0.22)
                    .offset(y: size * 0.16)
            }

        case .spirit:
            // Bloop: Wiggly floating spirit / axolotl blob
            ZStack {
                // Side fins / gills
                ForEach([-1.0, 1.0], id: \.self) { side in
                    VStack(spacing: size * 0.04) {
                        Capsule().fill(color.opacity(0.8)).frame(width: size * 0.16, height: size * 0.06)
                        Capsule().fill(color.opacity(0.8)).frame(width: size * 0.18, height: size * 0.06)
                    }
                    .rotationEffect(.degrees(side * (floatPhase ? 14 : 4)))
                    .offset(x: side * size * 0.41, y: -size * 0.02)
                }
                RoundedRectangle(cornerRadius: size * 0.42)
                    .fill(grad)
                    .frame(width: size * 0.80, height: size * 0.80)
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.42)
                            .stroke(Color.white.opacity(0.25), lineWidth: max(0.8, size * 0.02))
                    )
            }

        case .bot:
            // Byte: Retro mini-bot with glowing antenna + visor
            ZStack {
                // Antenna
                Rectangle()
                    .fill(Color.white.opacity(0.55))
                    .frame(width: max(1.5, size * 0.045), height: size * 0.16)
                    .offset(y: -size * 0.40)
                Circle()
                    .fill(effectiveMood == .thinking ? Color.orange : (effectiveMood == .searching ? Color.cyan : Color.green))
                    .frame(width: size * 0.13, height: size * 0.13)
                    .offset(y: -size * 0.48)
                // Chassis
                RoundedRectangle(cornerRadius: size * 0.24)
                    .fill(grad)
                    .frame(width: size * 0.84, height: size * 0.68)
                    .offset(y: size * 0.05)
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.24)
                            .stroke(Color.white.opacity(0.25), lineWidth: max(0.8, size * 0.022))
                            .offset(y: size * 0.05)
                    )
                // Dark LED Visor
                RoundedRectangle(cornerRadius: size * 0.14)
                    .fill(Color.black.opacity(0.75))
                    .frame(width: size * 0.64, height: size * 0.34)
                    .offset(y: size * 0.04)
            }
        }
    }

    @ViewBuilder
    private var petFace: some View {
        let eyeColor: Color = (kind == .bot) ? .cyan : .black.opacity(0.88)
        let eyeW = max(2.5, size * 0.11)
        let eyeH: CGFloat = {
            if isBlinking { return max(1.2, size * 0.025) }
            if effectiveMood == .happy { return max(2.0, size * 0.06) }
            return max(3.0, size * 0.14)
        }()
        let lookOffsetX: CGFloat = {
            switch effectiveMood {
            case .searching: return floatPhase ? size * 0.05 : -size * 0.05
            case .thinking: return size * 0.03
            default: return 0
            }
        }()

        VStack(spacing: size * 0.05) {
            // Eyes
            HStack(spacing: size * 0.16) {
                ForEach(0..<2, id: \.self) { _ in
                    if effectiveMood == .happy {
                        // Happy ^ ^ eyes
                        PetHappyArc()
                            .stroke(eyeColor, style: StrokeStyle(lineWidth: max(1.5, size * 0.05), lineCap: .round))
                            .frame(width: eyeW * 1.15, height: eyeW * 0.7)
                    } else {
                        ZStack(alignment: .topTrailing) {
                            Capsule()
                                .fill(eyeColor)
                                .frame(width: eyeW, height: eyeH)
                            if !isBlinking && kind != .bot && size >= 24 {
                                Circle()
                                    .fill(Color.white.opacity(0.9))
                                    .frame(width: max(1.5, eyeW * 0.36), height: max(1.5, eyeW * 0.36))
                                    .offset(x: -eyeW * 0.15, y: eyeH * 0.16)
                            }
                        }
                    }
                }
            }
            .offset(x: lookOffsetX)

            // Mouth / Expression (for non-bot pets >= 26pt)
            if kind != .bot && size >= 24 {
                if effectiveMood == .speaking {
                    Capsule()
                        .fill(Color.black.opacity(0.75))
                        .frame(width: size * 0.12, height: floatPhase ? size * 0.09 : size * 0.04)
                } else if effectiveMood == .happy || effectiveMood == .listening {
                    PetSmileArc()
                        .stroke(Color.black.opacity(0.75), style: StrokeStyle(lineWidth: max(1.2, size * 0.038), lineCap: .round))
                        .frame(width: size * 0.16, height: size * 0.07)
                } else if effectiveMood == .thinking || effectiveMood == .searching {
                    Circle()
                        .fill(Color.black.opacity(0.65))
                        .frame(width: size * 0.07, height: size * 0.07)
                } else {
                    PetSmileArc()
                        .stroke(Color.black.opacity(0.6), style: StrokeStyle(lineWidth: max(1.1, size * 0.032), lineCap: .round))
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
                Capsule()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: size * 0.12, height: size * 0.26)
                    .offset(x: -size * 0.44, y: size * 0.04)
                Capsule()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: size * 0.12, height: size * 0.26)
                    .offset(x: size * 0.44, y: size * 0.04)
            }
        case .bow:
            Image(systemName: "sparkle")
                .font(.system(size: size * 0.24, weight: .bold))
                .foregroundStyle(.pink)
                .offset(x: size * 0.26, y: -size * 0.34)
        }
    }

    private func startAnimations() {
        withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
            floatPhase = true
        }
        if mood == .thinking || mood == .searching {
            withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) {
                orbitAngle = 360
            }
        }

        blinkTimer?.invalidate()
        blinkTimer = Timer.scheduledTimer(withTimeInterval: 3.6, repeats: true) { _ in
            Task { @MainActor in
                withAnimation(.easeInOut(duration: 0.08)) { isBlinking = true }
                try? await Task.sleep(for: .milliseconds(130))
                withAnimation(.easeInOut(duration: 0.08)) { isBlinking = false }
            }
        }
        if let blinkTimer {
            RunLoop.main.add(blinkTimer, forMode: .common)
        }
    }

    private func triggerPetReaction() {
        withAnimation(.spring(response: 0.24, dampingFraction: 0.55)) {
            petBounce = true
            showHeart = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.72)) {
                petBounce = false
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            withAnimation(.easeOut(duration: 0.25)) {
                showHeart = false
            }
        }
    }
}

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
