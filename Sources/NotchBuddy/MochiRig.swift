import SwiftUI

/// Mochi, the sakura-mochi cat. Rig: squashable loaf body, two independent ears, a four-segment tail with
/// follow-through, two paws (one can rise to wash the face), slow-blink eyelids and a drooping leaf.
/// Pose vector: 0 sx · 1 sy · 2 hop · 3 rot° · 4 earL° · 5 earR° · 6 tail curl · 7 tail swish · 8 pawL lift · 9 pawR lift
/// · 10 wash (paw to face) · 11 eyes shut · 12 yawn · 13 leaf droop° · 14 paw spread · 15 look (-1…1)
fileprivate func mochiKey(sx: CGFloat = 1, sy: CGFloat = 1, hop: CGFloat = 0, rot: CGFloat = 0, earL: CGFloat = 0, earR: CGFloat = 0,
                          curl: CGFloat = 0.35, swish: CGFloat = 0.25, pawL: CGFloat = 0, pawR: CGFloat = 0, wash: CGFloat = 0,
                          shut: CGFloat = 0, yawn: CGFloat = 0, leaf: CGFloat = 0, spread: CGFloat = 0, look: CGFloat = 0) -> [CGFloat] {
    [sx, sy, hop, rot, earL, earR, curl, swish, pawL, pawR, wash, shut, yawn, leaf, spread, look]
}

extension DefaultBuddyArtwork {

