import SwiftUI

/// Ember, the pocket drake. Rig: body with swelling chest, turning/pitching head with horns, two bat wings
/// (angle + spread), a four-segment tail whose flame tracks its own tip, and fire effects (breath, sneeze, smoke rings).
/// Pose vector: 0 sx · 1 sy · 2 lift · 3 rot° · 4 head pitch° · 5 head turn · 6 wing spread · 7 wing angle° · 8 tail curl
/// · 9 flame size · 10 chest · 11 fire breath progress · 12 smoke · 13 mouth · 14 look · 15 eyes shut · 16 tail chase
fileprivate func emberKey(sx: CGFloat = 1, sy: CGFloat = 1, lift: CGFloat = 0, rot: CGFloat = 0, pitch: CGFloat = 0, turn: CGFloat = 0,
                          spread: CGFloat = 0.5, wing: CGFloat = 0, curl: CGFloat = 0.4, flame: CGFloat = 1, chest: CGFloat = 0,
                          fire: CGFloat = 0, smoke: CGFloat = 0, mouth: CGFloat = 0, look: CGFloat = 0, shut: CGFloat = 0, chase: CGFloat = 0) -> [CGFloat] {
    [sx, sy, lift, rot, pitch, turn, spread, wing, curl, flame, chest, fire, smoke, mouth, look, shut, chase]
}

extension DefaultBuddyArtwork {

