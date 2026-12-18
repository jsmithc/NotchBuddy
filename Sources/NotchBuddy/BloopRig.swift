import SwiftUI

/// Bloop, the plankton jelly. Rig: a bell that contracts and jets (fast squeeze, slow glide), five tentacle chains
/// and two oral arms that trail behind the body's real velocity, a probing feeler, orbiting motes and a bubble emitter.
/// Pose vector: 0 contraction · 1 body y · 2 body x · 3 tilt° · 4 flare · 5 curl · 6 probe · 7 glow wave · 8 look
/// · 9 inflate · 10 bubble progress (0 = none) · 11 shy · 12 sound rings
fileprivate func bloopKey(k: CGFloat = 0, y: CGFloat = 0, x: CGFloat = 0, tilt: CGFloat = 0, flare: CGFloat = 0, curl: CGFloat = 0,
                          probe: CGFloat = 0, glow: CGFloat = 0, look: CGFloat = 0, inflate: CGFloat = 0, bubble: CGFloat = 0,
                          shy: CGFloat = 0, rings: CGFloat = 0) -> [CGFloat] {
    [k, y, x, tilt, flare, curl, probe, glow, look, inflate, bubble, shy, rings]
}

extension DefaultBuddyArtwork {

    /// Jet propulsion: contraction on the first slice of each period, a quick rise and a slow sink.
    fileprivate func bloopJet(_ t: Double, period: Double, amp: CGFloat) -> (k: CGFloat, y: CGFloat) {
        let f = Rig.fract(t / period)
        let k = CGFloat(Rig.kick(f, attack: 0.18))
        let rise = Rig.ease(f / 0.3)
        let sink = Rig.ease((f - 0.3) / 0.7)
        return (k, -amp * CGFloat(rise - sink))
    }

    fileprivate func bloopPose(_ t: Double) -> [CGFloat] {
        if expression == .sleep {
            // Drifting low and dim, bell barely breathing
            let j = bloopJet(t, period: 5.5, amp: 1.5)
            return bloopKey(k: j.k * 0.25, y: 6 + j.y, tilt: 5, flare: -0.2, curl: 0.3, shy: 1)
        }
        switch mood {
        case .happy:
            // Loop-the-loop: swims a looping path, jetting hard, tentacles streaming and flashing
            let j = bloopJet(t, period: 0.55, amp: 3)
            let a = t * 2.4
            return bloopKey(k: j.k, y: CGFloat(-sin(a)) * 9 + j.y, x: CGFloat(cos(a)) * 11, tilt: CGFloat(cos(a)) * 14, flare: 0.5, glow: 1, inflate: 2)
        case .speaking:
            let j = bloopJet(t, period: 0.3, amp: 1.2)
            let bubble: CGFloat = Rig.fract(t / 1.1) < 0.9 ? CGFloat(Rig.fract(t / 1.1) / 0.9) + 0.001 : 0
            return bloopKey(k: j.k * 0.8, y: j.y, tilt: CGFloat(sin(t * 3.4)) * 2, flare: 0.2, bubble: bubble * 0.8)
        case .thinking:
            // Hovers nearly still, tentacles curling into question-mark spirals, slow pulse
            let j = bloopJet(t, period: 3.6, amp: 2)
            return bloopKey(k: j.k * 0.5, y: j.y, tilt: 6 + CGFloat(sin(t * 0.8)) * 2, flare: -0.3, curl: 1.0, glow: 0.2, look: 0.5)
        case .searching:
            // Quick shallow pulses, two feelers sweeping out alternately, beads flashing in sequence
            let j = bloopJet(t, period: 1.1, amp: 2.5)
            let sweep = CGFloat(Rig.ease(abs(sin(t * 1.8))))
            return bloopKey(k: j.k, y: j.y, x: CGFloat(sin(t * 1.4)) * 5, tilt: CGFloat(sin(t * 1.4)) * 6, flare: 0.3, probe: sweep, glow: 0.8, look: CGFloat(Rig.loop([[-1], [-1], [1], [1]], t / 2.6, snap: true)[0]))
        case .listening:
            // Bell swells to catch sound, rings contracting inward, arms spread wide
            let j = bloopJet(t, period: 3.0, amp: 1.5)
            return bloopKey(k: j.k * 0.4, y: j.y - 3, tilt: -5, flare: 0.9, glow: 0.4, inflate: 5, rings: 1)
        default:
            break
        }

        // Idle: jets gently, with five set-pieces on a 22 s loop
        let j = bloopJet(t, period: 2.6, amp: 5)
        let base = bloopKey(k: j.k, y: j.y, tilt: CGFloat(sin(t * 0.7)) * 2, flare: 0.1)
        let c = t.truncatingRemainder(dividingBy: 22.0)
        guard let slot = Rig.slot(c, [(2, 3.2), (6.5, 3.4), (11, 3.0), (15.5, 3.6), (19.5, 2.4)]) else { return base }
        let p = slot.p
        let w = Rig.env(p, 0.12, 0.14)
        var clip = base
        switch slot.index {
        case 0:
            // Barrel roll: a full spin with the tentacles flung outward
            let spin = Rig.ease(p) * 360
            clip = bloopKey(k: CGFloat(Rig.kick(p * 3, attack: 0.2)), y: -3 * CGFloat(Rig.pulse(p)), tilt: CGFloat(spin), flare: 1.2 * CGFloat(Rig.pulse(p)) + 0.1)
        case 1:
            // Shy hug: wraps its tentacles around itself and looks away
            let e = CGFloat(Rig.env(p, 0.25, 0.25))
            clip = bloopKey(k: 0, y: 3 * e, tilt: -4 * e, flare: -0.5 * e, curl: 1.3 * e, look: -1, shy: e)
        case 2:
            // Blow a bubble: bell puffs up as it grows, then lets it float off
            clip = bloopKey(k: 0.2, y: -1, flare: 0.1, inflate: 4 * CGFloat(Rig.pulse(p * 0.8)), bubble: CGFloat(p) + 0.001)
        case 3:
            // Light show: a wave of glow runs down every tentacle, eyes closed with bliss
            let e = CGFloat(Rig.env(p, 0.2, 0.2))
            clip = bloopKey(k: j.k * 0.5, y: j.y, flare: 0.4 * e, glow: e, shy: e * 0.8)
        default:
            // Hello wave with one tentacle
            let e = CGFloat(Rig.env(p, 0.2, 0.25))
            clip = bloopKey(k: j.k * 0.4, y: j.y * 0.5, tilt: -5 * e, probe: e, look: 1)
        }
        var out = Rig.mix(base, clip, w)
        if slot.index == 0 { out[3] = clip[3] }   // a full spin must not be blended back down
        return out
    }

