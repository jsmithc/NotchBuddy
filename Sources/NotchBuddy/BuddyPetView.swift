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

/// 60fps continuous-phase animated Buddy renderer for all 5 default Buddys and every AI-designed CustomBuddyStyle.
struct BuddyPetView: View {
    let kind: BuddyPetKind
    let accessory: BuddyAccessory
    let color: Color
    let mood: BuddyMood
    var customStyle: CustomBuddyStyle? = nil
    var size: CGFloat = 46
    var interactive: Bool = true
    var fixedTime: Double? = nil

    @State private var petImpulseAt: Double = -10
    @State private var showHeart = false

    private var effectiveMood: BuddyMood {
        showHeart ? .happy : mood
    }

    private var activePrimary: Color {
        customStyle?.primaryColor ?? color
    }

    private var activeSecondary: Color {
        customStyle?.secondaryColor ?? color.opacity(0.62)
    }

    private var activeAccent: Color {
        customStyle?.accentColor ?? .white
    }

    var body: some View {
        Group {
            if let fixedTime {
                renderedPet(at: fixedTime)
            } else {
                TimelineView(.animation(minimumInterval: interactive ? (1.0 / 60.0) : (1.0 / 30.0))) { context in
                    renderedPet(at: context.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .frame(width: size * 1.28, height: size * 1.28)
        .contentShape(Circle())
        .onTapGesture {
            guard interactive else { return }
            triggerPetReaction()
        }
    }

    private func triggerPetReaction() {
        petImpulseAt = Date().timeIntervalSinceReferenceDate
        withAnimation(.spring(response: 0.24, dampingFraction: 0.60)) {
            showHeart = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation(.easeOut(duration: 0.25)) {
                showHeart = false
            }
        }
    }

    // MARK: - Frame Renderer at Continuous Time `t`

    @ViewBuilder
    private func renderedPet(at rawT: Double) -> some View {
        let speedMult: Double = {
            let base = customStyle?.animSpeed.multiplier ?? 1.0
            switch effectiveMood {
            case .searching, .speaking: return base * 1.35
            case .happy: return base * 1.50
            case .thinking: return base * 0.90
            default: return base
            }
        }()
        let t = rawT * speedMult

        // Natural periodic blink (~every 3.7s, lasts 0.14s)
        let blinkCycle = rawT.truncatingRemainder(dividingBy: 3.7)
        let isBlinking = (blinkCycle > 3.54 && blinkCycle < 3.68) && effectiveMood != .happy

        // Smooth damped spring burst when petted
        let petElapsed = max(0, rawT - petImpulseAt)
        let petSpring = petElapsed < 0.7 ? exp(-petElapsed * 6.5) * sin(petElapsed * 22.0) * 0.18 : 0.0

        let kin = kinematics(t: t, petSpring: petSpring)

        ZStack {
            // 1. Ambient animated aura / particles / hover thruster
            auraLayer(t: t, rawT: rawT)

            // 2. Active mood orbit sparks (thinking / searching)
            if effectiveMood == .thinking || effectiveMood == .searching {
                let orbitDeg = (rawT * (effectiveMood == .searching ? 210 : 120)).truncatingRemainder(dividingBy: 360)
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(effectiveMood == .searching ? Color.cyan : Color.white.opacity(0.92))
                        .frame(width: max(2.5, size * 0.085), height: max(2.5, size * 0.085))
                        .shadow(color: effectiveMood == .searching ? .cyan : .white, radius: 2)
                        .offset(y: -size * 0.57)
                        .rotationEffect(.degrees(orbitDeg + Double(i) * 120))
                }
            }

            // 3. Main animated pet body + face + accessory
            ZStack {
                if let custom = customStyle {
                    customPetBody(custom, t: t, rawT: rawT)
                    customPetFace(custom, t: t, isBlinking: isBlinking)
                } else {
                    presetPetBody(t: t, rawT: rawT)
                    presetPetFace(t: t, isBlinking: isBlinking)
                }
                accessoryOverlay(t: t)
            }
            .frame(width: size, height: size)
            .offset(x: kin.dx, y: kin.dy)
            .rotationEffect(.degrees(kin.tilt))
            .scaleEffect(x: kin.sx, y: kin.sy)

            // 4. Floating heart burst when petted
            if showHeart {
                let floatUp = min(petElapsed * 14, 8)
                Image(systemName: "heart.fill")
                    .font(.system(size: max(9, size * 0.25)))
                    .foregroundStyle(.pink)
                    .shadow(color: .pink.opacity(0.6), radius: 3)
                    .offset(x: size * 0.36, y: -size * 0.38 - floatUp)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }

    private struct Kinematics {
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        var tilt: Double = 0
        var sx: CGFloat = 1
        var sy: CGFloat = 1
    }

    private func kinematics(t: Double, petSpring: Double) -> Kinematics {
        var k = Kinematics()

        if let custom = customStyle {
            switch custom.motion {
            case .float:
                k.dy = CGFloat(sin(t * 2.2)) * size * 0.065
                k.tilt = sin(t * 1.4) * 4.0
                let breath = CGFloat(sin(t * 2.2 - 0.5)) * 0.025
                k.sx = 1 + breath
                k.sy = 1 - breath * 0.7
            case .bounce:
                // True parabolic hop with ground squash & apex stretch
                let hop = abs(sin(t * 3.1))
                k.dy = -CGFloat(pow(hop, 0.75)) * size * 0.13 + size * 0.04
                let squash = CGFloat(1.0 - min(hop * 3.0, 1.0)) * 0.11
                k.sx = 1.0 + squash - CGFloat(hop) * 0.04
                k.sy = 1.0 - squash + CGFloat(hop) * 0.05
                k.tilt = sin(t * 3.1) * 4.5
            case .wiggle:
                k.dx = CGFloat(sin(t * 3.4)) * size * 0.045
                k.dy = -CGFloat(abs(sin(t * 3.4))) * size * 0.05
                k.tilt = sin(t * 3.4) * 9.5
            case .pulse:
                let p = CGFloat(sin(t * 2.6)) * 0.075
                k.sx = 1.0 + p
                k.sy = 1.0 + p * 0.85
                k.dy = CGFloat(sin(t * 1.8)) * size * 0.03
            case .orbit:
                // Smooth figure-8 Lissajous hover
                k.dx = CGFloat(sin(t * 1.8)) * size * 0.065
                k.dy = CGFloat(sin(t * 3.6)) * size * 0.045
                k.tilt = cos(t * 1.8) * 6.0
            }
        } else {
            // Unique signature motion per built-in Buddy!
            switch kind {
            case .orb:
                // Pip: liquid dual-harmonic organic morph + weightless float
                k.dy = CGFloat(sin(t * 2.1)) * size * 0.06
                let morphA = CGFloat(sin(t * 2.6)) * 0.045
                let morphB = CGFloat(cos(t * 1.7)) * 0.03
                k.sx = 1.0 + morphA
                k.sy = 1.0 - morphA * 0.8 + morphB
                k.tilt = sin(t * 1.3) * 3.5
            case .cat:
                // Mochi: gentle purr-bob + curious micro-tilt
                k.dy = CGFloat(sin(t * 2.4)) * size * 0.045
                k.tilt = sin(t * 1.5) * 4.5
                let purr = CGFloat(sin(t * 5.0)) * 0.015
                k.sx = 1.0 + purr
                k.sy = 1.0 - purr * 0.6
            case .pup:
                // Biscuit: cheerful rhythmic micro-hop with squash-and-stretch
                let hop = abs(sin(t * 2.9))
                k.dy = -CGFloat(pow(hop, 0.8)) * size * 0.09 + size * 0.03
                let squash = CGFloat(1.0 - min(hop * 3.2, 1.0)) * 0.07
                k.sx = 1.0 + squash
                k.sy = 1.0 - squash + CGFloat(hop) * 0.03
                k.tilt = sin(t * 2.9) * 4.0
            case .spirit:
                // Bloop: buoyant underwater jelly drift
                k.dx = CGFloat(sin(t * 1.5)) * size * 0.04
                k.dy = CGFloat(sin(t * 2.3)) * size * 0.075
                let jelly = CGFloat(sin(t * 2.3 - 0.6)) * 0.055
                k.sx = 1.0 + jelly
                k.sy = 1.0 - jelly * 0.85
                k.tilt = sin(t * 1.5) * 5.0
            case .bot:
                // Byte: stabilized magnetic hover
                k.dy = CGFloat(sin(t * 2.8)) * size * 0.055
                k.tilt = sin(t * 1.4) * 2.2
            }
        }

        // Mood overlays
        switch effectiveMood {
        case .listening:
            k.dy -= size * 0.03
            k.tilt -= 4.5
        case .thinking:
            k.tilt += sin(t * 2.0) * 6.0
        case .searching:
            k.tilt += sin(t * 4.2) * 7.5
            k.dy -= size * 0.03
        case .speaking:
            let talkBounce = CGFloat(abs(sin(t * 7.5))) * 0.055
            k.sx += talkBounce * 0.5
            k.sy += talkBounce
        case .happy:
            let joy = CGFloat(abs(sin(t * 6.5)))
            k.dy -= joy * size * 0.08
            k.tilt += sin(t * 6.5) * 6.5
        case .idle:
            break
        }

        k.sx += CGFloat(petSpring)
        k.sy += CGFloat(petSpring)
        return k
    }

    // MARK: - Ambient Aura & Particle Layer

    @ViewBuilder
    private func auraLayer(t: Double, rawT: Double) -> some View {
        let breathScale = 1.0 + sin(t * 2.2) * 0.08

        ZStack {
            // Smooth radial ambient aura (zero hard circular boundary, zero blur cost at 60fps)
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            activePrimary.opacity(effectiveMood == .thinking || effectiveMood == .searching ? 0.42 : 0.26),
                            activePrimary.opacity(effectiveMood == .thinking || effectiveMood == .searching ? 0.16 : 0.09),
                            activePrimary.opacity(0.0)
                        ],
                        center: .center,
                        startRadius: size * 0.16,
                        endRadius: size * 0.64
                    )
                )
                .frame(width: size * 1.28, height: size * 1.28)
                .scaleEffect(breathScale)

            if let custom = customStyle, size >= 22 {
                switch custom.aura {
                case .glow:
                    EmptyView()
                case .sparkles:
                    ForEach(0..<3, id: \.self) { i in
                        let angle = rawT * 52.0 + Double(i) * 120.0
                        let twinkle = 0.45 + 0.55 * abs(sin(t * 2.8 + Double(i) * 1.3))
                        Image(systemName: "sparkle")
                            .font(.system(size: max(5.5, size * 0.155), weight: .bold))
                            .foregroundStyle(activeAccent.opacity(twinkle))
                            .scaleEffect(0.75 + 0.35 * twinkle)
                            .offset(y: -size * 0.56)
                            .rotationEffect(.degrees(angle))
                    }
                case .fireflies:
                    ForEach(0..<4, id: \.self) { i in
                        let angle = rawT * 42.0 + Double(i) * 90.0
                        let radial = size * (0.50 + 0.07 * sin(t * 2.4 + Double(i) * 1.7))
                        let glow = 0.40 + 0.60 * abs(sin(t * 3.1 + Double(i)))
                        Circle()
                            .fill(activeAccent.opacity(glow))
                            .frame(width: max(3, size * 0.085), height: max(3, size * 0.085))
                            .shadow(color: activeAccent, radius: 2.5)
                            .offset(y: -radial)
                            .rotationEffect(.degrees(angle))
                    }
                case .embers:
                    ForEach(0..<4, id: \.self) { i in
                        let phase = (t * 0.55 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1.0)
                        let xBase = CGFloat([-0.34, -0.12, 0.14, 0.35][i]) * size
                        let xSway = CGFloat(sin(phase * .pi * 2 + Double(i))) * size * 0.07
                        let yPos = size * (0.26 - CGFloat(phase) * 0.84)
                        Circle()
                            .fill(i % 2 == 0 ? activeAccent : Color.orange)
                            .frame(width: max(2.5, size * 0.085 * CGFloat(1.0 - phase * 0.45)),
                                   height: max(2.5, size * 0.085 * CGFloat(1.0 - phase * 0.45)))
                            .offset(x: xBase + xSway, y: yPos)
                            .opacity(sin(phase * .pi))
                    }
                case .rings:
                    ForEach(0..<2, id: \.self) { i in
                        let phase = (t * 0.45 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1.0)
                        Circle()
                            .stroke(activeAccent.opacity((1.0 - phase) * 0.65), lineWidth: max(1, size * 0.028))
                            .frame(width: size * CGFloat(0.80 + phase * 0.42), height: size * CGFloat(0.80 + phase * 0.42))
                    }
                case .hearts:
                    ForEach(0..<2, id: \.self) { i in
                        let phase = (t * 0.40 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1.0)
                        let side: CGFloat = i == 0 ? -0.44 : 0.44
                        Image(systemName: "heart.fill")
                            .font(.system(size: max(6, size * 0.145)))
                            .foregroundStyle(activeAccent.opacity(sin(phase * .pi) * 0.88))
                            .offset(x: side * size, y: size * (0.08 - CGFloat(phase) * 0.52))
                    }
                }
            } else if size >= 24 {
                // Signature ambient effects for built-in default Buddys
                switch kind {
                case .orb:
                    // Subtle rotating iridescent energy ring around Pip
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [color.opacity(0.0), Color.white.opacity(0.45), color.opacity(0.65), color.opacity(0.0)],
                                center: .center
                            ),
                            lineWidth: max(1, size * 0.03)
                        )
                        .frame(width: size * 0.96, height: size * 0.96)
                        .rotationEffect(.degrees((rawT * 45).truncatingRemainder(dividingBy: 360)))
                case .spirit:
                    // Rising water micro-bubbles around Bloop
                    ForEach(0..<3, id: \.self) { i in
                        let phase = (t * 0.45 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                        let xOff = CGFloat([-0.42, 0.42, -0.26][i]) * size
                        Circle()
                            .stroke(Color.white.opacity(0.55 * sin(phase * .pi)), lineWidth: 1)
                            .frame(width: max(3, size * 0.09), height: max(3, size * 0.09))
                            .offset(x: xOff + CGFloat(sin(phase * 6)) * 2, y: size * (0.28 - CGFloat(phase) * 0.78))
                    }
                case .bot:
                    // Smooth radial cyan hover-thruster glow under Byte
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color.cyan.opacity(0.55 + 0.22 * sin(t * 6.0)),
                                    Color.cyan.opacity(0.18),
                                    Color.cyan.opacity(0.0)
                                ],
                                center: .center,
                                startRadius: 0,
                                endRadius: size * 0.28
                            )
                        )
                        .frame(width: size * 0.56, height: size * 0.16)
                        .offset(y: size * 0.45)
                case .cat, .pup:
                    EmptyView()
                }
            }
        }
    }

    // MARK: - 5 Polished Default Buddys (Custom Per-Pet Animations)

    @ViewBuilder
    private func presetPetBody(t: Double, rawT: Double) -> some View {
        let grad = LinearGradient(
            colors: [color, color.opacity(0.66)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        switch kind {
        case .orb:
            // PIP: ChatGPT-style fluid glossy morph orb with rotating liquid highlight
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.white.opacity(0.32), color, color.opacity(0.62)],
                            center: UnitPoint(x: 0.35 + 0.08 * sin(t * 1.4), y: 0.30 + 0.06 * cos(t * 1.4)),
                            startRadius: size * 0.05,
                            endRadius: size * 0.48
                        )
                    )
                    .frame(width: size * 0.84, height: size * 0.84)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.32), lineWidth: max(0.8, size * 0.025)))
                Ellipse()
                    .fill(Color.white.opacity(0.24))
                    .frame(width: size * 0.32, height: size * 0.13)
                    .offset(x: -size * 0.11 + CGFloat(sin(t * 1.6)) * size * 0.03, y: -size * 0.23)
                    .rotationEffect(.degrees(-20 + sin(t * 1.6) * 6))
            }

        case .cat:
            // MOCHI: Swishing tail + independent asynchronous ear twitches + whiskers
            let leftEarWag = -15.0 + sin(t * 2.6) * 5.0 + (sin(t * 0.9) > 0.88 ? -8.0 : 0.0)
            let rightEarWag = 15.0 + sin(t * 2.6 - 0.8) * 5.0 + (cos(t * 1.1) > 0.90 ? 8.0 : 0.0)
            let tailWag = 10.0 + sin(t * 3.1) * 14.0

            ZStack {
                // Swishing tail peeking gracefully behind the right side
                PetCurvedTail()
                    .stroke(color.opacity(0.92), style: StrokeStyle(lineWidth: max(2.2, size * 0.092), lineCap: .round))
                    .frame(width: size * 0.36, height: size * 0.36)
                    .rotationEffect(.degrees(tailWag), anchor: .bottomLeading)
                    .offset(x: size * 0.42, y: size * 0.08)

                // Independent twitching cat ears with soft pink inner ear
                PetTriangle().fill(color).frame(width: size * 0.28, height: size * 0.31)
                    .overlay(PetTriangle().fill(Color.pink.opacity(0.55)).scaleEffect(0.52).offset(y: size * 0.04))
                    .rotationEffect(.degrees(leftEarWag)).offset(x: -size * 0.24, y: -size * 0.30)
                PetTriangle().fill(color).frame(width: size * 0.28, height: size * 0.31)
                    .overlay(PetTriangle().fill(Color.pink.opacity(0.55)).scaleEffect(0.52).offset(y: size * 0.04))
                    .rotationEffect(.degrees(rightEarWag)).offset(x: size * 0.24, y: -size * 0.30)

                // Soft rounded head (clean strokeBorder applied before offset)
                RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                    .fill(grad)
                    .overlay(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous).strokeBorder(Color.white.opacity(0.24), lineWidth: max(0.7, size * 0.02)))
                    .frame(width: size * 0.82, height: size * 0.72)
                    .offset(y: size * 0.05)

                // Subtle flexing whiskers (visible >= 28pt)
                if size >= 28 {
                    let whiskerFlex = sin(t * 2.4) * 3.5
                    HStack(spacing: size * 0.62) {
                        VStack(spacing: size * 0.05) {
                            Capsule().fill(Color.white.opacity(0.55)).frame(width: size * 0.16, height: 1.2).rotationEffect(.degrees(-8 - whiskerFlex))
                            Capsule().fill(Color.white.opacity(0.55)).frame(width: size * 0.16, height: 1.2).rotationEffect(.degrees(8 + whiskerFlex))
                        }
                        VStack(spacing: size * 0.05) {
                            Capsule().fill(Color.white.opacity(0.55)).frame(width: size * 0.16, height: 1.2).rotationEffect(.degrees(8 + whiskerFlex))
                            Capsule().fill(Color.white.opacity(0.55)).frame(width: size * 0.16, height: 1.2).rotationEffect(.degrees(-8 - whiskerFlex))
                        }
                    }
                    .offset(y: size * 0.11)
                }
            }

        case .pup:
            // BISCUIT: Wagging pup tail + secondary phase-lagged floppy ears + cute muzzle
            let earBounce = sin(t * 2.9 - 0.55) * 9.0 // delayed follow-through behind head hop!
            let tailSpeed = (effectiveMood == .happy || effectiveMood == .speaking || effectiveMood == .searching) ? 9.5 : 4.8
            let tailWag = sin(t * tailSpeed) * 18.0

            ZStack {
                // Energetic wagging tail peeking out cleanly on the right
                Capsule()
                    .fill(color.opacity(0.88))
                    .frame(width: size * 0.12, height: size * 0.30)
                    .rotationEffect(.degrees(46 + tailWag), anchor: .bottom)
                    .offset(x: size * 0.38, y: size * 0.14)

                // Floppy ears with delayed secondary bounce
                Capsule()
                    .fill(color.opacity(0.74))
                    .frame(width: size * 0.22, height: size * 0.44)
                    .rotationEffect(.degrees(14 + earBounce), anchor: .top)
                    .offset(x: -size * 0.35, y: size * 0.06)
                Capsule()
                    .fill(color.opacity(0.74))
                    .frame(width: size * 0.22, height: size * 0.44)
                    .rotationEffect(.degrees(-14 - earBounce), anchor: .top)
                    .offset(x: size * 0.35, y: size * 0.06)

                // Rounded pup head
                RoundedRectangle(cornerRadius: size * 0.33, style: .continuous)
                    .fill(grad)
                    .overlay(RoundedRectangle(cornerRadius: size * 0.33, style: .continuous).strokeBorder(Color.white.opacity(0.24), lineWidth: max(0.7, size * 0.02)))
                    .frame(width: size * 0.76, height: size * 0.74)

                // Cream snout patch
                Ellipse()
                    .fill(Color.white.opacity(0.26))
                    .frame(width: size * 0.36, height: size * 0.23)
                    .offset(y: size * 0.15)
            }

        case .spirit:
            // BLOOP: 3-frond wave-rippled underwater gills + translucent glowing jelly body
            ZStack {
                ForEach([-1.0, 1.0], id: \.self) { side in
                    VStack(spacing: size * 0.045) {
                        ForEach(0..<3, id: \.self) { idx in
                            let wave = sin(t * 3.4 + Double(idx) * 0.85) * 14.0
                            Capsule()
                                .fill(color.opacity(0.85))
                                .frame(width: size * (idx == 1 ? 0.20 : 0.16), height: size * 0.055)
                                .rotationEffect(.degrees(side * (6 + wave)), anchor: side < 0 ? .trailing : .leading)
                        }
                    }
                    .offset(x: side * size * 0.42, y: -size * 0.01)
                }

                Circle()
                    .fill(grad)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.30), lineWidth: max(0.8, size * 0.022)))
                    .frame(width: size * 0.80, height: size * 0.80)

                // Glossy water highlight + rosy cheeks
                Ellipse()
                    .fill(Color.white.opacity(0.26))
                    .frame(width: size * 0.26, height: size * 0.11)
                    .offset(x: -size * 0.14, y: -size * 0.22)
                    .rotationEffect(.degrees(-16))
                if size >= 26 {
                    HStack(spacing: size * 0.36) {
                        Ellipse().fill(Color.pink.opacity(0.45)).frame(width: size * 0.13, height: size * 0.07)
                        Ellipse().fill(Color.pink.opacity(0.45)).frame(width: size * 0.13, height: size * 0.07)
                    }
                    .offset(y: size * 0.11)
                }
            }

        case .bot:
            // BYTE: Swaying antenna with pulsing LED beacon + sleek beveled chassis + glossy visor
            let antennaSway = sin(t * 2.8 - 0.4) * 10.0
            let beaconColor: Color = effectiveMood == .thinking ? .orange : (effectiveMood == .searching ? .cyan : .green)
            let beaconPulse = 0.88 + 0.24 * sin(t * 5.0)

            ZStack {
                // Swaying spring antenna
                ZStack {
                    Rectangle().fill(Color.white.opacity(0.65)).frame(width: max(1.5, size * 0.045), height: size * 0.18).offset(y: -size * 0.40)
                    Circle().fill(beaconColor)
                        .frame(width: size * 0.14, height: size * 0.14)
                        .shadow(color: beaconColor, radius: 4)
                        .scaleEffect(beaconPulse)
                        .offset(y: -size * 0.49)
                }
                .rotationEffect(.degrees(antennaSway), anchor: .center)

                // Chassis
                RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .fill(grad)
                    .overlay(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: max(0.8, size * 0.022)))
                    .frame(width: size * 0.84, height: size * 0.68)
                    .offset(y: size * 0.05)

                // Dark glossy LED visor
                RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
                    .fill(Color.black.opacity(0.84))
                    .frame(width: size * 0.64, height: size * 0.35)
                    .offset(y: size * 0.04)
            }
        }
    }

    @ViewBuilder
    private func presetPetFace(t: Double, isBlinking: Bool) -> some View {
        let lookX: CGFloat = effectiveMood == .searching
            ? CGFloat(sin(t * 4.5)) * size * 0.08
            : (effectiveMood == .thinking ? CGFloat(sin(t * 1.6)) * size * 0.05 : 0)

        if kind == .bot {
            // Byte's expressive animated LED visor!
            Group {
                if effectiveMood == .speaking {
                    // Live equalizer bars when speaking!
                    HStack(spacing: size * 0.055) {
                        ForEach(0..<4, id: \.self) { i in
                            let h = 0.25 + 0.75 * abs(sin(t * 8.0 + Double(i) * 0.9))
                            Capsule()
                                .fill(Color.cyan)
                                .shadow(color: .cyan.opacity(0.7), radius: 2)
                                .frame(width: max(2, size * 0.07), height: max(3, size * 0.20 * h))
                        }
                    }
                } else if effectiveMood == .searching {
                    // KITT-style scanning cyan visor bar!
                    Capsule()
                        .fill(Color.cyan)
                        .shadow(color: .cyan, radius: 4)
                        .frame(width: size * 0.22, height: max(3, size * 0.08))
                        .offset(x: CGFloat(sin(t * 5.2)) * size * 0.16)
                } else if effectiveMood == .happy {
                    HStack(spacing: size * 0.16) {
                        ForEach(0..<2, id: \.self) { _ in
                            PetHappyArc()
                                .stroke(Color.green, style: StrokeStyle(lineWidth: max(1.6, size * 0.055), lineCap: .round))
                                .frame(width: max(4, size * 0.14), height: max(3, size * 0.09))
                        }
                    }
                } else {
                    HStack(spacing: size * 0.16) {
                        ForEach(0..<2, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: size * 0.04)
                                .fill(effectiveMood == .thinking ? Color.orange : Color.cyan)
                                .shadow(color: (effectiveMood == .thinking ? Color.orange : Color.cyan).opacity(0.8), radius: 3)
                                .frame(width: max(3, size * 0.12), height: isBlinking ? max(1.5, size * 0.025) : max(3.5, size * 0.13))
                        }
                    }
                    .offset(x: lookX)
                }
            }
            .offset(y: size * 0.04)
        } else {
            let eyeW = max(2.5, size * 0.115)
            let eyeH: CGFloat = isBlinking ? max(1.2, size * 0.025) : max(3.0, size * 0.14)

            VStack(spacing: effectiveMood == .happy ? size * 0.08 : size * 0.045) {
                HStack(spacing: effectiveMood == .happy ? size * 0.18 : size * 0.16) {
                    ForEach(0..<2, id: \.self) { _ in
                        if effectiveMood == .happy {
                            PetHappyArc()
                                .stroke(Color.black.opacity(0.88), style: StrokeStyle(lineWidth: max(1.5, size * 0.05), lineCap: .round))
                                .frame(width: eyeW * 1.15, height: eyeW * 0.72)
                        } else {
                            ZStack(alignment: .topTrailing) {
                                Capsule().fill(Color.black.opacity(0.88)).frame(width: eyeW, height: eyeH)
                                if !isBlinking && size >= 22 {
                                    Circle().fill(Color.white.opacity(0.95))
                                        .frame(width: max(1.5, eyeW * 0.38), height: max(1.5, eyeW * 0.38))
                                        .offset(x: -eyeW * 0.14, y: eyeH * 0.15)
                                }
                            }
                        }
                    }
                }
                .offset(x: lookX)

                // Character-specific cute animated mouth / nose
                if size >= 24 {
                    if kind == .pup {
                        VStack(spacing: size * 0.015) {
                            Ellipse().fill(Color.black.opacity(0.85)).frame(width: size * 0.10, height: size * 0.065)
                            if effectiveMood == .happy || effectiveMood == .speaking {
                                // Bouncing cute pink pup tongue!
                                Capsule().fill(Color.pink)
                                    .frame(width: size * 0.09, height: size * (0.07 + 0.03 * abs(sin(t * 7.0))))
                            } else {
                                PetSmileArc().stroke(Color.black.opacity(0.7), style: StrokeStyle(lineWidth: max(1.1, size * 0.032), lineCap: .round))
                                    .frame(width: size * 0.14, height: size * 0.055)
                            }
                        }
                    } else if kind == .cat {
                        VStack(spacing: size * 0.01) {
                            PetTriangle().fill(Color.pink.opacity(0.85)).frame(width: size * 0.075, height: size * 0.05).rotationEffect(.degrees(180))
                            if effectiveMood == .speaking {
                                Capsule().fill(Color.black.opacity(0.75)).frame(width: size * 0.10, height: size * (0.04 + 0.05 * abs(sin(t * 7.5))))
                            } else {
                                PetSmileArc().stroke(Color.black.opacity(0.72), style: StrokeStyle(lineWidth: max(1.1, size * 0.032), lineCap: .round))
                                    .frame(width: size * 0.14, height: size * 0.05)
                            }
                        }
                    } else if effectiveMood == .speaking {
                        Capsule().fill(Color.black.opacity(0.78))
                            .frame(width: size * 0.12, height: size * (0.04 + 0.06 * abs(sin(t * 7.5))))
                    } else if effectiveMood == .thinking || effectiveMood == .searching {
                        Circle().fill(Color.black.opacity(0.68)).frame(width: size * 0.065, height: size * 0.065)
                    } else {
                        PetSmileArc().stroke(Color.black.opacity(0.72), style: StrokeStyle(lineWidth: max(1.2, size * 0.035), lineCap: .round))
                            .frame(width: size * 0.14, height: size * 0.06)
                    }
                }
            }
            .offset(y: kind == .cat ? size * 0.06 : size * 0.03)
        }
    }

    // MARK: - AI-Designed Custom Buddy Renderer (Continuous 60fps Secondary Motion)

    @ViewBuilder
    private func customPetBody(_ style: CustomBuddyStyle, t: Double, rawT: Double) -> some View {
        let grad = LinearGradient(
            colors: [style.primaryColor, style.secondaryColor],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        ZStack {
            customSideFeature(style.sideFeature, primary: style.primaryColor, accent: style.accentColor, t: t)
            customTopFeature(style.topFeature, primary: style.primaryColor, accent: style.accentColor, t: t)

            Group {
                switch style.bodyShape {
                case .round:
                    Circle().fill(grad).frame(width: size * 0.80, height: size * 0.80)
                        .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: max(0.8, size * 0.025)))
                case .squircle:
                    RoundedRectangle(cornerRadius: size * 0.26).fill(grad).frame(width: size * 0.78, height: size * 0.74)
                        .overlay(RoundedRectangle(cornerRadius: size * 0.26).stroke(Color.white.opacity(0.26), lineWidth: max(0.8, size * 0.024)))
                case .oval:
                    Capsule().fill(grad).frame(width: size * 0.68, height: size * 0.84)
                        .overlay(Capsule().stroke(Color.white.opacity(0.26), lineWidth: max(0.8, size * 0.024)))
                case .diamond:
                    PetDiamondShape().fill(grad).frame(width: size * 0.82, height: size * 0.84)
                        .overlay(PetDiamondShape().stroke(style.accentColor.opacity(0.60), lineWidth: max(0.9, size * 0.026)))
                case .cloud:
                    PetCloudShape().fill(grad).frame(width: size * 0.88, height: size * 0.74)
                        .overlay(PetCloudShape().stroke(Color.white.opacity(0.32), lineWidth: max(0.8, size * 0.022)))
                case .hex:
                    PetHexShape().fill(grad).frame(width: size * 0.82, height: size * 0.78)
                        .overlay(PetHexShape().stroke(style.accentColor.opacity(0.55), lineWidth: max(0.9, size * 0.026)))
                }
            }

            // Moving glass highlight
            Ellipse()
                .fill(Color.white.opacity(0.24))
                .frame(width: size * 0.30, height: size * 0.13)
                .offset(x: -size * 0.10 + CGFloat(sin(t * 1.6)) * size * 0.02, y: -size * 0.22)
                .rotationEffect(.degrees(-16))

            // Foreground side details
            if style.sideFeature == .blush {
                let blushPulse = 0.50 + 0.20 * sin(t * 2.5)
                HStack(spacing: size * 0.36) {
                    Ellipse().fill(style.accentColor.opacity(blushPulse)).frame(width: size * 0.15, height: size * 0.085)
                    Ellipse().fill(style.accentColor.opacity(blushPulse)).frame(width: size * 0.15, height: size * 0.085)
                }
                .offset(y: size * 0.12)
            } else if style.sideFeature == .headphones {
                let beat = 1.0 + 0.06 * abs(sin(t * 4.0))
                ZStack {
                    Circle().trim(from: 0.56, to: 0.94)
                        .stroke(style.accentColor, style: StrokeStyle(lineWidth: max(1.8, size * 0.065), lineCap: .round))
                        .frame(width: size * 0.90, height: size * 0.90)
                    Capsule().fill(style.accentColor).frame(width: size * 0.13, height: size * 0.28).scaleEffect(beat).offset(x: -size * 0.43, y: size * 0.03)
                    Capsule().fill(style.accentColor).frame(width: size * 0.13, height: size * 0.28).scaleEffect(beat).offset(x: size * 0.43, y: size * 0.03)
                }
            } else if style.sideFeature == .paws {
                let pawWave = CGFloat(sin(t * 3.8)) * size * 0.055
                HStack(spacing: size * 0.48) {
                    Circle().fill(style.accentColor).frame(width: size * 0.16, height: size * 0.16).offset(y: pawWave)
                    Circle().fill(style.accentColor).frame(width: size * 0.16, height: size * 0.16).offset(y: -pawWave)
                }
                .offset(y: size * 0.20)
            }
        }
    }

    @ViewBuilder
    private func customTopFeature(_ feature: CustomTopFeature, primary: Color, accent: Color, t: Double) -> some View {
        switch feature {
        case .none:
            EmptyView()
        case .catEars:
            let l = -16.0 + sin(t * 3.0) * 6.0
            let r = 16.0 + sin(t * 3.0 - 0.7) * 6.0
            ZStack {
                PetTriangle().fill(primary).frame(width: size * 0.26, height: size * 0.28)
                    .overlay(PetTriangle().fill(accent.opacity(0.65)).scaleEffect(0.55).offset(y: size * 0.03))
                    .rotationEffect(.degrees(l)).offset(x: -size * 0.24, y: -size * 0.33)
                PetTriangle().fill(primary).frame(width: size * 0.26, height: size * 0.28)
                    .overlay(PetTriangle().fill(accent.opacity(0.65)).scaleEffect(0.55).offset(y: size * 0.03))
                    .rotationEffect(.degrees(r)).offset(x: size * 0.24, y: -size * 0.33)
            }
        case .foxEars:
            let l = -20.0 + sin(t * 2.8) * 7.0
            let r = 20.0 + sin(t * 2.8 - 0.8) * 7.0
            ZStack {
                PetTriangle().fill(primary).frame(width: size * 0.32, height: size * 0.36)
                    .overlay(PetTriangle().fill(accent).scaleEffect(0.45).offset(y: -size * 0.06))
                    .rotationEffect(.degrees(l)).offset(x: -size * 0.26, y: -size * 0.34)
                PetTriangle().fill(primary).frame(width: size * 0.32, height: size * 0.36)
                    .overlay(PetTriangle().fill(accent).scaleEffect(0.45).offset(y: -size * 0.06))
                    .rotationEffect(.degrees(r)).offset(x: size * 0.26, y: -size * 0.34)
            }
        case .bunnyEars:
            let l = -12.0 + sin(t * 3.2 - 0.4) * 10.0
            let r = 12.0 + sin(t * 3.2 - 1.0) * 10.0
            ZStack {
                Capsule().fill(primary).frame(width: size * 0.16, height: size * 0.42)
                    .overlay(Capsule().fill(accent.opacity(0.65)).frame(width: size * 0.07, height: size * 0.26))
                    .rotationEffect(.degrees(l), anchor: .bottom).offset(x: -size * 0.18, y: -size * 0.40)
                Capsule().fill(primary).frame(width: size * 0.16, height: size * 0.42)
                    .overlay(Capsule().fill(accent.opacity(0.65)).frame(width: size * 0.07, height: size * 0.26))
                    .rotationEffect(.degrees(r), anchor: .bottom).offset(x: size * 0.18, y: -size * 0.40)
            }
        case .bearEars:
            let bob = CGFloat(sin(t * 2.6 - 0.4)) * size * 0.02
            ZStack {
                Circle().fill(primary).frame(width: size * 0.26, height: size * 0.26)
                    .overlay(Circle().fill(accent.opacity(0.55)).scaleEffect(0.52))
                    .offset(x: -size * 0.28, y: -size * 0.30 + bob)
                Circle().fill(primary).frame(width: size * 0.26, height: size * 0.26)
                    .overlay(Circle().fill(accent.opacity(0.55)).scaleEffect(0.52))
                    .offset(x: size * 0.28, y: -size * 0.30 - bob)
            }
        case .horns:
            ZStack {
                PetTriangle().fill(accent).frame(width: size * 0.18, height: size * 0.30)
                    .rotationEffect(.degrees(-28)).offset(x: -size * 0.22, y: -size * 0.38)
                PetTriangle().fill(accent).frame(width: size * 0.18, height: size * 0.30)
                    .rotationEffect(.degrees(28)).offset(x: size * 0.22, y: -size * 0.38)
            }
        case .antenna:
            let sway = sin(t * 2.8 - 0.4) * 11.0
            let pulse = 0.88 + 0.24 * sin(t * 5.0)
            ZStack {
                Rectangle().fill(Color.white.opacity(0.65)).frame(width: max(1.5, size * 0.045), height: size * 0.20).offset(y: -size * 0.44)
                Circle().fill(accent).frame(width: size * 0.14, height: size * 0.14)
                    .shadow(color: accent, radius: 4).scaleEffect(pulse).offset(y: -size * 0.54)
            }
            .rotationEffect(.degrees(sway), anchor: .center)
        case .sprout:
            let sway = sin(t * 2.6) * 12.0
            ZStack {
                Rectangle().fill(Color.green).frame(width: max(1.6, size * 0.045), height: size * 0.18).offset(y: -size * 0.43)
                Ellipse().fill(Color.green).frame(width: size * 0.21, height: size * 0.11)
                    .rotationEffect(.degrees(-24 - sway * 0.5)).offset(x: -size * 0.09, y: -size * 0.51)
                Ellipse().fill(accent).frame(width: size * 0.19, height: size * 0.10)
                    .rotationEffect(.degrees(24 + sway * 0.5)).offset(x: size * 0.08, y: -size * 0.52)
            }
            .rotationEffect(.degrees(sway * 0.4), anchor: .center)
        case .flame:
            let flickerA = sin(t * 8.5)
            let flickerB = cos(t * 11.0)
            ZStack {
                PetTriangle().fill(Color.orange).frame(width: size * 0.30, height: size * 0.34)
                    .scaleEffect(x: 1.0 + CGFloat(flickerA) * 0.09, y: 1.0 + CGFloat(flickerB) * 0.16, anchor: .bottom)
                    .rotationEffect(.degrees(flickerA * 5.0))
                    .offset(y: -size * 0.44)
                PetTriangle().fill(accent).frame(width: size * 0.17, height: size * 0.22)
                    .scaleEffect(x: 1.0 - CGFloat(flickerB) * 0.10, y: 1.0 + CGFloat(flickerA) * 0.14, anchor: .bottom)
                    .offset(y: -size * 0.41)
            }
        }
    }

    @ViewBuilder
    private func customSideFeature(_ feature: CustomSideFeature, primary: Color, accent: Color, t: Double) -> some View {
        switch feature {
        case .angelWings:
            let flap = sin(t * 4.4) * 18.0
            HStack(spacing: size * 0.64) {
                PetAngelWingShape()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: size * 0.32, height: size * 0.24)
                    .scaleEffect(x: -1, y: 1)
                    .rotationEffect(.degrees(-10 - flap), anchor: .trailing)
                PetAngelWingShape()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: size * 0.32, height: size * 0.24)
                    .rotationEffect(.degrees(10 + flap), anchor: .leading)
            }
            .offset(y: -size * 0.04)
        case .batWings:
            let flap = sin(t * 5.0) * 20.0
            HStack(spacing: size * 0.64) {
                PetBatWingShape()
                    .fill(accent.opacity(0.92))
                    .frame(width: size * 0.36, height: size * 0.28)
                    .scaleEffect(x: -1, y: 1)
                    .rotationEffect(.degrees(-8 - flap), anchor: .trailing)
                PetBatWingShape()
                    .fill(accent.opacity(0.92))
                    .frame(width: size * 0.36, height: size * 0.28)
                    .rotationEffect(.degrees(8 + flap), anchor: .leading)
            }
            .offset(y: -size * 0.04)
        case .fins:
            HStack(spacing: size * 0.62) {
                VStack(spacing: size * 0.04) {
                    Capsule().fill(accent).frame(width: size * 0.17, height: size * 0.055).rotationEffect(.degrees(-8 + sin(t * 3.8) * 12))
                    Capsule().fill(primary.opacity(0.85)).frame(width: size * 0.19, height: size * 0.055).rotationEffect(.degrees(-8 + sin(t * 3.8 + 0.9) * 12))
                }
                VStack(spacing: size * 0.04) {
                    Capsule().fill(accent).frame(width: size * 0.17, height: size * 0.055).rotationEffect(.degrees(8 - sin(t * 3.8) * 12))
                    Capsule().fill(primary.opacity(0.85)).frame(width: size * 0.19, height: size * 0.055).rotationEffect(.degrees(8 - sin(t * 3.8 + 0.9) * 12))
                }
            }
        case .none, .blush, .headphones, .paws:
            EmptyView()
        }
    }

    @ViewBuilder
    private func customPetFace(_ style: CustomBuddyStyle, t: Double, isBlinking: Bool) -> some View {
        let lookX: CGFloat = effectiveMood == .searching
            ? CGFloat(sin(t * 4.6)) * size * 0.07
            : (effectiveMood == .thinking ? CGFloat(sin(t * 1.6)) * size * 0.04 : 0)

        ZStack {
            if style.eyeStyle == .visor {
                RoundedRectangle(cornerRadius: size * 0.14)
                    .fill(Color.black.opacity(0.84))
                    .frame(width: size * 0.60, height: size * 0.26)
                    .overlay(
                        Group {
                            if effectiveMood == .searching {
                                Capsule().fill(style.accentColor).shadow(color: style.accentColor, radius: 4)
                                    .frame(width: size * 0.20, height: max(2.5, size * 0.075))
                                    .offset(x: CGFloat(sin(t * 5.0)) * size * 0.14)
                            } else {
                                HStack(spacing: size * 0.14) {
                                    Capsule().fill(style.accentColor).shadow(color: style.accentColor, radius: 3)
                                        .frame(width: size * 0.13, height: isBlinking ? 1.5 : size * 0.075)
                                    Capsule().fill(style.accentColor).shadow(color: style.accentColor, radius: 3)
                                        .frame(width: size * 0.13, height: isBlinking ? 1.5 : size * 0.075)
                                }
                                .offset(x: lookX)
                            }
                        }
                    )
            } else {
                VStack(spacing: effectiveMood == .happy ? size * 0.08 : size * 0.05) {
                    HStack(spacing: effectiveMood == .happy ? size * 0.18 : size * 0.16) {
                        ForEach(0..<2, id: \.self) { _ in
                            customEye(style.eyeStyle, accent: style.accentColor, isBlinking: isBlinking)
                        }
                    }
                    .offset(x: lookX)

                    if size >= 24 {
                        if effectiveMood == .speaking {
                            Capsule().fill(Color.black.opacity(0.78))
                                .frame(width: size * 0.12, height: size * (0.04 + 0.06 * abs(sin(t * 7.5))))
                        } else if effectiveMood == .thinking || effectiveMood == .searching {
                            Circle().fill(Color.black.opacity(0.68)).frame(width: size * 0.065, height: size * 0.065)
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
    private func customEye(_ eyeStyle: CustomEyeStyle, accent: Color, isBlinking: Bool) -> some View {
        let w = max(2.5, size * 0.115)
        if effectiveMood == .happy {
            PetHappyArc()
                .stroke(Color.black.opacity(0.88), style: StrokeStyle(lineWidth: max(1.5, size * 0.05), lineCap: .round))
                .frame(width: w * 1.15, height: w * 0.7)
        } else if isBlinking {
            Capsule().fill(Color.black.opacity(0.88)).frame(width: w, height: max(1.2, size * 0.025))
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
                Capsule().fill(Color.black.opacity(0.85)).frame(width: w * 1.1, height: max(2.2, size * 0.065))
            case .starry:
                ZStack {
                    Circle().fill(Color.black.opacity(0.88)).frame(width: w * 1.18, height: w * 1.18)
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
                Circle().fill(accent).frame(width: w, height: w).shadow(color: accent, radius: 3)
            case .visor:
                EmptyView()
            }
        }
    }

    @ViewBuilder
    private func accessoryOverlay(t: Double) -> some View {
        switch accessory {
        case .none:
            EmptyView()
        case .halo:
            Ellipse()
                .stroke(Color.yellow.opacity(0.92), lineWidth: max(1.5, size * 0.05))
                .shadow(color: .yellow.opacity(0.5), radius: 3)
                .frame(width: size * 0.56, height: size * 0.16)
                .offset(y: -size * 0.52 + CGFloat(sin(t * 2.5 - 0.5)) * size * 0.03)
        case .crown:
            Image(systemName: "crown.fill")
                .font(.system(size: size * 0.28))
                .foregroundStyle(Color.yellow)
                .offset(y: -size * 0.46)
                .rotationEffect(.degrees(sin(t * 2.2 - 0.4) * 4.0))
        case .headphones:
            ZStack {
                Circle().trim(from: 0.55, to: 0.95)
                    .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: max(2, size * 0.07), lineCap: .round))
                    .frame(width: size * 0.92, height: size * 0.92)
                Capsule().fill(Color.white.opacity(0.9)).frame(width: size * 0.12, height: size * 0.26).offset(x: -size * 0.44, y: size * 0.04)
                Capsule().fill(Color.white.opacity(0.9)).frame(width: size * 0.12, height: size * 0.26).offset(x: size * 0.44, y: size * 0.04)
            }
        case .bow:
            Image(systemName: "sparkle")
                .font(.system(size: size * 0.24, weight: .bold))
                .foregroundStyle(.pink)
                .scaleEffect(0.92 + 0.16 * abs(sin(t * 3.0)))
                .offset(x: size * 0.26, y: -size * 0.34)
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

private struct PetCurvedTail: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY * 0.85))
        p.addCurve(
            to: CGPoint(x: rect.maxX * 0.78, y: rect.minY + rect.height * 0.15),
            control1: CGPoint(x: rect.maxX * 0.70, y: rect.maxY * 0.95),
            control2: CGPoint(x: rect.maxX * 0.98, y: rect.midY)
        )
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
        // Single continuous cloud silhouette (no internal overlapping stroke seams!)
        var p = Path()
        let w = rect.width
        let h = rect.height
        let x = rect.minX
        let y = rect.minY
        p.move(to: CGPoint(x: x + w * 0.24, y: y + h * 0.90))
        // Bottom edge
        p.addLine(to: CGPoint(x: x + w * 0.76, y: y + h * 0.90))
        // Right puff
        p.addCurve(
            to: CGPoint(x: x + w * 0.78, y: y + h * 0.38),
            control1: CGPoint(x: x + w * 1.02, y: y + h * 0.90),
            control2: CGPoint(x: x + w * 1.02, y: y + h * 0.42)
        )
        // Top center puff
        p.addCurve(
            to: CGPoint(x: x + w * 0.22, y: y + h * 0.38),
            control1: CGPoint(x: x + w * 0.74, y: y + h * 0.02),
            control2: CGPoint(x: x + w * 0.26, y: y + h * 0.02)
        )
        // Left puff
        p.addCurve(
            to: CGPoint(x: x + w * 0.24, y: y + h * 0.90),
            control1: CGPoint(x: x - w * 0.02, y: y + h * 0.42),
            control2: CGPoint(x: x - w * 0.02, y: y + h * 0.90)
        )
        p.closeSubpath()
        return p
    }
}

private struct PetBatWingShape: Shape {
    func path(in rect: CGRect) -> Path {
        // Right-pointing swept dragon/bat wing with scalloped lower membrane
        var p = Path()
        let w = rect.width
        let h = rect.height
        let x = rect.minX
        let y = rect.minY
        p.move(to: CGPoint(x: x, y: y + h * 0.55))
        p.addQuadCurve(to: CGPoint(x: x + w, y: y + h * 0.08), control: CGPoint(x: x + w * 0.45, y: y - h * 0.05))
        p.addQuadCurve(to: CGPoint(x: x + w * 0.62, y: y + h * 0.72), control: CGPoint(x: x + w * 0.72, y: y + h * 0.38))
        p.addQuadCurve(to: CGPoint(x: x + w * 0.30, y: y + h * 0.88), control: CGPoint(x: x + w * 0.46, y: y + h * 0.58))
        p.addQuadCurve(to: CGPoint(x: x, y: y + h * 0.55), control: CGPoint(x: x + w * 0.14, y: y + h * 0.70))
        p.closeSubpath()
        return p
    }
}

private struct PetAngelWingShape: Shape {
    func path(in rect: CGRect) -> Path {
        // Right-pointing soft feathered angel wing
        var p = Path()
        let w = rect.width
        let h = rect.height
        let x = rect.minX
        let y = rect.minY
        p.move(to: CGPoint(x: x, y: y + h * 0.62))
        p.addCurve(
            to: CGPoint(x: x + w, y: y + h * 0.14),
            control1: CGPoint(x: x + w * 0.28, y: y + h * 0.12),
            control2: CGPoint(x: x + w * 0.72, y: y - h * 0.04)
        )
        p.addCurve(
            to: CGPoint(x: x + w * 0.46, y: y + h * 0.84),
            control1: CGPoint(x: x + w * 0.96, y: y + h * 0.54),
            control2: CGPoint(x: x + w * 0.72, y: y + h * 0.80)
        )
        p.addQuadCurve(to: CGPoint(x: x, y: y + h * 0.62), control: CGPoint(x: x + w * 0.20, y: y + h * 0.88))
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