    fileprivate func emberPose() -> [CGFloat] {
        let t = time
        let b = CGFloat(sin(t * 1.9))
        let base = emberKey(sx: 1 + b * 0.015, sy: 1 - b * 0.015, rot: 0, turn: CGFloat(sin(t * 0.6)) * 0.25, wing: CGFloat(sin(t * 1.6)) * 3, flame: 1 + CGFloat(sin(t * 7)) * 0.08, chest: b * 0.3)

        if expression == .sleep {
            // Curled up with wings wrapped, flame a tiny ember, slow breathing
            return emberKey(sx: 1.05, sy: 0.93 - b * 0.02, pitch: -7, spread: 0.1, wing: -10, curl: 0.9, flame: 0.4, chest: b * 0.5, shut: 1)
        }
        switch mood {
        case .happy:
            // Hover-flap: leaves the ground on strong wingbeats, flame blazing, head bobbing
            let flap = CGFloat(sin(t * 13))
            return emberKey(sx: 1, sy: 1 + flap * 0.02, lift: 5 + CGFloat(sin(t * 3)) * 1.5, pitch: CGFloat(sin(t * 3.2)) * 3, spread: 1.1, wing: flap * 26, curl: 0.3, flame: 1.5, mouth: 0.2)
        case .speaking:
            // Each syllable: head snaps back, mouth opens, a little ember puff
            let k = CGFloat(Rig.kick(t * 3.0, attack: 0.22))
            return emberKey(sy: 1 + k * 0.03, lift: k * 1.5, pitch: -k * 4, turn: CGFloat(sin(t * 1.1)) * 0.3, spread: 0.6 + k * 0.3, wing: k * 10, flame: 1 + k * 0.6, fire: k * 0.01, mouth: 0.3 + k * 0.7)
        case .thinking:
            // Smoke rings from the nostrils, head cocked, wings half-folded, tail curled thoughtfully
            return emberKey(rot: 0, pitch: 4, turn: 0.5, spread: 0.3, wing: CGFloat(sin(t * 1.2)) * 2, curl: 0.75, flame: 0.8, smoke: 1, look: 0.6)
        case .searching:
            // Predator scan: head low, snapping side to side, wings half-spread, flame flickering fast
            let turn = Rig.loop([[-1], [-1], [1], [1]], t / 3.0, snap: true)[0]
            return emberKey(sx: 1.03, sy: 0.96, pitch: -6, turn: turn, spread: 0.75, wing: CGFloat(sin(t * 3)) * 4, curl: 0.2, flame: 1 + CGFloat(sin(t * 20)) * 0.2, smoke: 0.4, look: turn)
        case .listening:
            // Head thrust forward, wings flared, flame standing tall
            return emberKey(sy: 1.03, pitch: -4, spread: 0.85, wing: 4 + CGFloat(sin(t * 2.5)) * 2, flame: 1.25, look: 0.2)
        default:
            break
        }

        let c = t.truncatingRemainder(dividingBy: 26.0)
        guard let slot = Rig.slot(c, [(2, 3.4), (7, 3.4), (12, 3.4), (16.5, 2.4), (20.5, 3.4)]) else { return base }
        let p = slot.p
        let w = Rig.env(p, 0.1, 0.12)
        var clip = base
        switch slot.index {
        case 0:
            // Fire breath: inhale (head back, chest swells, wings open), then a blast
            let inhale = Rig.ease(p / 0.34) * (1 - Rig.ease((p - 0.36) / 0.06))
            let blast = Rig.pulse((p - 0.38) / 0.45)
            clip = emberKey(sx: 1 + CGFloat(inhale) * 0.05, sy: 1 + CGFloat(inhale) * 0.04 - CGFloat(blast) * 0.03, pitch: CGFloat(inhale) * 9 - CGFloat(blast) * 5, spread: 0.5 + CGFloat(inhale) * 0.5, wing: CGFloat(inhale) * 12, flame: 1 + CGFloat(blast) * 0.8, chest: CGFloat(inhale) * 2, fire: p > 0.38 ? CGFloat((p - 0.38) / 0.62) + 0.001 : 0, smoke: p > 0.7 ? 1 : 0, mouth: CGFloat(blast))
        case 1:
            // Tail play: the tail swings round to the front; he cross-eyes at the flame and pounces
            let e = CGFloat(Rig.env(p, 0.25, 0.2))
            clip = emberKey(sx: 1.02, sy: 0.98, pitch: -4 * e, turn: 0.8 * e, spread: 0.7, wing: CGFloat(sin(t * 6)) * 5 * e, curl: 0.3, flame: 1.3, look: 1, chase: e)
        case 2:
            // Wing stretch + yawn: wings spread wide, chest out, one big flap, fold with rebound
            let e = CGFloat(Rig.env(p, 0.3, 0.25))
            let flap = CGFloat(Rig.spring(p - 0.55, decay: 4, freq: 16)) * 20
            clip = emberKey(sy: 1 + 0.05 * e, pitch: 7 * e, spread: 0.5 + 0.75 * e, wing: 10 * e + flap, flame: 1.1, chest: 2 * e, mouth: CGFloat(Rig.pulse((p - 0.15) / 0.5)), shut: 0.85 * e)
        case 3:
            // Sneeze: scrunch, then pop with a spark burst and a flame spike
            let wind = CGFloat(Rig.ease(p / 0.45)) * (1 - CGFloat(Rig.ease((p - 0.45) / 0.05)))
            let pop = CGFloat(Rig.spring((p - 0.5) * 2.5, decay: 5, freq: 20))
            clip = emberKey(sx: 1 + wind * 0.04, sy: 1 - wind * 0.05 + pop * 0.08, lift: pop * 2, pitch: wind * 10 - (p > 0.5 ? 7 * (1 - (p - 0.5) * 2) : 0), spread: 0.7, wing: pop * 16, flame: 1 + (p > 0.5 ? 1.0 - (p - 0.5) : 0), fire: p > 0.5 ? CGFloat(p - 0.5) * 1.2 + 0.001 : 0, mouth: 0.2, shut: wind > 0.3 || p > 0.48 && p < 0.6 ? 1 : 0)
        default:
            // Hover hop: two strong flaps lift him off the ground, then he settles
            let air = CGFloat(Rig.pulse(p))
            clip = emberKey(sy: 1 + air * 0.04, lift: air * 7, spread: 1.0, wing: CGFloat(sin(p * .pi * 2 * 4)) * 24, flame: 1.3, mouth: 0.1)
        }
        return Rig.mix(base, clip, w)
    }

    var emberPocketDrake: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            let ink = Color(red: 0.14, green: 0.06, blue: 0.08)
            let belly = Color(red: 1.0, green: 0.86, blue: 0.6)
            let flameOuter = Color(red: 1.0, green: 0.46, blue: 0.12)
            let flameInner = Color(red: 1.0, green: 0.85, blue: 0.3)
            let amber = Color(red: 1.0, green: 0.74, blue: 0.2)