    var bloopPlanktonJelly: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            let ink = Color(red: 0.07, green: 0.08, blue: 0.18)
            let glowC = Color(red: 0.72, green: 1.0, blue: 0.95)

            let pose = bloopPose(time)
            let prev = bloopPose(time - 0.07)
            let k = pose[0]
            let bodyX = pose[2], bodyY = pose[1]
            let vx = (pose[2] - prev[2]) / 0.07, vy = (pose[1] - prev[1]) / 0.07
            let tilt = Double(pose[3]), flare = Double(pose[4]), curl = Double(pose[5]), probe = Double(pose[6])
            let glowAmt = pose[7], look = pose[8], inflate = pose[9], bubbleP = pose[10], shy = pose[11], rings = pose[12]

            // Contraction narrows and lengthens the bell; inflating widens it
            let bellW: CGFloat = 60 - k * 11 + inflate
            let bellH: CGFloat = 46 + k * 4 - inflate * 0.3
            let bellLeft = 50 - bellW / 2
            let bellTop: CGFloat = 17 - k * 1.5
            let bellBottom = bellTop + bellH

            // Sea-floor-less drop shadow: a faint glow beneath
            context.fill(Path(ellipseIn: CGRect(x: 30 + bodyX * 0.4, y: 91, width: 40, height: 4)), with: .color(color.opacity(0.14)))