    fileprivate func mochiPose() -> [CGFloat] {
        let t = time
        let b = CGFloat(sin(t * 1.8))
        // Occasional independent ear flick and a slow blink
        let lc = t.truncatingRemainder(dividingBy: 4.7)
        let flickL: CGFloat = (lc > 4.3 && lc < 4.6) ? CGFloat(sin((lc - 4.3) / 0.3 * .pi)) * -16 : 0
        let rc = (t + 2.1).truncatingRemainder(dividingBy: 6.1)
        let flickR: CGFloat = (rc > 5.6 && rc < 5.9) ? CGFloat(sin((rc - 5.6) / 0.3 * .pi)) * 14 : 0
        let bc = t.truncatingRemainder(dividingBy: 7.3)
        let slowBlink: CGFloat = (bc > 6.2 && bc < 7.1) ? CGFloat(Rig.pulse((bc - 6.2) / 0.9)) : 0
        let base = mochiKey(sx: 1 + b * 0.02, sy: 1 - b * 0.02, earL: flickL, earR: flickR, shut: slowBlink)

        if expression == .sleep {
            // Loaf mode: sunk low, eyes shut, tail wrapped, slow breathing
            return mochiKey(sx: 1.07 + b * 0.015, sy: 0.9 - b * 0.02, earL: 8, earR: -8, curl: 0.9, swish: 0.03, shut: 1, leaf: 25)
        }

        switch mood {
        case .happy:
            // Joy jumps: squash, launch, stretch, land with a bounce
            let beat = Rig.fract(t / 0.7)
            let air = CGFloat(Rig.pulse(beat))
            let land = CGFloat(max(0, 1 - beat * 6))
            return mochiKey(sx: 1 + land * 0.13 - air * 0.06, sy: 1 - land * 0.13 + air * 0.1, hop: air * 10, rot: CGFloat(sin(t * 9)) * 1.5, earL: 14, earR: -14, curl: -0.1, swish: 0.9, pawL: air * 5, pawR: air * 5, leaf: air * -15)
        case .speaking:
            // Chatty bounce on every syllable, ears flicking, a paw patting along
            let beat = t * 3.4
            let k = CGFloat(Rig.kick(beat, attack: 0.25))
            return mochiKey(sx: 1 + k * 0.03, sy: 1 - k * 0.05, hop: k * 3.5, earL: CGFloat(sin(beat * .pi)) * 6, earR: CGFloat(sin(beat * .pi + 1)) * -6, swish: 0.5, pawR: k * 3, look: CGFloat(sin(t * 1.2)) * 0.3)
        case .thinking:
            // Paw to chin, head cocked, tail curled into a question mark, eyes drifting up
            return mochiKey(sx: 0.99, sy: 1.01, rot: 5 + CGFloat(sin(t * 0.8)) * 1.2, earL: -3, earR: 5, curl: 0.55, swish: 0.06, wash: 0.62, leaf: CGFloat(sin(t * 1.1)) * 8, look: 0.4)
        case .searching:
            // Stalking crouch: butt wiggle bursts, then eyes snapping between targets
            let cyc = Rig.fract(t / 2.4)
            let burst: CGFloat = cyc < 0.45 ? CGFloat(Rig.env(cyc / 0.45, 0.2, 0.25)) : 0
            let look = Rig.loop([[-1], [-1], [1], [1]], t / 2.8, snap: true)[0]
            return mochiKey(sx: 1.08, sy: 0.88, rot: CGFloat(sin(t * 22)) * 3.4 * burst, earL: -10, earR: 10, curl: 0.05, swish: 0.7, pawL: 0, pawR: 0, look: look)
        case .listening:
            // Stretches tall, ears swivel toward the sound independently, tail stiff and upright
            let tune = CGFloat(sin(t * 2.3))
            return mochiKey(sx: 0.97, sy: 1.06, hop: 1, earL: -10 - tune * 4, earR: 10 - tune * 4, curl: 0.04, swish: 0.04, look: tune * 0.4)
        default:
            break
        }

        // Idle set-pieces, 24 s loop
        let c = t.truncatingRemainder(dividingBy: 24.0)
        guard let slot = Rig.slot(c, [(2, 4.0), (7.5, 3.2), (12, 3.0), (16, 3.4), (20.5, 3.2)]) else { return base }
        let p = slot.p
        let w = Rig.env(p, 0.14, 0.14)
        var clip = base
        switch slot.index {
        case 0:
            // Paw wash: bow the head, lick the paw, swipe over the face in strokes
            let strokes = CGFloat(sin(p * .pi * 2 * 5)) * 0.18
            clip = mochiKey(sx: 1.02, sy: 0.98, rot: -4, earL: 3, earR: 8, curl: 0.4, swish: 0.1, wash: 0.85 + strokes, shut: 0.85)
        case 1:
            // Stretch and yawn: flatten wide, paws splay, tail shoots up, then spring back
            let e = CGFloat(Rig.env(p, 0.3, 0.2))
            let rebound = CGFloat(Rig.spring((p - 0.78) * 3.0, decay: 5, freq: 16)) * 0.06
            clip = mochiKey(sx: 1 + 0.16 * e, sy: 1 - 0.2 * e + rebound, curl: -0.15, swish: 0.05, shut: 0.9 * e, yawn: CGFloat(Rig.pulse((p - 0.2) / 0.6)), spread: 9 * e)
        case 2:
            // Tail whip: the tail lashes, the head follows it
            let lash = CGFloat(Rig.env(p, 0.1, 0.3))
            clip = mochiKey(rot: CGFloat(sin(p * .pi * 7)) * 3 * lash, earL: -6, earR: 6, curl: 0.2, swish: 1.3 * lash + 0.25, look: 1)
        case 3:
            // Pounce: butt wiggle, spring, airborne stretch, squashy landing
            if p < 0.5 {
                let a = CGFloat(Rig.ease(p / 0.12))
                clip = mochiKey(sx: 1.08, sy: 0.86, rot: CGFloat(sin(p * 130)) * 3.4 * a, earL: -8, earR: 8, curl: 0.1, swish: 0.9, look: 0)
            } else if p < 0.8 {
                let q = (p - 0.5) / 0.3
                let air = CGFloat(Rig.pulse(q))
                clip = mochiKey(sx: 1 - air * 0.07, sy: 1 + air * 0.14, hop: air * 12, earL: 14, earR: -14, curl: -0.1, swish: 0.5, pawL: air * 6, pawR: air * 6)
            } else {
                let q = (p - 0.8) / 0.2
                let sq = CGFloat(Rig.spring(q * 0.6, decay: 6, freq: 24))
                clip = mochiKey(sx: 1 + sq * 0.16, sy: 1 - sq * 0.16, earL: 6, earR: -6, curl: 0.3, swish: 0.4)
            }
        default:
            // Purr-knead: blissful eyes, trembling body, paws pumping
            clip = mochiKey(sx: 1.03, sy: 0.97, hop: CGFloat(sin(t * 46)) * 0.45, earL: 6, earR: -6, curl: 0.5, swish: 0.12, pawL: CGFloat(max(0, sin(t * 6))) * 4, pawR: CGFloat(max(0, sin(t * 6 + .pi))) * 4, shut: 0.9)
        }
        return Rig.mix(base, clip, w)
    }

