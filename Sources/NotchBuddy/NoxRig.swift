import SwiftUI

/// Nox, the moon owl. Rig: egg body with chest puff and feather ruffle, a head that truly swivels (the face slides,
/// foreshortens and eventually gives way to the back of the head), independent wings, twitching ear tufts, heavy eyelids,
/// beak jaw and sound rings for hoots.
/// Pose vector: 0 sx · 1 sy · 2 lift · 3 body rot° · 4 head turn (±2 = looking behind) · 5 head tilt° · 6 wingL · 7 wingR
/// · 8 fluff · 9 chest puff · 10 beak · 11 eyelid · 12 head drop · 13 tuft perk · 14 eye size L · 15 eye size R · 16 hoot rings · 17 dx · 18 look
fileprivate func noxKey(sx: CGFloat = 1, sy: CGFloat = 1, lift: CGFloat = 0, rot: CGFloat = 0, turn: CGFloat = 0, tilt: CGFloat = 0,
                        wingL: CGFloat = 0, wingR: CGFloat = 0, fluff: CGFloat = 0, puff: CGFloat = 0, beak: CGFloat = 0, lid: CGFloat = 0.18,
                        drop: CGFloat = 0, tuft: CGFloat = 0, eyeL: CGFloat = 8, eyeR: CGFloat = 8, rings: CGFloat = 0, dx: CGFloat = 0, look: CGFloat = 0) -> [CGFloat] {
    [sx, sy, lift, rot, turn, tilt, wingL, wingR, fluff, puff, beak, lid, drop, tuft, eyeL, eyeR, rings, dx, look]
}

extension DefaultBuddyArtwork {

    fileprivate func noxPose() -> [CGFloat] {
        let t = time
        let b = CGFloat(sin(t * 1.7))
        // Natural drift: tufts twitch, now and then a heavy-lidded blink
        let bc = t.truncatingRemainder(dividingBy: 6.4)
        let lazy: CGFloat = (bc > 5.3 && bc < 6.2) ? CGFloat(Rig.pulse((bc - 5.3) / 0.9)) * 0.85 : 0
        let base = noxKey(sx: 1 + b * 0.012, sy: 1 - b * 0.012, turn: CGFloat(sin(t * 0.5)) * 0.08, fluff: b * 0.01, lid: 0.18 + lazy, tuft: CGFloat(max(0, sin(t * 2.3))) * 0.3)

        if expression == .sleep {
            // Tucked in: fluffed up, eyes shut, head sunk, slow breathing
            return noxKey(sx: 1.07, sy: 0.95 - b * 0.02, tilt: 6, fluff: 0.8, lid: 1, drop: 6)
        }
        switch mood {
        case .happy:
            // Joyful hops with flapping wings and fluffed feathers
            let beat = Rig.fract(t / 0.6)
            let air = CGFloat(Rig.pulse(beat))
            let land = CGFloat(max(0, 1 - beat * 6))
            let flap = CGFloat(sin(t * 16))
            return noxKey(sx: 1 + land * 0.1, sy: 1 - land * 0.1 + air * 0.08, lift: air * 8, tilt: CGFloat(sin(t * 5)) * 5, wingL: 0.55 + flap * 0.4 * air, wingR: 0.55 + flap * 0.4 * air, fluff: 1, lid: 0.18, tuft: 0.8)
        case .speaking:
            // Hoots: each syllable puffs the chest, dips the head and throws a sound ring
            let k = CGFloat(Rig.kick(t * 2.4, attack: 0.2))
            return noxKey(sy: 1 + k * 0.04, tilt: -k * 4, puff: k, beak: k, lid: 0.1, drop: k * 3, tuft: k * 0.5, rings: 1, look: CGFloat(sin(t * 1.3)) * 0.3)
        case .thinking:
            // Big head tilt, three-quarter turn, one eye round and one narrowed
            return noxKey(turn: 0.55, tilt: 28 + CGFloat(sin(t * 0.8)) * 3, lid: 0.12, tuft: 0.3, eyeL: 9.5, eyeR: 6.2, look: 0.5)
        case .searching:
            // Owl scan: rapid head snaps side to side with a little dip each time, wings half-ready
            let f = Rig.fract(t / 1.8)
            let snapKeys = Rig.loop([[-0.6], [-0.6], [0.6], [0.6]], t / 3.6, snap: true)[0]
            let dip = CGFloat(Rig.kick(f * 2, attack: 0.15)) * 2.5
            return noxKey(sy: 1.02, turn: snapKeys, wingL: 0.2, wingR: 0.2, lid: 0.0, drop: dip, tuft: 0.7, eyeL: 8.8, eyeR: 8.8, look: snapKeys)
        case .listening:
            // Leans in, tufts straight up, eyes round, head cocking toward the sound
            let tune = Rig.loop([[-0.45], [-0.45], [0.3], [0.3]], t / 4.5, snap: true)[0]
            return noxKey(sy: 1.05, turn: tune, tilt: tune * 10, lid: 0, tuft: 1, eyeL: 9, eyeR: 9, look: tune)
        default:
            break
        }

        let c = t.truncatingRemainder(dividingBy: 26.0)
        guard let slot = Rig.slot(c, [(2, 4.2), (8, 2.6), (12, 3.4), (16.5, 3.6), (21.5, 3.2)]) else { return base }
        let p = slot.p
        let w = Rig.env(p, 0.1, 0.1)
        var clip = base
        switch slot.index {
        case 0:
            // Head swivel: whips around to look straight behind, holds, whips back with a blink
            let around = Rig.ease((p - 0.12) / 0.2) * (1 - Rig.ease((p - 0.62) / 0.2))
            clip = noxKey(turn: -2 * CGFloat(around), tilt: 3 * CGFloat(around), lid: p > 0.8 && p < 0.88 ? 1 : 0.18, tuft: 0.6)
        case 1:
            // Ruffle: a quick shake that decays, feathers puffing and wings rattling
            let decay = CGFloat(exp(-Double(p) * 2.6))
            let shake = CGFloat(sin(t * 36))
            clip = noxKey(sx: 1 + shake * 0.05 * decay, sy: 1 - shake * 0.03 * decay, rot: shake * 4 * decay, tilt: shake * 5 * decay, wingL: 0.3 * decay, wingR: 0.3 * decay, fluff: 1 * decay, lid: 0.55, tuft: decay)
        case 2:
            // Preen: dips the head to the wing, nibbling; the wing lifts to meet it
            let e = CGFloat(Rig.env(p, 0.25, 0.25))
            clip = noxKey(turn: -0.9 * e, tilt: -22 * e, wingL: 0.4 * e, beak: CGFloat(max(0, sin(p * .pi * 10))) * 0.5 * e, lid: 0.7 * e, drop: 6 * e)
        case 3:
            // Two big hoots: chest puffs, head tips back, sound rings ripple out
            let h1 = CGFloat(Rig.kick(p * 2, attack: 0.25))
            clip = noxKey(sy: 1 + h1 * 0.03, tilt: 0, puff: h1, beak: h1, lid: 0.12, drop: -2 * h1, tuft: 0.5, rings: 1)
        default:
            // Sidestep shuffle: tiny hops along the perch, head bobbing, lids drooping
            let step = Rig.loop([[-5], [-5], [4], [4]], p * 1.3, snap: true)[0]
            clip = noxKey(lift: CGFloat(abs(sin(t * 9))) * 1.2, tilt: step * 0.8, lid: 0.45, drop: CGFloat(abs(sin(t * 9))) * 1.5, dx: step)
        }
        return Rig.mix(base, clip, w)
    }