            let pose = emberPose()
            let sx = pose[0], sy = pose[1], lift = pose[2], rot = Double(pose[3])
            let pitch = Double(pose[4]), turn = pose[5], spread = pose[6], wingA = Double(pose[7])
            let curl = Double(pose[8]), flameS = pose[9], chest = pose[10], fireP = pose[11], smoke = pose[12]
            let mouthOpen = pose[13], look = pose[14], shut = pose[15], chase = Double(pose[16])

            let shW: CGFloat = 52 - lift * 1.3
            context.fill(Path(ellipseIn: CGRect(x: 50 - shW / 2, y: 86, width: shW, height: 7)), with: .color(.black.opacity(0.34 - Double(lift) * 0.012)))

            // Tail chain; its flame follows the tip
            let tailPts = Rig.chain(from: CGPoint(x: 66, y: 80), angle: 0.35, lengths: [10, 10, 9, 8]) { i in
                -(curl + chase * 0.55 * Double(i + 1) / 2.0) + sin(time * 2.1 - Double(i) * 0.7) * 0.16
            }
            let drawTail: (inout GraphicsContext) -> Void = { c in
                c.stroke(Rig.smooth(tailPts), with: .color(color.opacity(0.92)), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                guard let tip = tailPts.last else { return }
                let fl = flameS * (1.0 + 0.18 * CGFloat(sin(time * 13)))
                for (scale, col) in [(1.0, flameOuter), (0.55, flameInner)] as [(CGFloat, Color)] {
                    var flame = Path()
                    flame.move(to: CGPoint(x: tip.x - 5 * scale, y: tip.y + 2))
                    flame.addQuadCurve(to: CGPoint(x: tip.x + CGFloat(sin(time * 9)) * 1.5 * scale, y: tip.y - 17 * fl * scale), control: CGPoint(x: tip.x - 8 * scale, y: tip.y - 7 * scale))
                    flame.addQuadCurve(to: CGPoint(x: tip.x + 5 * scale, y: tip.y + 2), control: CGPoint(x: tip.x + 9 * scale, y: tip.y - 6 * scale))
                    flame.closeSubpath()
                    c.fill(flame, with: .color(col))
                }
            }

            context.drawLayer { g in
                g.translateBy(x: 0, y: -lift)
                g.translateBy(x: 50, y: 88)
                g.rotate(by: .degrees(rot))
                g.scaleBy(x: sx, y: sy)
                g.translateBy(x: -50, y: -88)

                if chase < 0.4 { drawTail(&g) }

                // Wings behind the body: spread scales their reach, angle flaps them from the shoulder
                for side in [-1.0, 1.0] as [CGFloat] {
                    g.drawLayer { w in
                        w.translateBy(x: 50 + side * 17, y: 66)
                        w.rotate(by: .degrees(Double(side) * (wingA * 0.9 - 6 - Double(spread - 0.5) * 22)))
                        let r = 0.7 + spread * 0.5
                        let tipA = CGPoint(x: side * 31 * r, y: -10 * r)
                        let tipB = CGPoint(x: side * 29 * r, y: 4 * r)
                        let tipC = CGPoint(x: side * 19 * r, y: 11 * r)
                        var wing = Path()
                        wing.move(to: .zero)
                        wing.addQuadCurve(to: tipA, control: CGPoint(x: side * 14 * r, y: -20 * r))
                        wing.addQuadCurve(to: tipB, control: CGPoint(x: side * 25 * r, y: -2 * r))
                        wing.addQuadCurve(to: tipC, control: CGPoint(x: side * 24 * r, y: 11 * r))
                        wing.addQuadCurve(to: CGPoint(x: side * 9 * r, y: 12 * r), control: CGPoint(x: side * 14 * r, y: 14 * r))
                        wing.addQuadCurve(to: .zero, control: CGPoint(x: side * 3, y: 8))
                        w.fill(wing, with: .linearGradient(Gradient(colors: [color.opacity(0.78), color.opacity(0.5)]), startPoint: .zero, endPoint: tipA))
                        for end in [tipA, tipB, tipC] {
                            w.stroke(Path { q in q.move(to: .zero); q.addLine(to: end) }, with: .color(.black.opacity(0.22)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                        }
                        w.stroke(wing, with: .color(.white.opacity(0.22)), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
                    }
                }

                // Body and belly plates; the chest swells with breath
                g.fill(Path(ellipseIn: CGRect(x: 28 - chest, y: 50, width: 44 + chest * 2, height: 38)),
                       with: .linearGradient(Gradient(colors: [color, color.opacity(0.74)]), startPoint: CGPoint(x: 36, y: 50), endPoint: CGPoint(x: 64, y: 88)))
                g.fill(Path(ellipseIn: CGRect(x: 38 - chest * 0.8, y: 58, width: 24 + chest * 1.6, height: 28)), with: .color(belly.opacity(0.85)))
                for y in [66.0, 72.0, 78.0] as [CGFloat] {
                    g.stroke(Path { p in p.move(to: CGPoint(x: 41, y: y)); p.addQuadCurve(to: CGPoint(x: 59, y: y), control: CGPoint(x: 50, y: y + 3)) },
                             with: .color(Color(red: 0.8, green: 0.5, blue: 0.2).opacity(0.4)), lineWidth: 1.1)
                }
                let spineX: [CGFloat] = [44, 50, 56]
                let spineTop: [CGFloat] = [46, 44, 46]
                for i in 0..<3 {
                    var sp = Path()
                    sp.move(to: CGPoint(x: spineX[i] - 2.4, y: 52)); sp.addLine(to: CGPoint(x: spineX[i], y: spineTop[i])); sp.addLine(to: CGPoint(x: spineX[i] + 2.4, y: 52)); sp.closeSubpath()
                    g.fill(sp, with: .color(flameOuter.opacity(0.9)))
                }
                for fx in [32.0, 55.0] as [CGFloat] {
                    g.fill(Path(ellipseIn: CGRect(x: fx, y: 82, width: 13, height: 8)), with: .color(color))
                    for k in 0..<3 { g.fill(Path(ellipseIn: CGRect(x: fx + 1.5 + CGFloat(k) * 4, y: 87, width: 3, height: 3.4)), with: .color(belly)) }
                }

                if chase >= 0.4 { drawTail(&g) }

                // Head: pitches back or forward, turns side to side (features slide for a pseudo-3D turn)
                g.drawLayer { h in
                    h.translateBy(x: 50, y: 56)
                    h.rotate(by: .degrees(pitch * 0.5 + Double(turn) * 5))
                    h.translateBy(x: -50, y: -56 + CGFloat(pitch) * -0.25)

                    let slide = turn * 5
                    for side in [-1.0, 1.0] as [CGFloat] {
                        var horn = Path()
                        horn.move(to: CGPoint(x: 50 + side * 10 + slide * 0.4, y: 24))
                        horn.addQuadCurve(to: CGPoint(x: 50 + side * 22 + slide * 0.5, y: 7), control: CGPoint(x: 50 + side * 22 + slide * 0.5, y: 19))
                        horn.addQuadCurve(to: CGPoint(x: 50 + side * 19 + slide * 0.4, y: 27), control: CGPoint(x: 50 + side * 15 + slide * 0.5, y: 14))
                        horn.closeSubpath()
                        h.fill(horn, with: .color(belly))
                        h.stroke(horn, with: .color(Color(red: 0.8, green: 0.5, blue: 0.2).opacity(0.6)), lineWidth: 1)
                    }
                    let head = Path(ellipseIn: CGRect(x: 23, y: 21, width: 54, height: 42))
                    h.fill(head, with: .linearGradient(Gradient(colors: [color, color.opacity(0.84)]), startPoint: CGPoint(x: 34, y: 21), endPoint: CGPoint(x: 66, y: 63)))
                    h.stroke(head, with: .color(.white.opacity(0.14)), lineWidth: 1)
                    for (cx, cy) in [(30.0, 52.0), (70.0, 52.0)] as [(CGFloat, CGFloat)] {
                        h.fill(Path(ellipseIn: CGRect(x: cx - 4 + slide * 0.5, y: cy - 2.5, width: 8, height: 5)), with: .color(flameOuter.opacity(0.45)))
                    }
                    h.fill(Path(ellipseIn: CGRect(x: 35 + slide, y: 44, width: 30, height: 18)), with: .color(belly.opacity(0.88)))
                    for nx in [43.0, 54.5] as [CGFloat] {
                        h.fill(Path(ellipseIn: CGRect(x: nx + slide, y: 48, width: 2.4, height: 2.8)), with: .color(ink.opacity(0.7)))
                    }

                    // Eyes with cross-eyed tail watching, eyelids for stretch/sneeze
                    var gz = gaze
                    gz.dx = look != 0 ? look : gaze.dx
                    let eyeExpr: PetExpression = shut > 0.5 && expression == .normal ? .sleep : expression
                    let eyeArt = DefaultBuddyArtwork(kind: kind, color: color, mood: mood, blinking: blinking, time: time, gaze: gz, expression: eyeExpr)
                    eyeArt.critterEye(&h, x: 37 + slide * 0.8, y: 38, r: 6.2, index: 0, ink: ink, iris: amber)
                    eyeArt.critterEye(&h, x: 63 + slide * 0.8, y: 38, r: 6.2, index: 1, ink: ink, iris: amber)

                    // Mouth: opens with a glowing throat
                    if mouthOpen > 0.05 {
                        h.fill(Path(ellipseIn: CGRect(x: 44 + slide, y: 55, width: 12, height: 3 + mouthOpen * 7)), with: .color(ink.opacity(0.88)))
                        h.fill(Path(ellipseIn: CGRect(x: 46.5 + slide, y: 56.5 + mouthOpen * 3, width: 7, height: 2.6 + mouthOpen * 2.4)), with: .color(flameOuter.opacity(0.4 + Double(mouthOpen) * 0.5)))
                    } else {
                        h.stroke(Path { p in
                            p.move(to: CGPoint(x: 44 + slide, y: 56)); p.addQuadCurve(to: CGPoint(x: 56 + slide, y: 56), control: CGPoint(x: 50 + slide, y: mood == .happy ? 62 : 59))
                        }, with: .color(ink.opacity(0.78)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                    }

                    // Smoke rings drifting up from the nostrils
                    if smoke > 0.1 {
                        for i in 0..<2 {
                            let u = Rig.fract(time * 0.55 + Double(i) * 0.5)
                            let r = 2 + CGFloat(u) * 6
                            h.stroke(Path(ellipseIn: CGRect(x: 50 + slide - r, y: 46 - CGFloat(u) * 24 - r * 0.6, width: r * 2, height: r * 1.2)),
                                     with: .color(.white.opacity(0.55 * (1 - u))), lineWidth: 1.6)
                        }
                    }
                }

                // Fire breath / sneeze: a fireball blooming from the snout, streaming embers
                if fireP > 0 {
                    let u = Double(min(1, fireP))
                    let rad = 6 + 26 * CGFloat(Rig.ease(u))
                    let alpha = 1 - Rig.ease((u - 0.5) / 0.5)
                    g.fill(Path(ellipseIn: CGRect(x: 50 - rad, y: 52 - rad * 0.8, width: rad * 2, height: rad * 1.6)),
                           with: .radialGradient(Gradient(colors: [flameInner.opacity(0.95 * alpha), flameOuter.opacity(0.7 * alpha), flameOuter.opacity(0)]), center: CGPoint(x: 50, y: 52), startRadius: 0, endRadius: rad))
                    for i in 0..<8 {
                        let ang = Double(i) / 8.0 * .pi * 2 + 0.3
                        let d = CGFloat(u) * (14 + CGFloat(byteRndPublic(i)) * 18)
                        g.fill(Path(ellipseIn: CGRect(x: 50 + CGFloat(cos(ang)) * d - 1.4, y: 52 + CGFloat(sin(ang)) * d * 0.8 - 1.4 - CGFloat(u) * 6, width: 2.8, height: 2.8)),
                               with: .color(flameInner.opacity(alpha)))
                    }
                }
                // Ambient embers rising when excited
                if mood == .happy || mood == .thinking || mood == .speaking {
                    for i in 0..<4 {
                        let ph = (time * 0.7 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1.0)
                        let sx2 = 38 + CGFloat(i) * 8 + CGFloat(sin(ph * 6 + Double(i))) * 3
                        g.fill(Path(ellipseIn: CGRect(x: sx2 - 1.3, y: 30 - CGFloat(ph) * 24 - 1.3, width: 2.6, height: 2.6)), with: .color(flameInner.opacity(sin(ph * .pi))))
                    }
                }
            }
        }
    }
}

/// Deterministic 0…1 hash used for particle scatter.
fileprivate func byteRndPublic(_ i: Int) -> Double {
    let v = sin(Double(i) * 12.9898 + 4.1414) * 43758.5453
    return v - floor(v)
}