    var mochiSakuraCat: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            let ink = Color(red: 0.16, green: 0.09, blue: 0.14)
            let blush = Color(red: 1.0, green: 0.52, blue: 0.62)
            let leafGreen = Color(red: 0.42, green: 0.78, blue: 0.46)

            let pose = mochiPose()
            let sx = pose[0], sy = pose[1], hop = pose[2]
            let rot = Double(pose[3]), earL = Double(pose[4]), earR = Double(pose[5])
            let curl = Double(pose[6]), swish = Double(pose[7])
            let pawL = pose[8], pawR = pose[9], wash = pose[10]
            let shut = pose[11], yawn = pose[12], leafDroop = Double(pose[13]), spread = pose[14], look = pose[15]

            // Shadow shrinks and softens as she leaves the ground
            let shW: CGFloat = 60 - hop * 0.9
            context.fill(Path(ellipseIn: CGRect(x: 50 - shW / 2, y: 86, width: shW, height: 7)), with: .color(.black.opacity(0.34 - Double(hop) * 0.006)))

            // Four-segment tail with follow-through
            let freq: Double = mood == .happy ? 7.0 : (mood == .searching ? 4.2 : 1.7)
            let tailPts = Rig.chain(from: CGPoint(x: 78, y: 80 - hop * 0.4), angle: -0.25, lengths: [9, 9, 8, 7]) { i in
                -curl - swish * sin(time * freq - Double(i) * 0.85) * 0.42
            }
            context.stroke(Rig.smooth(tailPts), with: .color(color.opacity(0.92)), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
            if let tip = tailPts.last {
                context.fill(Path(ellipseIn: CGRect(x: tip.x - 4.4, y: tip.y - 4.4, width: 8.8, height: 8.8)), with: .color(.white.opacity(0.92)))
            }

            context.drawLayer { g in
                g.translateBy(x: 0, y: -hop)
                g.translateBy(x: 50, y: 88)
                g.rotate(by: .degrees(rot))
                g.scaleBy(x: sx, y: sy)
                g.translateBy(x: -50, y: -88)

                let loaf = Path(roundedRect: CGRect(x: 13, y: 32, width: 74, height: 56), cornerRadius: 28)
                g.fill(loaf, with: .linearGradient(Gradient(colors: [color, color.opacity(0.78)]), startPoint: CGPoint(x: 30, y: 32), endPoint: CGPoint(x: 70, y: 88)))
                g.stroke(loaf, with: .color(.white.opacity(0.16)), lineWidth: 1.2)
                g.fill(Path(ellipseIn: CGRect(x: 22, y: 37, width: 34, height: 11)), with: .color(.white.opacity(0.24)))
                g.fill(Path(ellipseIn: CGRect(x: 20, y: 78, width: 60, height: 10)), with: .color(.black.opacity(0.12)))

                // Ears
                g.drawLayer { e in
                    e.translateBy(x: 28, y: 36)
                    e.rotate(by: .degrees(earL))
                    var ear = Path()
                    ear.move(to: CGPoint(x: -9, y: 4)); ear.addLine(to: CGPoint(x: -7, y: -15)); ear.addLine(to: CGPoint(x: 9, y: -1)); ear.closeSubpath()
                    e.fill(ear, with: .color(color))
                    e.stroke(ear, with: .color(color), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                    var inner = Path()
                    inner.move(to: CGPoint(x: -5, y: 0)); inner.addLine(to: CGPoint(x: -4.5, y: -9)); inner.addLine(to: CGPoint(x: 4, y: -1)); inner.closeSubpath()
                    e.fill(inner, with: .color(blush.opacity(0.55)))
                }
                g.drawLayer { e in
                    e.translateBy(x: 72, y: 36)
                    e.rotate(by: .degrees(earR))
                    var ear = Path()
                    ear.move(to: CGPoint(x: 9, y: 4)); ear.addLine(to: CGPoint(x: 9, y: -12)); ear.addLine(to: CGPoint(x: 3, y: -16)); ear.addLine(to: CGPoint(x: -9, y: -1)); ear.closeSubpath()
                    e.fill(ear, with: .color(color))
                    e.stroke(ear, with: .color(color), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                    var fold = Path()
                    fold.move(to: CGPoint(x: 9, y: -12)); fold.addLine(to: CGPoint(x: 3, y: -16)); fold.addLine(to: CGPoint(x: 5, y: -8)); fold.closeSubpath()
                    e.fill(fold, with: .color(.black.opacity(0.18)))
                }

                // Leaf droops with her mood and sways with the head
                g.drawLayer { l in
                    l.translateBy(x: 53, y: 33)
                    l.rotate(by: .degrees(Double(sin(time * 1.6)) * 4 - 8 + leafDroop))
                    var leaf = Path()
                    leaf.move(to: .zero)
                    leaf.addQuadCurve(to: CGPoint(x: 15, y: -8), control: CGPoint(x: 6, y: -13))
                    leaf.addQuadCurve(to: .zero, control: CGPoint(x: 13, y: 3))
                    l.fill(leaf, with: .color(leafGreen))
                    l.stroke(Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: 12, y: -5)) }, with: .color(.white.opacity(0.45)), lineWidth: 0.9)
                }

                let purr = 0.40 + 0.14 * CGFloat(sin(time * 4.5)) + (shut > 0.5 ? 0.2 : 0)
                g.fill(Path(ellipseIn: CGRect(x: 21, y: 53, width: 12, height: 7)), with: .color(blush.opacity(purr)))
                g.fill(Path(ellipseIn: CGRect(x: 67, y: 53, width: 12, height: 7)), with: .color(blush.opacity(purr)))

                let wf = CGFloat(sin(time * 2.6)) * 1.4 - (mood == .listening ? 1.5 : 0)
                for side in [-1.0, 1.0] as [CGFloat] {
                    for row in [-1.0, 1.0] as [CGFloat] {
                        g.stroke(Path { p in
                            p.move(to: CGPoint(x: 50 + side * 25, y: 56 + row * 2))
                            p.addLine(to: CGPoint(x: 50 + side * 36, y: 55 + row * (4 + wf)))
                        }, with: .color(.white.opacity(0.4)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
                    }
                }

                // Paws: toe-bean pads. Right paw can rise to wash the face or rest on the chin.
                let thinkChin = mood == .thinking
                let washTarget = thinkChin ? CGPoint(x: 52, y: 66) : CGPoint(x: 60, y: 54)
                let restR = CGPoint(x: 63, y: 83.5)
                let scrub = (thinkChin || wash < 0.2) ? CGPoint.zero : CGPoint(x: CGFloat(sin(time * 17)) * 2.4 * wash, y: CGFloat(cos(time * 17)) * 1.6 * wash)
                let pR = Rig.lerp(restR, CGPoint(x: washTarget.x + scrub.x, y: washTarget.y + scrub.y), Double(min(1, wash)))
                let pL = CGPoint(x: 37 - spread, y: 83.5 - pawL)
                let pRfinal = CGPoint(x: pR.x + spread, y: wash > 0.05 ? pR.y : pR.y - pawR)
                for pt in [pL, pRfinal] {
                    g.fill(Path(ellipseIn: CGRect(x: pt.x - 7, y: pt.y - 4.5, width: 14, height: 9)), with: .color(color))
                    g.stroke(Path(ellipseIn: CGRect(x: pt.x - 7, y: pt.y - 4.5, width: 14, height: 9)), with: .color(.white.opacity(0.14)), lineWidth: 0.8)
                    g.fill(Path(ellipseIn: CGRect(x: pt.x - 2.5, y: pt.y + 0.4, width: 5, height: 3.4)), with: .color(blush.opacity(0.75)))
                }

                // Face (a copy lets us override the blink and the gaze per pose)
                var gz = gaze
                gz.dx = look != 0 ? look : gaze.dx
                let face = DefaultBuddyArtwork(kind: kind, color: color, mood: mood, blinking: blinking || shut > 0.55, time: time, gaze: gz,
                                               expression: shut > 0.55 && expression == .normal ? .sleep : (yawn > 0.5 ? .yawn : expression))
                face.drawSleekCompanionFace(in: &g, cx: 50, eyeY: 50, mouthY: 61, ink: ink, catNose: true, eyeScale: 0.95)
            }
        }
    }
}