    var noxMoonOwl: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            let ink = Color(red: 0.08, green: 0.06, blue: 0.12)
            let disc = Color(red: 0.97, green: 0.94, blue: 0.88)
            let gold = Color(red: 1.0, green: 0.82, blue: 0.34)
            let beakC = Color(red: 1.0, green: 0.62, blue: 0.2)

            let pose = noxPose()
            let sx = pose[0], sy = pose[1], lift = pose[2], rot = Double(pose[3])
            let turn = Double(pose[4]), tilt = Double(pose[5])
            let wingL = pose[6], wingR = pose[7], fluff = pose[8], puff = pose[9], beak = pose[10]
            let lid = pose[11], drop = pose[12], tuft = pose[13], eyeL = pose[14], eyeR = pose[15], rings = pose[16], dx = pose[17], look = pose[18]

            let shW: CGFloat = 48 - lift
            context.fill(Path(ellipseIn: CGRect(x: 50 - shW / 2 + dx, y: 87, width: shW, height: 6)), with: .color(.black.opacity(0.34)))

            context.drawLayer { g in
                g.translateBy(x: dx, y: -lift)
                g.translateBy(x: 50, y: 88)
                g.rotate(by: .degrees(rot))
                g.scaleBy(x: sx, y: sy)
                g.translateBy(x: -50, y: -88)

                // Feet
                for fx in [38.0, 56.0] as [CGFloat] {
                    for k in 0..<3 {
                        g.stroke(Path { p in p.move(to: CGPoint(x: fx + 3, y: 84)); p.addLine(to: CGPoint(x: fx + CGFloat(k) * 3.4, y: 90)) },
                                 with: .color(beakC), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                    }
                }

                // Wings: each extends and lifts independently
                for (side, ext) in [(-1.0, wingL), (1.0, wingR)] as [(CGFloat, CGFloat)] {
                    g.drawLayer { w in
                        w.translateBy(x: 50 + side * 25, y: 50)
                        w.rotate(by: .degrees(Double(side) * (8 - Double(ext) * 55)))
                        let len: CGFloat = 1 + ext * 0.35
                        var wing = Path()
                        wing.move(to: CGPoint(x: 0, y: -4))
                        wing.addQuadCurve(to: CGPoint(x: side * 8, y: 30 * len), control: CGPoint(x: side * 14, y: 10))
                        wing.addQuadCurve(to: CGPoint(x: 0, y: 28 * len), control: CGPoint(x: side * 2, y: 32 * len))
                        wing.addQuadCurve(to: CGPoint(x: 0, y: -4), control: CGPoint(x: -side * 3, y: 12))
                        w.fill(wing, with: .color(color.opacity(0.86)))
                        w.fill(wing, with: .color(.black.opacity(0.16)))
                        for k in 0..<3 {
                            w.stroke(Path { p in p.move(to: CGPoint(x: side * 1, y: 8 + CGFloat(k) * 6 * len)); p.addLine(to: CGPoint(x: side * (6 + ext * 3), y: 11 + CGFloat(k) * 6 * len)) },
                                     with: .color(.white.opacity(0.25)), lineWidth: 1)
                        }
                    }
                }

                // Body with chest puff and fluff
                let bw = 50 + puff * 5 + fluff * 4
                let bodyRect = CGRect(x: 50 - bw / 2, y: 32, width: bw, height: 56)
                g.fill(Path(ellipseIn: bodyRect), with: .linearGradient(Gradient(colors: [color, color.opacity(0.74)]), startPoint: CGPoint(x: 34, y: 32), endPoint: CGPoint(x: 66, y: 88)))
                g.fill(Path(ellipseIn: CGRect(x: 34 - puff * 2, y: 54, width: 32 + puff * 4, height: 32 + puff * 2)), with: .color(disc.opacity(0.62)))
                for row in 0..<3 {
                    for col in 0..<(3 - row % 2) {
                        let cx = 50 + (CGFloat(col) - CGFloat(2 - row % 2) / 2) * 9
                        let cy = 62 + CGFloat(row) * 8
                        let sc = 1 + fluff * 0.5
                        g.stroke(Path { p in
                            p.move(to: CGPoint(x: cx - 3.2 * sc, y: cy - 1.4)); p.addLine(to: CGPoint(x: cx, y: cy + 1.6 * sc)); p.addLine(to: CGPoint(x: cx + 3.2 * sc, y: cy - 1.4))
                        }, with: .color(color.opacity(0.7)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                    }
                }

                // Head: whole head tilts and drops; the face slides and foreshortens as it turns
                g.drawLayer { h in
                    h.translateBy(x: 0, y: drop)
                    h.translateBy(x: 50, y: 46)
                    h.rotate(by: .degrees(tilt))
                    h.translateBy(x: -50, y: -46)

                    let theta = turn * .pi / 2.4
                    let facing = CGFloat(cos(theta))
                    let off = CGFloat(sin(theta)) * 14

                    // Ear tufts
                    let twitch = CGFloat(sin(time * 2.3)) * 1.6
                    for side in [-1.0, 1.0] as [CGFloat] {
                        var tf = Path()
                        let lift2 = tuft * 5
                        tf.move(to: CGPoint(x: 50 + side * 8, y: 26))
                        tf.addQuadCurve(to: CGPoint(x: 50 + side * (25 - tuft * 2) + side * twitch * 0.4, y: 10 - lift2 * 0.6), control: CGPoint(x: 50 + side * 19, y: 22))
                        tf.addQuadCurve(to: CGPoint(x: 50 + side * 26, y: 38), control: CGPoint(x: 50 + side * 29, y: 24))
                        tf.closeSubpath()
                        h.fill(tf, with: .color(color))
                        h.stroke(tf, with: .color(color), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                    }
                    let head = Path(ellipseIn: CGRect(x: 22, y: 22, width: 56, height: 44))
                    h.fill(head, with: .linearGradient(Gradient(colors: [color, color.opacity(0.85)]), startPoint: CGPoint(x: 34, y: 22), endPoint: CGPoint(x: 66, y: 66)))

                    if facing > 0.08 {
                        // Face layer: translated and squashed horizontally for the turn
                        h.drawLayer { f in
                            f.translateBy(x: 50 + off, y: 46)
                            f.scaleBy(x: facing, y: 1)
                            f.translateBy(x: -50, y: -46)

                            var moon = Path()
                            moon.addArc(center: CGPoint(x: 50, y: 29), radius: 4.6, startAngle: .degrees(20), endAngle: .degrees(160), clockwise: false)
                            moon.addArc(center: CGPoint(x: 50, y: 26.6), radius: 3.6, startAngle: .degrees(160), endAngle: .degrees(20), clockwise: true)
                            f.fill(moon, with: .color(gold))
                            for fx in [37.0, 63.0] as [CGFloat] {
                                f.fill(Path(ellipseIn: CGRect(x: fx - 14, y: 33, width: 28, height: 28)), with: .color(disc.opacity(0.92)))
                                f.stroke(Path(ellipseIn: CGRect(x: fx - 14, y: 33, width: 28, height: 28)), with: .color(color.opacity(0.35)), lineWidth: 1.2)
                            }
                            var gz = gaze
                            gz.dx = look != 0 ? look : gaze.dx
                            let exprEyes: PetExpression = lid >= 0.95 && expression == .normal ? .sleep : expression
                            let eyes = DefaultBuddyArtwork(kind: kind, color: color, mood: mood, blinking: blinking, time: time, gaze: gz, expression: exprEyes)
                            eyes.critterEye(&f, x: 37, y: 47, r: eyeL, index: 0, ink: ink, iris: gold)
                            eyes.critterEye(&f, x: 63, y: 47, r: eyeR, index: 1, ink: ink, iris: gold)
                            // Heavy upper eyelids (feather coloured) that droop from the top of each eye
                            if lid > 0.15 && lid < 0.95 && !blinking && expression == .normal && mood != .happy {
                                for (fx, er) in [(37.0, eyeL), (63.0, eyeR)] as [(CGFloat, CGFloat)] {
                                    let cover = er * 2 * lid
                                    let eyeCircle = Path(ellipseIn: CGRect(x: fx - er, y: 47 - er, width: er * 2, height: er * 2))
                                    let lidShape = Path(CGRect(x: fx - er - 1, y: 47 - er - 1, width: er * 2 + 2, height: cover + 1)).intersection(eyeCircle)
                                    f.fill(lidShape, with: .color(color.opacity(0.95)))
                                    f.stroke(Path { p in p.move(to: CGPoint(x: fx - er, y: 47 - er + cover)); p.addLine(to: CGPoint(x: fx + er, y: 47 - er + cover)) },
                                             with: .color(ink.opacity(0.55)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
                                }
                            }
                            // Beak: upper and animated lower mandible
                            var upper = Path()
                            upper.move(to: CGPoint(x: 46, y: 51)); upper.addLine(to: CGPoint(x: 54, y: 51)); upper.addLine(to: CGPoint(x: 50, y: 58)); upper.closeSubpath()
                            f.fill(upper, with: .color(beakC))
                            let open = max(beak, expression == .yawn ? 1 : 0)
                            if open > 0.05 {
                                var lower = Path()
                                lower.move(to: CGPoint(x: 47, y: 56 + open * 2)); lower.addLine(to: CGPoint(x: 53, y: 56 + open * 2)); lower.addLine(to: CGPoint(x: 50, y: 61 + open * 4)); lower.closeSubpath()
                                f.fill(lower, with: .color(beakC.opacity(0.85)))
                            }
                        }
                    } else {
                        // Looking behind: the back of the head, with a nape crescent and feather scales
                        for row in 0..<3 {
                            for col in 0..<4 {
                                let cx = 36 + CGFloat(col) * 9.4 + (row % 2 == 0 ? 0 : 4.7)
                                let cy = 36 + CGFloat(row) * 8
                                h.stroke(Path { p in
                                    p.move(to: CGPoint(x: cx - 3.4, y: cy)); p.addQuadCurve(to: CGPoint(x: cx + 3.4, y: cy), control: CGPoint(x: cx, y: cy + 4.2))
                                }, with: .color(.white.opacity(0.28)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                            }
                        }
                        h.fill(Path(ellipseIn: CGRect(x: 44, y: 54, width: 12, height: 5)), with: .color(.black.opacity(0.14)))
                    }

                    // Hoot rings ripple outward from the beak
                    if rings > 0.1 && facing > 0.3 {
                        for i in 0..<3 {
                            let u = Rig.fract(time * 0.9 + Double(i) / 3.0)
                            h.stroke(Path { p in
                                p.addArc(center: CGPoint(x: 50 + off, y: 56), radius: 6 + CGFloat(u) * 22, startAngle: .degrees(-35), endAngle: .degrees(35), clockwise: false)
                            }, with: .color(gold.opacity(0.7 * (1 - u))), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                        }
                    }
                }

                if expression == .sleep {
                    let z = CGFloat((time * 0.7).truncatingRemainder(dividingBy: 1.0))
                    g.draw(Text("z").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(.white.opacity(Double(1 - z))), at: CGPoint(x: 78 + z * 6, y: 28 - z * 10))
                }
            }
        }
    }
}