            context.drawLayer { g in
                g.translateBy(x: bodyX, y: bodyY)
                g.translateBy(x: 50, y: 42)
                g.rotate(by: .degrees(tilt))
                g.translateBy(x: -50, y: -42)

                // Halo
                g.fill(Path(ellipseIn: CGRect(x: 6, y: bellTop - 8, width: 88, height: bellH + 34)),
                       with: .radialGradient(Gradient(colors: [color.opacity(0.22 + Double(glowAmt) * 0.2), color.opacity(0)]), center: CGPoint(x: 50, y: bellTop + 22), startRadius: 4, endRadius: 48))

                // Sound rings contracting toward the bell while listening
                if rings > 0.1 {
                    for i in 0..<3 {
                        let ph = CGFloat(1 - Rig.fract(time * 0.8 + Double(i) / 3.0))
                        g.stroke(Path(ellipseIn: CGRect(x: 50 - 18 - 28 * ph, y: bellTop + 20 - 18 - 20 * ph, width: 36 + 56 * ph, height: 36 + 40 * ph)),
                                 with: .color(.white.opacity(0.35 * (1 - ph))), lineWidth: 1.2)
                    }
                }

                // Oral arms: thick, slow, trailing the motion
                let lagX = -max(-12, min(12, vx)) * 0.35
                let lagY = max(-10, min(10, vy)) * -0.25
                for i in 0..<2 {
                    let bx: CGFloat = 43 + CGFloat(i) * 14
                    let pts = Rig.chain(from: CGPoint(x: bx, y: bellBottom - 4), angle: .pi / 2, lengths: [9, 9, 8]) { seg in
                        sin(time * 2.0 - Double(i) * 1.3 - Double(seg) * 0.9) * 0.26 + curl * (i == 0 ? 0.35 : -0.35) * 0.6 + Double(lagX) * 0.025
                    }
                    g.stroke(Rig.smooth(pts), with: .color(color.opacity(0.5)), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                }

                // Tentacles with bead tips; the right-most doubles as the probing feeler
                for i in 0..<5 {
                    let baseX = bellLeft + 8 + CGFloat(i) * ((bellW - 16) / 4.0)
                    let isFeeler = i == 4 || (mood == .searching && i == 0)
                    let side: Double = i < 2 ? 1 : (i > 2 ? -1 : 0)
                    let pr = isFeeler ? probe : 0
                    let a0 = Double.pi / 2 + Double(i - 2) * 0.16 * (flare + 0.3) * (i == 4 && probe > 0 ? 0 : 1)
                    let startAngle = a0 + (isFeeler ? -pr * (i == 4 ? 1.55 : -1.55) : 0)
                    let waveBoost = isFeeler ? sin(time * 11) * 0.35 * pr : 0
                    let pts = Rig.chain(from: CGPoint(x: baseX, y: bellBottom - 3), angle: startAngle, lengths: [10, 10, 9, 7]) { seg in
                        sin(time * 3.2 - Double(i) * 0.85 - Double(seg) * 0.9) * 0.32 * (1 - pr * 0.8)
                            + side * curl * 0.46 * Double(seg + 1) / 2.0
                            + Double(lagX) * 0.02 + waveBoost
                    }
                    g.stroke(Rig.smooth(pts), with: .color(color.opacity(0.72)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                    if let tip = pts.last {
                        // Glow wave runs tentacle to tentacle, then tip to base
                        let wave = glowAmt > 0.05 ? max(0, sin((time * 2.4 - Double(i) * 0.5) * .pi * 2)) * Double(glowAmt) : 0
                        let bead = min(1, 0.5 + 0.35 * sin(time * 3 + Double(i)) + wave * 0.6)
                        let r: CGFloat = 2.6 + CGFloat(wave) * 1.4
                        g.fill(Path(ellipseIn: CGRect(x: tip.x - r * 2.2, y: tip.y - r * 2.2, width: r * 4.4, height: r * 4.4)), with: .color(glowC.opacity(wave * 0.25)))
                        g.fill(Path(ellipseIn: CGRect(x: tip.x - r, y: tip.y - r, width: r * 2, height: r * 2)), with: .color(glowC.opacity(bead)))
                    }
                }

                // Dome with a scalloped rim that ripples
                var dome = Path()
                dome.move(to: CGPoint(x: bellLeft, y: bellBottom))
                dome.addCurve(to: CGPoint(x: bellLeft + bellW, y: bellBottom), control1: CGPoint(x: bellLeft - 3, y: bellTop - 11), control2: CGPoint(x: bellLeft + bellW + 3, y: bellTop - 11))
                for seg in stride(from: 4, through: 1, by: -1) {
                    let x1 = bellLeft + CGFloat(seg) * (bellW / 5.0)
                    let x0 = bellLeft + CGFloat(seg - 1) * (bellW / 5.0)
                    let dip = CGFloat(sin(time * 3.5 + Double(seg) * 1.2)) * (2.6 - k * 1.8)
                    dome.addQuadCurve(to: CGPoint(x: x0, y: bellBottom), control: CGPoint(x: (x0 + x1) / 2, y: bellBottom + 6 - k * 3 + dip))
                }
                dome.closeSubpath()
                g.fill(dome, with: .radialGradient(Gradient(colors: [.white.opacity(0.8), color, color.opacity(0.58)]), center: CGPoint(x: 42, y: bellTop + 12), startRadius: 3, endRadius: 46))
                g.stroke(dome, with: .color(.white.opacity(0.32)), lineWidth: 1.2)
                for kk in 1...3 {
                    let fx = bellLeft + bellW * CGFloat(kk) / 4.0
                    let lit = glowAmt > 0.05 ? max(0, sin((time * 2.4 - Double(kk) * 0.4) * .pi * 2)) * Double(glowAmt) : 0
                    g.stroke(Path { p in
                        p.move(to: CGPoint(x: 50 + (fx - 50) * 0.35, y: bellTop + 4))
                        p.addQuadCurve(to: CGPoint(x: fx, y: bellBottom - 2), control: CGPoint(x: 50 + (fx - 50) * 0.9, y: bellTop + bellH * 0.35))
                    }, with: .color(glowC.opacity(0.12 + lit * 0.6)), lineWidth: 1.2 + lit * 1.0)
                }
                g.fill(Path(ellipseIn: CGRect(x: bellLeft + 9, y: bellTop + 5, width: 14, height: 6)), with: .color(.white.opacity(0.5)))

                // Orbiting motes inside (faster when thinking)
                let corePulse = 0.55 + 0.35 * CGFloat(sin(time * 3.0))
                g.fill(Path(ellipseIn: CGRect(x: 36, y: bellTop + 10, width: 28, height: 16)), with: .color(glowC.opacity(0.22 * Double(corePulse))))
                let moteSpeed = mood == .thinking ? 2.2 : 1.0
                for i in 0..<4 {
                    let a = time * (0.9 + Double(i) * 0.2) * moteSpeed + Double(i) * 1.7
                    let mx = 50 + CGFloat(cos(a)) * (14 + CGFloat(i) * 2)
                    let my = bellTop + 20 + CGFloat(sin(a)) * 6
                    g.fill(Path(ellipseIn: CGRect(x: mx - 1.4, y: my - 1.4, width: 2.8, height: 2.8)), with: .color(glowC.opacity(0.9)))
                }

                // Bubble emitter: grows at the mouth, detaches and floats up
                if bubbleP > 0 {
                    let growP = min(1, Double(bubbleP) / 0.6)
                    let floatP = max(0, (Double(bubbleP) - 0.6) / 0.4)
                    let r = 2 + 9 * CGFloat(Rig.ease(growP))
                    let by = bellTop + 38 - CGFloat(floatP) * 34
                    let bx = 50 + CGFloat(sin(floatP * 5)) * 3
                    g.fill(Path(ellipseIn: CGRect(x: bx - r, y: by - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.14)))
                    g.stroke(Path(ellipseIn: CGRect(x: bx - r, y: by - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.7 * (1 - floatP * 0.6))), lineWidth: 1.1)
                    g.fill(Path(ellipseIn: CGRect(x: bx - r * 0.5, y: by - r * 0.6, width: r * 0.5, height: r * 0.35)), with: .color(.white.opacity(0.6)))
                }
                // Ambient bubbles while chatty or happy
                if mood == .speaking || mood == .happy {
                    for i in 0..<3 {
                        let ph = (time * 0.6 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                        let bx = 28 + CGFloat(i) * 22 + CGFloat(sin(ph * 7)) * 2
                        g.stroke(Path(ellipseIn: CGRect(x: bx, y: 24 - CGFloat(ph) * 20, width: 4, height: 4)), with: .color(.white.opacity(0.7 * sin(ph * .pi))), lineWidth: 1)
                    }
                }

                // Face; shy blushes and shuts its eyes
                if shy > 0.3 {
                    g.fill(Path(ellipseIn: CGRect(x: 30, y: bellTop + 28, width: 9, height: 5)), with: .color(Color(red: 1, green: 0.5, blue: 0.65).opacity(0.5)))
                    g.fill(Path(ellipseIn: CGRect(x: 61, y: bellTop + 28, width: 9, height: 5)), with: .color(Color(red: 1, green: 0.5, blue: 0.65).opacity(0.5)))
                }
                var gz = gaze
                gz.dx = look != 0 ? look : gaze.dx
                let shut = shy > 0.6
                let face = DefaultBuddyArtwork(kind: kind, color: color, mood: mood, blinking: blinking, time: time, gaze: gz,
                                               expression: shut && expression == .normal ? .sleep : expression)
                face.drawSleekCompanionFace(in: &g, cx: 50, eyeY: bellTop + 25, mouthY: bellTop + 36, ink: ink)
            }
        }
    }
}
