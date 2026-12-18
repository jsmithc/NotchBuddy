import AppKit
import SwiftUI

enum BuddyPetKind: String, CaseIterable, Codable, Identifiable {
    case moon = "Nightnotch"
    case orb = "Pip"
    case cat = "Mochi"
    case pup = "Biscuit"
    case spirit = "Bloop"
    case bot = "Byte"
    case drake = "Ember"
    case owl = "Nox"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .moon: return "Moon"
        case .orb: return "Orb"
        case .cat: return "Cat"
        case .pup: return "Pup"
        case .spirit: return "Spirit"
        case .bot: return "Bot"
        case .drake: return "Drake"
        case .owl: return "Owl"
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
    case crimson = "Crimson"
    case coral = "Coral"
    case amber = "Amber"
    case gold = "Gold"
    case mint = "Mint"
    case emerald = "Emerald"
    case teal = "Teal"
    case sky = "Sky"
    case cobalt = "Cobalt"
    case indigo = "Indigo"
    case lavender = "Lavender"
    case magenta = "Magenta"
    case pearl = "Pearl"

    var id: String { rawValue }

    func resolvedColor(accent: Color) -> Color {
        switch self {
        case .matchAccent: return accent
        case .crimson: return Color(red: 0.90, green: 0.17, blue: 0.24)
        case .coral: return Color(red: 1.00, green: 0.45, blue: 0.42)
        case .amber: return Color(red: 1.00, green: 0.62, blue: 0.16)
        case .gold: return Color(red: 1.00, green: 0.80, blue: 0.24)
        case .mint: return Color(red: 0.26, green: 0.90, blue: 0.68)
        case .emerald: return Color(red: 0.16, green: 0.78, blue: 0.46)
        case .teal: return Color(red: 0.14, green: 0.78, blue: 0.84)
        case .sky: return Color(red: 0.30, green: 0.78, blue: 1.00)
        case .cobalt: return Color(red: 0.24, green: 0.50, blue: 1.00)
        case .indigo: return Color(red: 0.44, green: 0.42, blue: 1.00)
        case .lavender: return Color(red: 0.72, green: 0.52, blue: 1.00)
        case .magenta: return Color(red: 0.96, green: 0.36, blue: 0.76)
        case .pearl: return Color(red: 0.92, green: 0.94, blue: 0.98)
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

/// 120fps continuous-phase animated Buddy renderer for all 5 default Buddys and every AI-designed CustomBuddyStyle.
struct BuddyPetView: View {
    let kind: BuddyPetKind
    let accessory: BuddyAccessory
    let color: Color
    let mood: BuddyMood
    var customStyle: CustomBuddyStyle? = nil
    var size: CGFloat = 46
    var interactive: Bool = true
    var fixedTime: Double? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.buddyPetOverlayHidden) private var overlayHidden
    @State private var petImpulseAt: Double = -10
    @State private var showHeart = false
    @State private var reaction: PetReaction = .heart
    @State private var reactionCount = 0
    @State private var moodChangedAt: Double = Date().timeIntervalSinceReferenceDate
    @State private var celebrateAt: Double = -10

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
            } else if overlayHidden {
                renderedPet(at: 0)
            } else {
                // Animated pets are drawn off-screen with ImageRenderer and pushed straight
                // into a CALayer. Any SwiftUI-driven animation inside the notch window costs
                // a full window update every frame (layout pass over every view, and with
                // plain views a re-layout of the whole chat), which pinned a core on the
                // Buddy tab. Swapping layer contents touches none of that.
                BuddyPetLayerAnimator(
                    side: size * 1.28,
                    paused: reduceMotion,
                    render: { time in AnyView(renderedPet(at: time)) }
                )
            }
        }
        .frame(width: size * 1.28, height: size * 1.28)
        .contentShape(Circle())
        .onTapGesture {
            guard interactive else { return }
            triggerPetReaction()
        }
        .onChange(of: mood) { old, new in
            let now = Date().timeIntervalSinceReferenceDate
            moodChangedAt = now
            // A finished reply (working -> happy/idle) earns a little celebration hop.
            let wasWorking = old == .thinking || old == .searching || old == .speaking
            if wasWorking && (new == .happy || new == .idle) { celebrateAt = now }
        }
    }

    private func triggerPetReaction() {
        let now = Date().timeIntervalSinceReferenceDate
        // Rapid taps make Pip dizzy; otherwise cycle through reactions.
        if now - petImpulseAt < 0.9 { reactionCount += 1 } else { reactionCount = 0 }
        let cycle: [PetReaction] = [.heart, .spin, .giggle, .sparkle]
        reaction = reactionCount >= 3 ? .dizzy : cycle[Int(now * 7).quotientAndRemainder(dividingBy: cycle.count).remainder]
        petImpulseAt = now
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

        let live = fixedTime == nil && !overlayHidden && rawT > 1000
        let gaze = live ? BuddyPetPointer.gaze : .zero
        let behavior = live ? self.behavior(rawT: rawT, petElapsed: petElapsed) : PetBehavior()
        let kin = combinedKinematics(t: t, petSpring: petSpring, behavior: behavior, gaze: gaze)

        ZStack {
            // 0. Soft ground shadow for floating Pip: shrinks as it rises.
            if customStyle == nil && kind == .orb {
                let lift = max(0, -kin.dy) / max(size, 1)
                Ellipse()
                    .fill(Color.black.opacity(0.35 - Double(lift) * 0.6))
                    .frame(width: size * (0.62 - lift * 0.5), height: size * 0.1)
                    .blur(radius: size * 0.03)
                    .offset(y: size * 0.52)
            }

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
                    presetPetBody(t: t, rawT: rawT, gaze: gaze, expression: behavior.expression)
                    presetPetFace(t: t, isBlinking: isBlinking)
                }
                accessoryOverlay(t: t)
            }
            .frame(width: size, height: size)
            .offset(x: kin.dx, y: kin.dy)
            .rotationEffect(.degrees(kin.tilt))
            .scaleEffect(x: kin.sx, y: kin.sy)

            // 4. Behavior effects: sleepy Zs, celebration and sparkle stars.
            if behavior.sleeping {
                ForEach(0..<2, id: \.self) { i in
                    let p = ((rawT * 0.45) + Double(i) * 0.5).truncatingRemainder(dividingBy: 1.0)
                    Text("z")
                        .font(.system(size: max(7, size * (0.16 + 0.08 * p)), weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85 * (1 - p)))
                        .offset(x: size * (0.28 + 0.1 * p), y: -size * (0.26 + 0.26 * p))
                }
            }
            if behavior.stars > 0 {
                ForEach(0..<5, id: \.self) { i in
                    let ang = Double(i) / 5.0 * .pi * 2 + 0.4
                    let r = size * (0.3 + 0.24 * behavior.stars)
                    Image(systemName: "sparkle")
                        .font(.system(size: max(6, size * 0.16)))
                        .foregroundStyle(i % 2 == 0 ? Color.yellow : activePrimary)
                        .opacity(1 - behavior.stars)
                        .offset(x: CGFloat(cos(ang)) * r, y: CGFloat(sin(ang)) * r - size * 0.1)
                }
            }

            // 5. Floating heart burst when petted
            if showHeart && reaction == .heart {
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

    private func combinedKinematics(t: Double, petSpring: Double, behavior: PetBehavior, gaze: CGVector) -> Kinematics {
        var kin = kinematics(t: t, petSpring: petSpring)
        let rigged = customStyle == nil && kind != .orb
        kin.dx += behavior.dx * size + (rigged ? 0 : gaze.dx * size * 0.03)
        kin.dy += behavior.dy * size - (rigged ? 0 : gaze.dy * size * 0.02)
        kin.tilt += behavior.tilt + (rigged ? 0 : Double(gaze.dx) * 4)
        kin.sx *= behavior.sx
        kin.sy *= behavior.sy
        return kin
    }

    private struct PetBehavior {
        var dx: CGFloat = 0, dy: CGFloat = 0, tilt: Double = 0
        var sx: CGFloat = 1, sy: CGFloat = 1
        var expression: PetExpression = .normal
        var sleeping = false
        var stars: Double = 0   // 0...1 progress of a star burst, 0 = none
    }

    /// Codex-style life: tap reactions, a hop after each finished reply, idle routines
    /// (hop, look around, stretch, yawn) and dozing off when nothing happens for a while.
    /// Pure functions of time, so they cost nothing between frames.
    private func behavior(rawT: Double, petElapsed: Double) -> PetBehavior {
        var b = PetBehavior()
        let floating = customStyle == nil ? (kind == .orb || kind == .spirit || kind == .bot) : true
        let rigged = customStyle == nil && kind != .orb
        func ease(_ x: Double) -> Double { let c = min(max(x, 0), 1); return c * c * (3 - 2 * c) }
        func hop(_ e: Double, _ dur: Double, height: CGFloat) {
            let p = e / dur
            let arc = sin(p * .pi)
            b.dy -= CGFloat(arc) * height
            let squash = CGFloat(max(0, 1 - p * 5)) * 0.12 + CGFloat(max(0, (p - 0.85) * 6.6)) * 0.1
            b.sx *= 1 + squash
            b.sy *= 1 - squash + CGFloat(arc) * 0.06
        }

        // Tap reactions (1.2 s).
        if petElapsed < 1.2 {
            switch reaction {
            case .heart:
                b.expression = .normal
            case .spin:
                b.tilt = 360 * ease(petElapsed / 0.8)
                if floating { hop(min(petElapsed, 0.8), 0.8, height: 0.12) }
            case .giggle:
                b.dx = CGFloat(sin(petElapsed * 38) * exp(-petElapsed * 3)) * 0.06
                b.tilt = sin(petElapsed * 38) * exp(-petElapsed * 3) * 8
                b.expression = .wink
            case .sparkle:
                if petElapsed < 0.7 { hop(petElapsed, 0.7, height: 0.18) }
                b.stars = min(1, petElapsed / 1.2)
                b.expression = .surprised
            case .dizzy:
                b.tilt = sin(petElapsed * 9) * 14
                b.dx = CGFloat(sin(petElapsed * 4.5)) * 0.05
                b.expression = .dizzy
            }
            return b
        }

        // Celebration after a reply finishes (1.3 s): two hops and a star burst.
        let ce = rawT - celebrateAt
        if ce >= 0 && ce < 1.3 {
            if ce < 0.5 { hop(ce, 0.5, height: floating ? 0.16 : 0.08) }
            else if ce < 0.9 { hop(ce - 0.5, 0.4, height: floating ? 0.09 : 0.05) }
            b.stars = min(1, ce / 1.3)
            return b
        }

        guard effectiveMood == .idle else { return b }

        // Doze off after 75 s with no mood change, no tap, and a still cursor.
        let quietFor = rawT - max(moodChangedAt, petImpulseAt, BuddyPetPointer.lastMoveAt)
        if quietFor > 75 {
            b.sleeping = true
            b.expression = .sleep
            let breath = CGFloat(sin(rawT * 1.4)) * 0.035
            b.sx *= 1 + breath
            b.sy *= 1 - breath * 0.6
            b.dy += floating ? 0.05 : 0.02
            b.tilt = -6
            return b
        }

        // Rigged styles perform their own scheduled idle clips inside the artwork.
        if rigged { return b }

        // Idle routine, a 24 s loop; offset per pet kind so several pets don't sync up.
        let phase = (rawT + Double(kind.rawValue.count) * 3.1).truncatingRemainder(dividingBy: 24)
        switch phase {
        case 5.0..<5.9:
            if floating { hop(phase - 5.0, 0.45, height: 0.1); if phase >= 5.45 { hop(phase - 5.45, 0.45, height: 0.07) } }
            else { b.tilt = sin((phase - 5) * .pi * 2.2) * 6 }
        case 11.0..<12.6:
            // Look around: lean left, then right.
            let e = (phase - 11) / 1.6
            b.tilt = sin(e * .pi * 2) * 7
            b.dx = CGFloat(sin(e * .pi * 2)) * 0.04
        case 17.0..<18.2:
            // Stretch: tall then squat.
            let e = (phase - 17) / 1.2
            let st = CGFloat(sin(e * .pi)) * 0.1
            b.sy *= 1 + st
            b.sx *= 1 - st * 0.6
        case 21.0..<22.4 where quietFor > 30:
            // Yawn once things have been quiet for a while.
            b.expression = .yawn
            let e = (phase - 21) / 1.4
            b.sy *= 1 + CGFloat(sin(e * .pi)) * 0.05
            b.tilt = -sin(e * .pi) * 5
        default:
            break
        }
        return b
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
            // Character-specific outer motion (grounded characters stay planted so their internal skeletal animations shine!)
            switch kind {
            case .orb:
                // Pip: subtle weightless orbital drift (plasma arcs & morphing run inside Canvas)
                k.dx = CGFloat(sin(t * 1.1)) * size * 0.028
                k.dy = CGFloat(cos(t * 1.6)) * size * 0.032
            default:
                // Every other style is skeletally rigged inside its artwork: no outer sway, drift or tilt.
                k.dx = 0
                k.dy = 0
                k.tilt = 0
            }
        }

        // Restrained mood overlays (grounded styles express mood through skeletal limbs, head, eyes, and jaw — never floating bob!)
        let isGroundedPreset = (customStyle == nil) && kind != .orb
        switch effectiveMood {
        case .listening:
            if !isGroundedPreset {
                k.dy -= size * 0.025
                k.tilt -= 4.5
            }
        case .thinking:
            if !isGroundedPreset {
                k.tilt += sin(t * 1.8) * 4.5
            }
        case .searching:
            if !isGroundedPreset {
                k.tilt += sin(t * 3.6) * 5.5
            }
        case .speaking:
            if !isGroundedPreset {
                let talkPulse = CGFloat(abs(sin(t * 7.8))) * 0.04
                k.sx += talkPulse * 0.4
                k.sy += talkPulse
            }
        case .happy:
            let joy = CGFloat(abs(sin(t * 6.0)))
            k.dy -= joy * size * (isGroundedPreset ? 0.03 : 0.07)
            if !isGroundedPreset {
                k.tilt += sin(t * 6.0) * 5.5
            }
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
            // Smooth radial ambient aura (zero hard circular boundary, zero blur cost at 120fps)
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            activePrimary.opacity(effectiveMood == .thinking || effectiveMood == .searching ? 0.24 : 0.12),
                            activePrimary.opacity(effectiveMood == .thinking || effectiveMood == .searching ? 0.09 : 0.04),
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
                switch kind {
                case .orb:
                    Circle()
                        .stroke(
                            AngularGradient(colors: [color.opacity(0), Color.white.opacity(0.42), color.opacity(0.65), color.opacity(0)], center: .center),
                            lineWidth: max(1, size * 0.028)
                        )
                        .frame(width: size * 0.96, height: size * 0.96)
                        .rotationEffect(.degrees((rawT * 42).truncatingRemainder(dividingBy: 360)))
                case .spirit:
                    ForEach(0..<3, id: \.self) { i in
                        let phase = (t * 0.42 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                        let xOff = CGFloat([-0.42, 0.42, -0.26][i]) * size
                        Circle()
                            .stroke(Color.white.opacity(0.50 * sin(phase * .pi)), lineWidth: 1)
                            .frame(width: max(3, size * 0.085), height: max(3, size * 0.085))
                            .offset(x: xOff + CGFloat(sin(phase * 6)) * 2, y: size * (0.28 - CGFloat(phase) * 0.78))
                    }
                case .bot:
                    EmptyView()
                case .drake:
                    if effectiveMood == .thinking || effectiveMood == .speaking || effectiveMood == .happy {
                        let pulse = 0.5 + 0.5 * sin(t * 3.2)
                        Circle()
                            .fill(RadialGradient(colors: [Color(red: 1.0, green: 0.55, blue: 0.15).opacity(0.28 * pulse), .clear], center: .center, startRadius: 0, endRadius: size * 0.55))
                            .frame(width: size * 1.1, height: size * 1.1)
                    }
                case .owl:
                    if effectiveMood == .thinking || effectiveMood == .listening {
                        Circle()
                            .stroke(Color(red: 1.0, green: 0.85, blue: 0.4).opacity(0.22 + 0.12 * sin(t * 2)), lineWidth: max(1, size * 0.02))
                            .frame(width: size * 1.02, height: size * 1.02)
                    }
                case .cat, .pup, .moon:
                    EmptyView()
                }
            }
        }
    }

    private func presetPetBody(t: Double, rawT: Double, gaze: CGVector = .zero, expression: PetExpression = .normal) -> some View {
        let phase = rawT.truncatingRemainder(dividingBy: 3.7)
        return DefaultBuddyArtwork(kind: kind, color: color, mood: effectiveMood,
            blinking: phase > 3.54 && phase < 3.68 && effectiveMood != .happy, time: t,
            gaze: gaze, expression: expression)
            .frame(width: size, height: size)
    }

    private func presetPetFace(t: Double, isBlinking: Bool) -> some View { EmptyView() }

    // MARK: - AI-Designed Custom Buddy Renderer (Continuous 120fps Secondary Motion)

    @ViewBuilder
    private func customPetBody(_ style: CustomBuddyStyle, t: Double, rawT: Double) -> some View {
        let grad = LinearGradient(
            colors: [style.primaryColor, style.secondaryColor],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        ZStack {
            // Optional agent-authored vector layers behind the body
            ForEach(style.customLayers.filter(\.behindBody)) { layer in
                customVectorLayerView(layer, t: t)
            }

            customSideFeature(style.sideFeature, style: style, t: t)
            customTopFeature(style.topFeature, style: style, t: t)

            // Main body silhouette with clipped pattern markings & subtle rim highlight
            customBodyFillAndPattern(style, grad: grad, t: t)

            // Subtle top specular highlight (gentler when patterned so stripes/spots stay bold)
            Ellipse()
                .fill(Color.white.opacity(style.pattern == .none ? 0.22 : 0.14))
                .frame(width: size * 0.28, height: size * 0.11)
                .offset(x: -size * 0.10 + CGFloat(sin(t * 1.6)) * size * 0.02, y: -size * 0.24)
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
            } else if style.sideFeature == .whiskers && size >= 26 {
                let flex = sin(t * 2.4) * 3.5
                HStack(spacing: size * 0.56) {
                    VStack(spacing: size * 0.045) {
                        Capsule().fill(style.patternColor.opacity(0.68)).frame(width: size * 0.17, height: max(1, size * 0.022)).rotationEffect(.degrees(-8 - flex))
                        Capsule().fill(style.patternColor.opacity(0.68)).frame(width: size * 0.17, height: max(1, size * 0.022)).rotationEffect(.degrees(8 + flex))
                    }
                    VStack(spacing: size * 0.045) {
                        Capsule().fill(style.patternColor.opacity(0.68)).frame(width: size * 0.17, height: max(1, size * 0.022)).rotationEffect(.degrees(8 + flex))
                        Capsule().fill(style.patternColor.opacity(0.68)).frame(width: size * 0.17, height: max(1, size * 0.022)).rotationEffect(.degrees(-8 - flex))
                    }
                }
                .offset(y: size * 0.10)
            }

            // Optional agent-authored vector layers in front of body/pattern
            ForEach(style.customLayers.filter { !$0.behindBody }) { layer in
                customVectorLayerView(layer, t: t)
            }
        }
    }

    @ViewBuilder
    private func customBodyFillAndPattern(_ style: CustomBuddyStyle, grad: LinearGradient, t: Double) -> some View {
        let shape = PetBodyAnyShape(style.bodyShape)
        let dims = customBodyDimensions(for: style.bodyShape)
        let strokeColor: Color = (style.bodyShape == .diamond || style.bodyShape == .hex)
            ? style.accentColor.opacity(0.55)
            : Color.white.opacity(0.28)

        ZStack {
            shape.fill(grad)
            if style.pattern != .none {
                customPatternOverlay(style, dims: dims, t: t)
                    .frame(width: dims.width, height: dims.height)
                    .clipShape(shape)
            }
            shape.stroke(strokeColor, lineWidth: max(0.8, size * 0.024))
        }
        .frame(width: dims.width, height: dims.height)
    }

    private func customBodyDimensions(for shape: CustomBodyShape) -> CGSize {
        switch shape {
        case .round: return CGSize(width: size * 0.80, height: size * 0.80)
        case .squircle: return CGSize(width: size * 0.78, height: size * 0.74)
        case .oval: return CGSize(width: size * 0.68, height: size * 0.84)
        case .long: return CGSize(width: size * 0.66, height: size * 0.86)
        case .pear: return CGSize(width: size * 0.80, height: size * 0.82)
        case .diamond: return CGSize(width: size * 0.82, height: size * 0.84)
        case .cloud: return CGSize(width: size * 0.88, height: size * 0.74)
        case .hex: return CGSize(width: size * 0.82, height: size * 0.78)
        }
    }

    @ViewBuilder
    private func customPatternOverlay(_ style: CustomBuddyStyle, dims: CGSize, t: Double) -> some View {
        let patColor = style.patternColor
        let w = dims.width

        Canvas { ctx, canvasSize in
            let cw = canvasSize.width
            let ch = canvasSize.height
            switch style.pattern {
            case .none:
                break
            case .zebraStripes:
                // Iconic tapered organic zebra stripes sweeping inward from both sides + center forehead stripe
                let leftBands: [(CGFloat, CGFloat, CGFloat)] = [
                    (0.14, 0.34, 0.085),
                    (0.32, 0.38, 0.092),
                    (0.51, 0.32, 0.088),
                    (0.70, 0.28, 0.080)
                ]
                for (yFrac, reach, thick) in leftBands {
                    let y = ch * yFrac
                    var lp = Path()
                    lp.move(to: CGPoint(x: -2, y: y - ch * thick * 0.5))
                    lp.addQuadCurve(to: CGPoint(x: cw * reach, y: y + ch * 0.03), control: CGPoint(x: cw * reach * 0.55, y: y - ch * 0.02))
                    lp.addQuadCurve(to: CGPoint(x: -2, y: y + ch * thick * 0.55), control: CGPoint(x: cw * reach * 0.50, y: y + ch * thick * 0.45))
                    lp.closeSubpath()
                    ctx.fill(lp, with: .color(patColor))

                    var rp = Path()
                    rp.move(to: CGPoint(x: cw + 2, y: y - ch * thick * 0.45))
                    rp.addQuadCurve(to: CGPoint(x: cw * (1 - reach), y: y + ch * 0.02), control: CGPoint(x: cw * (1 - reach * 0.55), y: y - ch * 0.02))
                    rp.addQuadCurve(to: CGPoint(x: cw + 2, y: y + ch * thick * 0.55), control: CGPoint(x: cw * (1 - reach * 0.50), y: y + ch * thick * 0.45))
                    rp.closeSubpath()
                    ctx.fill(rp, with: .color(patColor))
                }
                // Forehead center chevron stripe
                var centerStripe = Path()
                centerStripe.move(to: CGPoint(x: cw * 0.44, y: -2))
                centerStripe.addLine(to: CGPoint(x: cw * 0.56, y: -2))
                centerStripe.addLine(to: CGPoint(x: cw * 0.50, y: ch * 0.28))
                centerStripe.closeSubpath()
                ctx.fill(centerStripe, with: .color(patColor))

            case .tigerStripes:
                // Bold forehead M-stripes + angled cheek stripes
                for dx in [-0.14, 0.0, 0.14] as [CGFloat] {
                    var s = Path()
                    s.move(to: CGPoint(x: cw * (0.5 + dx - 0.04), y: -2))
                    s.addLine(to: CGPoint(x: cw * (0.5 + dx + 0.04), y: -2))
                    s.addLine(to: CGPoint(x: cw * (0.5 + dx * 0.7), y: ch * (dx == 0 ? 0.25 : 0.20)))
                    s.closeSubpath()
                    ctx.fill(s, with: .color(patColor))
                }
                for yFrac in [0.46, 0.62] as [CGFloat] {
                    var l = Path()
                    l.move(to: CGPoint(x: -2, y: ch * yFrac))
                    l.addLine(to: CGPoint(x: cw * 0.26, y: ch * (yFrac + 0.05)))
                    l.addLine(to: CGPoint(x: -2, y: ch * (yFrac + 0.09)))
                    l.closeSubpath()
                    ctx.fill(l, with: .color(patColor))

                    var r = Path()
                    r.move(to: CGPoint(x: cw + 2, y: ch * yFrac))
                    r.addLine(to: CGPoint(x: cw * 0.74, y: ch * (yFrac + 0.05)))
                    r.addLine(to: CGPoint(x: cw + 2, y: ch * (yFrac + 0.09)))
                    r.closeSubpath()
                    ctx.fill(r, with: .color(patColor))
                }

            case .spots:
                let spots: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                    (0.16, 0.20, 0.18, 0.15),
                    (0.76, 0.24, 0.17, 0.15),
                    (0.14, 0.66, 0.22, 0.18),
                    (0.74, 0.68, 0.20, 0.16),
                    (0.46, 0.10, 0.14, 0.11),
                    (0.50, 0.84, 0.18, 0.14)
                ]
                for (x, y, rw, rh) in spots {
                    ctx.fill(Path(ellipseIn: CGRect(x: cw * (x - rw * 0.5), y: ch * (y - rh * 0.5), width: cw * rw, height: ch * rh)), with: .color(patColor.opacity(0.92)))
                }

            case .panda:
                // Classic tilted dark panda eye patches + dark lower shoulder saddle
                let lPatch = Path(ellipseIn: CGRect(x: cw * 0.18, y: ch * 0.30, width: cw * 0.25, height: ch * 0.22))
                let rPatch = Path(ellipseIn: CGRect(x: cw * 0.57, y: ch * 0.30, width: cw * 0.25, height: ch * 0.22))
                ctx.fill(lPatch, with: .color(patColor))
                ctx.fill(rPatch, with: .color(patColor))
                ctx.fill(Path(CGRect(x: 0, y: ch * 0.78, width: cw, height: ch * 0.26)), with: .color(patColor.opacity(0.92)))

            case .belly:
                let bellyRect = CGRect(x: cw * 0.18, y: ch * 0.48, width: cw * 0.64, height: ch * 0.56)
                ctx.fill(Path(ellipseIn: bellyRect), with: .color(patColor.opacity(0.88)))

            case .scales:
                let shimmer = 0.25 + 0.15 * sin(t * 2.4)
                for row in 0..<4 {
                    for col in 0..<5 {
                        let cx = cw * (0.14 + CGFloat(col) * 0.18 + (row % 2 == 0 ? 0 : 0.09))
                        let cy = ch * (0.20 + CGFloat(row) * 0.20)
                        var arc = Path()
                        arc.addArc(center: CGPoint(x: cx, y: cy), radius: cw * 0.09, startAngle: .degrees(10), endAngle: .degrees(170), clockwise: false)
                        ctx.stroke(arc, with: .color(patColor.opacity(shimmer + 0.25)), lineWidth: max(1.0, w * 0.024))
                    }
                }

            case .gradientBands:
                ctx.fill(Path(CGRect(x: 0, y: ch * 0.0, width: cw, height: ch * 0.30)), with: .color(style.accentColor.opacity(0.32)))
                ctx.fill(Path(CGRect(x: 0, y: ch * 0.68, width: cw, height: ch * 0.34)), with: .color(patColor.opacity(0.42)))

            case .bandana:
                var scarf = Path()
                scarf.move(to: CGPoint(x: 0, y: ch * 0.74))
                scarf.addLine(to: CGPoint(x: cw, y: ch * 0.74))
                scarf.addLine(to: CGPoint(x: cw * 0.50, y: ch * 1.02))
                scarf.closeSubpath()
                ctx.fill(scarf, with: .color(patColor.opacity(0.95)))
            }
        }
    }

    @ViewBuilder
    private func customVectorLayerView(_ layer: CustomVectorLayer, t: Double) -> some View {
        let lw = CGFloat(layer.w) * size
        let lh = CGFloat(layer.h) * size
        let animDX: CGFloat = layer.anim == "sway" ? CGFloat(sin(t * 2.6)) * size * 0.03 : 0
        let animDY: CGFloat = layer.anim == "bob" ? CGFloat(sin(t * 3.0)) * size * 0.035 : 0
        let animRot: Double = layer.anim == "flap" ? sin(t * 4.8) * 14.0 : (layer.anim == "sway" ? sin(t * 2.6) * 8.0 : 0)
        let animScale: CGFloat = layer.anim == "pulse" ? CGFloat(1.0 + 0.09 * sin(t * 3.4)) : 1.0

        Group {
            switch layer.kind {
            case "circle":
                Circle().fill(layer.color)
            case "ellipse":
                Ellipse().fill(layer.color)
            case "rect":
                RoundedRectangle(cornerRadius: min(lw, lh) * 0.22, style: .continuous).fill(layer.color)
            case "capsule", "stripe":
                Capsule().fill(layer.color)
            case "triangle":
                PetTriangle().fill(layer.color)
            case "diamond":
                PetDiamondShape().fill(layer.color)
            default:
                Ellipse().fill(layer.color)
            }
        }
        .frame(width: lw, height: lh)
        .scaleEffect(animScale)
        .rotationEffect(.degrees(layer.rotation + animRot))
        .offset(x: CGFloat(layer.x) * size + animDX, y: CGFloat(layer.y) * size + animDY)
    }

    @ViewBuilder
    private func customTopFeature(_ feature: CustomTopFeature, style: CustomBuddyStyle, t: Double) -> some View {
        let primary = style.primaryColor
        let accent = style.accentColor
        let darkMark = style.patternColor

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
        case .horseEars:
            let l = -14.0 + sin(t * 2.7) * 5.0
            let r = 14.0 + sin(t * 2.7 - 0.6) * 5.0
            ZStack {
                Capsule().fill(primary).frame(width: size * 0.16, height: size * 0.32)
                    .overlay(Capsule().fill(darkMark.opacity(0.75)).frame(width: size * 0.08, height: size * 0.18).offset(y: size * 0.02))
                    .rotationEffect(.degrees(l), anchor: .bottom).offset(x: -size * 0.23, y: -size * 0.38)
                Capsule().fill(primary).frame(width: size * 0.16, height: size * 0.32)
                    .overlay(Capsule().fill(darkMark.opacity(0.75)).frame(width: size * 0.08, height: size * 0.18).offset(y: size * 0.02))
                    .rotationEffect(.degrees(r), anchor: .bottom).offset(x: size * 0.23, y: -size * 0.38)
            }
        case .mane:
            // Tall twitching equine ears + upright swaying striped zebra/horse mane crest!
            let l = -16.0 + sin(t * 2.8) * 5.5
            let r = 16.0 + sin(t * 2.8 - 0.7) * 5.5
            let sway = sin(t * 3.0) * 6.5
            ZStack {
                // Equine ears with crisp tips & inner ear
                Capsule().fill(primary).frame(width: size * 0.15, height: size * 0.32)
                    .overlay(Capsule().fill(darkMark.opacity(0.85)).frame(width: size * 0.07, height: size * 0.18))
                    .rotationEffect(.degrees(l), anchor: .bottom).offset(x: -size * 0.24, y: -size * 0.38)
                Capsule().fill(primary).frame(width: size * 0.15, height: size * 0.32)
                    .overlay(Capsule().fill(darkMark.opacity(0.85)).frame(width: size * 0.07, height: size * 0.18))
                    .rotationEffect(.degrees(r), anchor: .bottom).offset(x: size * 0.24, y: -size * 0.38)
                // Upright tufted mane (striped alternating dark & primary tufts!)
                HStack(spacing: -size * 0.02) {
                    Capsule().fill(darkMark).frame(width: size * 0.085, height: size * 0.22).rotationEffect(.degrees(-14 + sway * 0.6))
                    Capsule().fill(primary).frame(width: size * 0.085, height: size * 0.26).rotationEffect(.degrees(-3 + sway * 0.8))
                    Capsule().fill(darkMark).frame(width: size * 0.09, height: size * 0.28).rotationEffect(.degrees(3 + sway))
                    Capsule().fill(primary).frame(width: size * 0.08, height: size * 0.22).rotationEffect(.degrees(14 + sway * 0.6))
                }
                .offset(y: -size * 0.44)
            }
        case .floppyEars:
            let earBounce = sin(t * 2.9 - 0.55) * 9.0
            ZStack {
                Capsule().fill(style.pattern == .none ? accent : darkMark).frame(width: size * 0.21, height: size * 0.44)
                    .rotationEffect(.degrees(14 + earBounce), anchor: .top).offset(x: -size * 0.37, y: size * 0.04)
                Capsule().fill(style.pattern == .none ? accent : darkMark).frame(width: size * 0.21, height: size * 0.44)
                    .rotationEffect(.degrees(-14 - earBounce), anchor: .top).offset(x: size * 0.37, y: size * 0.04)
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
            let earFill = style.pattern == .panda ? darkMark : primary
            ZStack {
                Circle().fill(earFill).frame(width: size * 0.26, height: size * 0.26)
                    .overlay(Circle().fill(accent.opacity(0.55)).scaleEffect(0.50))
                    .offset(x: -size * 0.28, y: -size * 0.30 + bob)
                Circle().fill(earFill).frame(width: size * 0.26, height: size * 0.26)
                    .overlay(Circle().fill(accent.opacity(0.55)).scaleEffect(0.50))
                    .offset(x: size * 0.28, y: -size * 0.30 - bob)
            }
        case .horns:
            ZStack {
                PetTriangle().fill(accent).frame(width: size * 0.18, height: size * 0.30)
                    .rotationEffect(.degrees(-28)).offset(x: -size * 0.22, y: -size * 0.38)
                PetTriangle().fill(accent).frame(width: size * 0.18, height: size * 0.30)
                    .rotationEffect(.degrees(28)).offset(x: size * 0.22, y: -size * 0.38)
            }
        case .antlers:
            let sway = sin(t * 2.1) * 4.0
            ZStack {
                ForEach([-1.0, 1.0], id: \.self) { side in
                    ZStack {
                        Capsule().fill(accent).frame(width: size * 0.06, height: size * 0.32)
                        Capsule().fill(accent).frame(width: size * 0.05, height: size * 0.16)
                            .rotationEffect(.degrees(side * 42)).offset(x: side * size * 0.07, y: -size * 0.04)
                        Capsule().fill(accent).frame(width: size * 0.045, height: size * 0.13)
                            .rotationEffect(.degrees(-side * 36)).offset(x: -side * size * 0.05, y: -size * 0.09)
                    }
                    .rotationEffect(.degrees(side * (16 + sway)), anchor: .bottom)
                    .offset(x: side * size * 0.21, y: -size * 0.42)
                }
            }
        case .unicornHorn:
            let shimmer = 0.92 + 0.10 * sin(t * 4.5)
            ZStack {
                PetTriangle().fill(primary).frame(width: size * 0.20, height: size * 0.24)
                    .rotationEffect(.degrees(-22)).offset(x: -size * 0.26, y: -size * 0.34)
                PetTriangle().fill(primary).frame(width: size * 0.20, height: size * 0.24)
                    .rotationEffect(.degrees(22)).offset(x: size * 0.26, y: -size * 0.34)
                PetTriangle()
                    .fill(LinearGradient(colors: [.white, accent, .pink], startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.16, height: size * 0.36)
                    .shadow(color: accent.opacity(0.65), radius: 3)
                    .scaleEffect(shimmer)
                    .offset(y: -size * 0.46)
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
        case .crest:
            let sway = sin(t * 3.4) * 8.0
            HStack(spacing: -size * 0.02) {
                Capsule().fill(accent).frame(width: size * 0.09, height: size * 0.20).rotationEffect(.degrees(-22 + sway))
                Capsule().fill(primary).frame(width: size * 0.10, height: size * 0.28).rotationEffect(.degrees(sway))
                Capsule().fill(accent).frame(width: size * 0.09, height: size * 0.20).rotationEffect(.degrees(22 + sway))
            }
            .offset(y: -size * 0.44)
        case .crown:
            let tilt = sin(t * 2.2) * 5.0
            PetCrownShape()
                .fill(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.36, height: size * 0.22)
                .shadow(color: .yellow.opacity(0.45), radius: 3)
                .rotationEffect(.degrees(tilt))
                .offset(y: -size * 0.46)
        case .halo:
            Ellipse()
                .stroke(accent.opacity(0.95), lineWidth: max(1.6, size * 0.048))
                .shadow(color: accent.opacity(0.6), radius: 3)
                .frame(width: size * 0.56, height: size * 0.15)
                .offset(y: -size * 0.52 + CGFloat(sin(t * 2.5)) * size * 0.03)
        }
    }

    @ViewBuilder
    private func customSideFeature(_ feature: CustomSideFeature, style: CustomBuddyStyle, t: Double) -> some View {
        let primary = style.primaryColor
        let accent = style.accentColor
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
        case .tail:
            let wag = 10.0 + sin(t * 3.4) * 15.0
            ZStack(alignment: .topTrailing) {
                PetCurvedTail()
                    .stroke(primary.opacity(0.95), style: StrokeStyle(lineWidth: max(2.2, size * 0.085), lineCap: .round))
                    .frame(width: size * 0.36, height: size * 0.36)
                Circle()
                    .fill(style.pattern == .none ? accent : style.patternColor)
                    .frame(width: size * 0.13, height: size * 0.13)
                    .offset(x: -size * 0.02, y: size * 0.01)
            }
            .rotationEffect(.degrees(wag), anchor: .bottomLeading)
            .offset(x: size * 0.39, y: size * 0.09)
        case .cape:
            let flutter = sin(t * 3.2) * 5.0
            PetTriangle()
                .fill(LinearGradient(colors: [accent, accent.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 1.04, height: size * 0.62)
                .rotationEffect(.degrees(flutter), anchor: .top)
                .offset(y: size * 0.16)
        case .none, .blush, .headphones, .paws, .whiskers:
            EmptyView()
        }
    }

    @ViewBuilder
    private func customPetFace(_ style: CustomBuddyStyle, t: Double, isBlinking: Bool) -> some View {
        let lookX: CGFloat = effectiveMood == .searching
            ? CGFloat(sin(t * 4.6)) * size * 0.07
            : (effectiveMood == .thinking ? CGFloat(sin(t * 1.6)) * size * 0.04 : 0)
        let faceYOffset: CGFloat = style.muzzle == .snout ? -size * 0.02 : 0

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
                VStack(spacing: style.muzzle == .snout ? size * 0.06 : (effectiveMood == .happy ? size * 0.08 : size * 0.05)) {
                    ZStack {
                        HStack(spacing: effectiveMood == .happy ? size * 0.18 : size * 0.16) {
                            ForEach(0..<2, id: \.self) { _ in
                                customEye(style.eyeStyle, accent: style.accentColor, isBlinking: isBlinking)
                            }
                        }
                        if style.eyeStyle == .glasses && size >= 24 {
                            HStack(spacing: 0) {
                                Circle().stroke(style.accentColor, lineWidth: max(1.2, size * 0.032)).frame(width: size * 0.24, height: size * 0.24)
                                Rectangle().fill(style.accentColor).frame(width: size * 0.08, height: max(1.2, size * 0.028))
                                Circle().stroke(style.accentColor, lineWidth: max(1.2, size * 0.032)).frame(width: size * 0.24, height: size * 0.24)
                            }
                        }
                    }
                    .offset(x: lookX)

                    if size >= 22 {
                        customMuzzle(style, t: t)
                    }
                }
                .offset(y: faceYOffset)
            }
        }
    }

    @ViewBuilder
    private func customMuzzle(_ style: CustomBuddyStyle, t: Double) -> some View {
        switch style.muzzle {
        case .snout:
            // Rounded protruding equine/zebra/cow snout with nostrils + friendly mouth!
            let snoutFill = style.pattern == .zebraStripes
                ? Color(red: 0.20, green: 0.21, blue: 0.25)
                : style.accentColor.opacity(0.92)
            let nostrilFill = style.pattern == .zebraStripes
                ? Color.black.opacity(0.85)
                : Color.black.opacity(0.65)
            ZStack {
                Capsule()
                    .fill(snoutFill)
                    .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: max(0.6, size * 0.016)))
                    .frame(width: size * 0.44, height: size * 0.24)
                VStack(spacing: size * 0.028) {
                    HStack(spacing: size * 0.12) {
                        Ellipse().fill(nostrilFill).frame(width: size * 0.065, height: size * 0.05)
                        Ellipse().fill(nostrilFill).frame(width: size * 0.065, height: size * 0.05)
                    }
                    if effectiveMood == .speaking {
                        Capsule().fill(Color.black.opacity(0.82))
                            .frame(width: size * 0.12, height: size * (0.035 + 0.045 * abs(sin(t * 7.5))))
                    } else {
                        PetSmileArc()
                            .stroke(style.pattern == .zebraStripes ? Color.white.opacity(0.78) : Color.black.opacity(0.75),
                                    style: StrokeStyle(lineWidth: max(1.1, size * 0.028), lineCap: .round))
                            .frame(width: size * 0.16, height: size * 0.05)
                    }
                }
            }
            .offset(y: size * 0.04)

        case .beak:
            let open = effectiveMood == .speaking ? size * 0.035 * abs(sin(t * 7.5)) : 0
            VStack(spacing: open) {
                PetTriangle()
                    .fill(Color.orange)
                    .frame(width: size * 0.18, height: size * 0.13)
                    .rotationEffect(.degrees(180))
                if open > 0.5 {
                    Capsule().fill(Color.orange.opacity(0.85)).frame(width: size * 0.11, height: size * 0.04)
                }
            }

        case .catNose:
            VStack(spacing: size * 0.012) {
                PetTriangle().fill(Color.pink.opacity(0.88)).frame(width: size * 0.085, height: size * 0.055).rotationEffect(.degrees(180))
                if effectiveMood == .speaking {
                    Capsule().fill(Color.black.opacity(0.78)).frame(width: size * 0.10, height: size * (0.04 + 0.05 * abs(sin(t * 7.5))))
                } else {
                    PetSmileArc().stroke(Color.black.opacity(0.75), style: StrokeStyle(lineWidth: max(1.1, size * 0.032), lineCap: .round))
                        .frame(width: size * 0.14, height: size * 0.055)
                }
            }

        case .pupNose:
            VStack(spacing: size * 0.015) {
                Ellipse().fill(Color.black.opacity(0.86)).frame(width: size * 0.11, height: size * 0.07)
                if effectiveMood == .happy || effectiveMood == .speaking {
                    Capsule().fill(Color.pink)
                        .frame(width: size * 0.09, height: size * (0.065 + 0.03 * abs(sin(t * 7.0))))
                } else {
                    PetSmileArc().stroke(Color.black.opacity(0.74), style: StrokeStyle(lineWidth: max(1.1, size * 0.032), lineCap: .round))
                        .frame(width: size * 0.14, height: size * 0.055)
                }
            }

        case .fangs:
            ZStack(alignment: .top) {
                PetSmileArc().stroke(Color.black.opacity(0.82), style: StrokeStyle(lineWidth: max(1.3, size * 0.036), lineCap: .round))
                    .frame(width: size * 0.18, height: size * 0.065)
                HStack(spacing: size * 0.08) {
                    PetTriangle().fill(.white).frame(width: size * 0.045, height: size * 0.055).rotationEffect(.degrees(180))
                    PetTriangle().fill(.white).frame(width: size * 0.045, height: size * 0.055).rotationEffect(.degrees(180))
                }
                .offset(y: size * 0.02)
            }

        case .cheeky:
            HStack(spacing: size * 0.07) {
                Ellipse().fill(Color.pink.opacity(0.55)).frame(width: size * 0.11, height: size * 0.06)
                PetSmileArc().stroke(Color.black.opacity(0.76), style: StrokeStyle(lineWidth: max(1.2, size * 0.035), lineCap: .round))
                    .frame(width: size * 0.13, height: size * 0.055)
                Ellipse().fill(Color.pink.opacity(0.55)).frame(width: size * 0.11, height: size * 0.06)
            }

        case .smile:
            if effectiveMood == .speaking {
                Capsule().fill(Color.black.opacity(0.78))
                    .frame(width: size * 0.12, height: size * (0.04 + 0.06 * abs(sin(t * 7.5))))
            } else if effectiveMood == .thinking || effectiveMood == .searching {
                Circle().fill(Color.black.opacity(0.68)).frame(width: size * 0.065, height: size * 0.065)
            } else {
                PetSmileArc().stroke(Color.black.opacity(0.74), style: StrokeStyle(lineWidth: max(1.2, size * 0.036), lineCap: .round))
                    .frame(width: size * 0.14, height: size * 0.06)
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
            case .kawaii, .glasses:
                ZStack(alignment: .topTrailing) {
                    Capsule().fill(Color.black.opacity(0.88)).frame(width: w, height: max(3, size * 0.14))
                    if size >= 22 {
                        Circle().fill(Color.white.opacity(0.95)).frame(width: max(1.5, w * 0.38), height: max(1.5, w * 0.38))
                            .offset(x: -w * 0.14, y: size * 0.025)
                    }
                }
            case .roundBright:
                ZStack {
                    Circle().fill(Color.white).frame(width: w * 1.42, height: w * 1.42)
                        .overlay(Circle().stroke(Color.black.opacity(0.55), lineWidth: max(0.6, size * 0.016)))
                    Circle().fill(Color.black.opacity(0.92)).frame(width: w * 0.88, height: w * 0.88)
                    if size >= 20 {
                        Circle().fill(Color.white).frame(width: max(1.4, w * 0.34), height: max(1.4, w * 0.34))
                            .offset(x: w * 0.22, y: -w * 0.20)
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

/// Set by the root view while the notch is suppressed (fullscreen app). Animated pets
/// render a static frame instead of running their timeline in that state.
private struct BuddyPetOverlayHiddenKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var buddyPetOverlayHidden: Bool {
        get { self[BuddyPetOverlayHiddenKey.self] }
        set { self[BuddyPetOverlayHiddenKey.self] = newValue }
    }
}

/// Plays an animated pet by rendering frames with ImageRenderer into a layer-backed NSView.
/// Clicks pass through to the SwiftUI view underneath, which owns the tap gesture.
private struct BuddyPetLayerAnimator: NSViewRepresentable {
    let side: CGFloat
    let paused: Bool
    let render: (Double) -> AnyView

    func makeNSView(context: Context) -> BuddyPetLayerView {
        let view = BuddyPetLayerView()
        view.configure(side: side, paused: paused, render: render)
        return view
    }

    func updateNSView(_ nsView: BuddyPetLayerView, context: Context) {
        nsView.configure(side: side, paused: paused, render: render)
    }

    static func dismantleNSView(_ nsView: BuddyPetLayerView, coordinator: ()) {
        nsView.stop()
    }
}

enum PetReaction: Equatable { case heart, spin, giggle, sparkle, dizzy }

/// Where the cursor is relative to the pet being drawn, for eyes that follow it.
/// Updated by the layer view right before each frame; main thread only.
@MainActor enum BuddyPetPointer {
    static var gaze = CGVector.zero
    static var lastMoveAt: Double = Date().timeIntervalSinceReferenceDate
    static var lastLocation = NSPoint.zero
}

final class BuddyPetLayerView: NSView {
    private var gaze = CGVector.zero
    private static let frameInterval: TimeInterval = 1.0 / 24.0
    private var side: CGFloat = 46
    private var paused = false
    private var render: ((Double) -> AnyView)?
    private var timer: Timer?
    private let renderer = ImageRenderer(content: AnyView(EmptyView()))

    private var lastImage: CGImage?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        // Never let AppKit redraw the backing layer (e.g. while the panel animates its size):
        // a redraw would replace the pet image with a blank frame and make it flicker.
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layer?.contentsGravity = .resizeAspect
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.contents = lastImage
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func configure(side: CGFloat, paused: Bool, render: @escaping (Double) -> AnyView) {
        self.side = side
        self.paused = paused
        self.render = render
        drawFrame()
        updateTimer()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        drawFrame()
        updateTimer()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        drawFrame()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func updateTimer() {
        let shouldRun = window != nil && !paused
        if shouldRun, timer == nil {
            // Tiny wing pets (24pt) look the same at 12 fps and cost half as much.
            let interval = side < 40 ? Self.frameInterval * 2 : Self.frameInterval
            let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            timer.tolerance = interval * 0.2
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else if !shouldRun {
            stop()
        }
    }

    private func tick() {
        guard let window, window.isVisible, window.occlusionState.contains(.visible), !isHiddenOrHasHiddenAncestor else { return }
        drawFrame()
    }

    private func drawFrame() {
        guard let render, let window else { return }
        let time = paused ? 0 : Date().timeIntervalSinceReferenceDate
        if !paused {
            let mouse = NSEvent.mouseLocation
            if mouse != BuddyPetPointer.lastLocation {
                BuddyPetPointer.lastLocation = mouse
                BuddyPetPointer.lastMoveAt = time
            }
            let center = window.convertToScreen(convert(bounds, to: nil))
            let dx = mouse.x - center.midX, dy = mouse.y - center.midY
            let dist = max(1, hypot(dx, dy))
            let reach = min(1, dist / 240)
            let target = CGVector(dx: dx / dist * reach, dy: dy / dist * reach)
            // Ease toward the target so the eyes glide instead of snapping.
            gaze = CGVector(dx: gaze.dx + (target.dx - gaze.dx) * 0.3, dy: gaze.dy + (target.dy - gaze.dy) * 0.3)
        }
        BuddyPetPointer.gaze = gaze
        renderer.content = AnyView(render(time).frame(width: side, height: side))
        renderer.proposedSize = ProposedViewSize(width: side, height: side)
        renderer.scale = window.backingScaleFactor
        guard let image = renderer.cgImage else { return }
        lastImage = image
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = image
        CATransaction.commit()
    }
}

private struct PetBodyAnyShape: Shape {
    let kind: CustomBodyShape
    init(_ kind: CustomBodyShape) { self.kind = kind }
    func path(in rect: CGRect) -> Path {
        switch kind {
        case .round: return Circle().path(in: rect)
        case .squircle: return RoundedRectangle(cornerRadius: min(rect.width, rect.height) * 0.33, style: .continuous).path(in: rect)
        case .oval: return Capsule().path(in: rect)
        case .long: return RoundedRectangle(cornerRadius: rect.width * 0.44, style: .continuous).path(in: rect)
        case .pear: return PetPearShape().path(in: rect)
        case .diamond: return PetDiamondShape().path(in: rect)
        case .cloud: return PetCloudShape().path(in: rect)
        case .hex: return PetHexShape().path(in: rect)
        }
    }
}

private struct PetPearShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height, x = rect.minX, y = rect.minY
        p.move(to: CGPoint(x: x + w * 0.50, y: y + h * 0.04))
        p.addCurve(
            to: CGPoint(x: x + w * 0.96, y: y + h * 0.66),
            control1: CGPoint(x: x + w * 0.80, y: y + h * 0.04),
            control2: CGPoint(x: x + w * 0.96, y: y + h * 0.34)
        )
        p.addCurve(
            to: CGPoint(x: x + w * 0.50, y: y + h * 0.97),
            control1: CGPoint(x: x + w * 0.96, y: y + h * 0.88),
            control2: CGPoint(x: x + w * 0.78, y: y + h * 0.97)
        )
        p.addCurve(
            to: CGPoint(x: x + w * 0.04, y: y + h * 0.66),
            control1: CGPoint(x: x + w * 0.22, y: y + h * 0.97),
            control2: CGPoint(x: x + w * 0.04, y: y + h * 0.88)
        )
        p.addCurve(
            to: CGPoint(x: x + w * 0.50, y: y + h * 0.04),
            control1: CGPoint(x: x + w * 0.04, y: y + h * 0.34),
            control2: CGPoint(x: x + w * 0.20, y: y + h * 0.04)
        )
        p.closeSubpath()
        return p
    }
}

private struct PetCrownShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height, x = rect.minX, y = rect.minY
        p.move(to: CGPoint(x: x + w * 0.08, y: y + h))
        p.addLine(to: CGPoint(x: x, y: y + h * 0.25))
        p.addLine(to: CGPoint(x: x + w * 0.28, y: y + h * 0.58))
        p.addLine(to: CGPoint(x: x + w * 0.50, y: y))
        p.addLine(to: CGPoint(x: x + w * 0.72, y: y + h * 0.58))
        p.addLine(to: CGPoint(x: x + w, y: y + h * 0.25))
        p.addLine(to: CGPoint(x: x + w * 0.92, y: y + h))
        p.closeSubpath()
        return p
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
