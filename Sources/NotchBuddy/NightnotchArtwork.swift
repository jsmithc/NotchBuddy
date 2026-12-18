import SwiftUI

/// Nightnotch: the main mascot. A chubby crescent moon with noodle arms, white gloves, gold sneakers
/// and mirror shades. Fully rigged: pelvis, IK legs, IK arms, leaning body and sliding shades,
/// driven by keyframed poses and a scheduled set of idle clips.
///
/// Pose vector layout (see `moonKey`):
/// 0 pelvis drop · 1 lean° · 2,3 left hand · 4,5 right hand · 6,7 left foot dx/lift · 8,9 right foot dx/lift
/// · 10 shades dy · 11 shades tilt° · 12 lens flash (0…1)
fileprivate func moonKey(_ pel: CGFloat = 0, _ lean: CGFloat = 0,
                         hL: (CGFloat, CGFloat) = (7, 65), hR: (CGFloat, CGFloat) = (50, 57),
                         fL: (CGFloat, CGFloat) = (0, 0), fR: (CGFloat, CGFloat) = (0, 0),
                         shade: CGFloat = 0, tilt: CGFloat = 0, flash: CGFloat = 0) -> [CGFloat] {
    [pel, lean, hL.0, hL.1, hR.0, hR.1, fL.0, fL.1, fR.0, fR.1, shade, tilt, flash]
}

extension DefaultBuddyArtwork {

    // MARK: Pose director

    fileprivate func moonPose() -> [CGFloat] {
        let t = time
        let breath = CGFloat(sin(t * 1.9))
        let base = moonKey(breath * 0.5, 0, hL: (7 + CGFloat(sin(t * 1.3)) * 0.8, 65 + breath * 0.8), hR: (50 + CGFloat(sin(t * 1.5)) * 0.8, 57 + breath * 0.8))

        if expression == .sleep {
            // Slumped with chin down, arms limp, slow breathing
            return moonKey(5 + breath * 0.8, 9, hL: (9, 70), hR: (46, 66), shade: 1.5, tilt: 3)
        }

        switch mood {
        case .thinking:
            // Chin-rub pose, impatient toe tap, shades slid down
            let rub = CGFloat(sin(t * 3.2)) * 1.4
            let tap = CGFloat(max(0, sin(t * 4.0))) * 2.6
            return Rig.loop([moonKey(0.5, 2, hL: (22, 62), hR: (38 + rub, 57 + rub * 0.4), fR: (0, tap)),
                             moonKey(-0.4, 3, hL: (22, 61), hR: (38 - rub, 56 - rub * 0.4), fR: (0, tap))], t / 3.0)
        case .listening:
            // Leans in, hand cupped to the head, other hand on hip
            let tune = CGFloat(sin(t * 2.4)) * 1.0
            return moonKey(-0.8, -5, hL: (7 + tune * 0.4, 36 + tune), hR: (48, 59), tilt: -3)
        case .speaking:
            // Talks with his hands: alternating gestures landing on the syllable beat
            let beat = t * 3.4
            return Rig.loop([moonKey(1.8, -1, hL: (4, 56), hR: (54, 46)),
                             moonKey(-0.2, 2, hL: (5, 44), hR: (50, 58)),
                             moonKey(1.8, -2, hL: (8, 60), hR: (58, 50)),
                             moonKey(-0.2, 1, hL: (4, 50), hR: (48, 40))], beat / 4.0, snap: true)
        case .searching:
            // Scout: hand shading the brow, stalking steps, lean snaps between two looks
            let step = CGFloat(max(0, sin(t * 1.6 * .pi * 2))) * 3.5
            return Rig.loop([moonKey(0.5, -6, hL: (9, 60), hR: (34, 27), fL: (-2, step)),
                             moonKey(0.5, -6, hL: (9, 60), hR: (34, 27), fR: (2, 0)),
                             moonKey(0.5, 6, hL: (9, 60), hR: (36, 26), fR: (3, step)),
                             moonKey(0.5, 6, hL: (9, 60), hR: (36, 26), fL: (-1, 0))], t / 3.6, snap: true)
        case .happy:
            // Disco: four-beat point-and-hip routine, a hop and a kick on every beat
            let beat = t / 0.62
            return Rig.loop([moonKey(2, -8, hL: (10, 59), hR: (60, 12), fL: (-3, 4.5), fR: (3, 0)),
                             moonKey(0, 0, hL: (7, 56), hR: (52, 56)),
                             moonKey(2, 8, hL: (4, 14), hR: (48, 59), fL: (-3, 0), fR: (4, 4.5)),
                             moonKey(0, 0, hL: (7, 56), hR: (52, 56))], beat / 4.0, snap: true)
        default:
            break
        }

        // Idle: a 20 s loop of small set-pieces. Between them he just breathes.
        let c = t.truncatingRemainder(dividingBy: 20.0)
        guard let slot = Rig.slot(c, [(1.5, 3.6), (6.0, 3.4), (10.5, 2.8), (14.5, 3.6)]) else { return base }
        let p = slot.p
        let w = Rig.env(p, 0.12, 0.14)
        var clip = base
        switch slot.index {
        case 0:
            // Groove: bounce on the beat, finger snaps up top
            let beat = p * 4.2
            let dn = CGFloat(Rig.kick(beat, attack: 0.5))
            let snap = CGFloat(Rig.kick(beat * 2, attack: 0.1))
            clip = moonKey(dn * 3.2 - 0.4, 3 - dn * 5, hL: (9, 60 - dn * 3), hR: (46, 43 - snap * 4), fR: (0, dn * 1.6), flash: snap * 0.6)
        case 1:
            // Moonwalk: feet slide back one after the other, body leans away
            let cyc = p * 3.0
            let fa = moonFoot(cyc), fb = moonFoot(cyc + 0.5)
            let sw = CGFloat(sin(cyc * .pi * 2))
            clip = moonKey(CGFloat(abs(sin(cyc * .pi * 2))) * 0.8, -7, hL: (12 + sw * 2, 57), hR: (50 - sw * 3, 62), fL: fa, fR: fb, tilt: -2)
        case 2:
            // Shades check: reach up, nudge the frames, glint, drop back with a bounce
            let reach = Rig.ease(p / 0.22) * (1 - Rig.ease((p - 0.82) / 0.16))
            let nudge = -4.5 * Rig.ease((p - 0.22) / 0.1) * (1 - Rig.ease((p - 0.6) / 0.08))
            let drop = Rig.spring(p - 0.6, decay: 9, freq: 22) * 1.6
            let flash = CGFloat(Rig.pulse((p - 0.5) / 0.25))
            clip = moonKey(0, 2 * CGFloat(reach), hL: (7, 65), hR: (Rig.lerp(50, 34, reach), Rig.lerp(57, 31, reach) + CGFloat(nudge) * 0.5), shade: CGFloat(nudge) + CGFloat(drop), tilt: CGFloat(nudge) * -0.6, flash: flash)
        default:
            // Impatient watch check: wrist up, foot tapping a quick rhythm
            let tap = CGFloat(max(0, sin(p * .pi * 12))) * 3.0 * CGFloat(Rig.ease((p - 0.25) / 0.1))
            clip = moonKey(0.4, 4, hL: (16, 47), hR: (49, 60), fR: (0, tap))
        }
        return Rig.mix(base, clip, w)
    }

    /// One foot of the moonwalk: plants and slides back, then lifts and glides forward.
    fileprivate func moonFoot(_ ph: Double) -> (CGFloat, CGFloat) {
        let f = Rig.fract(ph)
        if f < 0.5 { return (CGFloat(5 - 20 * f), 0) }
        let q = (f - 0.5) / 0.5
        return (CGFloat(-5 + 10 * Rig.ease(q)), CGFloat(Rig.pulse(q)) * 3.4)
    }

    // MARK: Renderer

    var nightnotchMoon: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)

            let ink = Color(red: 0.07, green: 0.06, blue: 0.13)
            let glove = Color(red: 0.97, green: 0.97, blue: 1.0)
            let gold = Color(red: 1.0, green: 0.80, blue: 0.30)
            let shoeRed = Color(red: 0.93, green: 0.36, blue: 0.40)
            let blush = Color(red: 1.0, green: 0.55, blue: 0.66)

            let happy = mood == .happy
            let pose = moonPose()
            let pelvisDrop = pose[0]
            let lean = Double(pose[1])
            let hop: CGFloat = happy ? CGFloat(Rig.pulse(Rig.fract(time / 0.62))) * 5.5 : 0
            let handL = CGPoint(x: pose[2], y: pose[3])
            let handR = CGPoint(x: pose[4], y: pose[5])
            let shadeY = pose[10], shadeTilt = Double(pose[11]), flash = pose[12]

            let shW: CGFloat = 50 - hop * 1.6
            context.fill(Path(ellipseIn: CGRect(x: 50 - shW / 2, y: 88, width: shW, height: 6)), with: .color(.black.opacity(0.34)))

            let star: (CGPoint, CGFloat) -> Path = { c, r in
                Path { p in
                    let k = r * 0.2
                    p.move(to: CGPoint(x: c.x, y: c.y - r))
                    p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + k, y: c.y - k))
                    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + k, y: c.y + k))
                    p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - k, y: c.y + k))
                    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - k, y: c.y - k))
                    p.closeSubpath()
                }
            }

            context.drawLayer { g in
                g.translateBy(x: 0, y: -hop)

                // Legs: IK from the pelvis to planted or lifted feet, knees bending forward
                let pelvis = CGPoint(x: 48, y: 69 + pelvisDrop)
                let hips = [CGPoint(x: pelvis.x - 7, y: pelvis.y), CGPoint(x: pelvis.x + 7, y: pelvis.y - 1)]
                let footBase: [CGFloat] = [38, 59]
                let footOff: [(CGFloat, CGFloat)] = [(pose[6], pose[7]), (pose[8], pose[9])]
                var footPos: [CGPoint] = []
                for i in 0..<2 {
                    let target = CGPoint(x: footBase[i] + footOff[i].0, y: 85 - footOff[i].1)
                    let leg = Rig.ik(root: hips[i], target: target, l1: 9.6, l2: 9.6, bend: 1)
                    let path = Rig.noodle(hips[i], leg.mid, leg.end)
                    g.stroke(path, with: .color(color.opacity(0.95)), style: StrokeStyle(lineWidth: 4.6, lineCap: .round))
                    g.stroke(path, with: .color(.black.opacity(0.14)), style: StrokeStyle(lineWidth: 4.6, lineCap: .round))
                    footPos.append(leg.end)
                }
                for i in 0..<2 {
                    let foot = footPos[i]
                    let lifted = footOff[i].1 > 0.5
                    g.drawLayer { sh in
                        sh.translateBy(x: foot.x, y: foot.y + 1.5)
                        sh.rotate(by: .degrees(lifted ? -12 : 0))
                        let shoe = CGRect(x: -5.5 + (i == 0 ? -1 : 1.5), y: -1.5, width: 13, height: 7.4)
                        sh.fill(Path(roundedRect: shoe, cornerRadius: 3.6), with: .color(gold))
                        sh.fill(Path(roundedRect: CGRect(x: shoe.maxX - 5.4, y: shoe.minY + 1.2, width: 5.2, height: 5.4), cornerRadius: 2.6), with: .color(shoeRed))
                        sh.fill(Path(roundedRect: CGRect(x: shoe.minX, y: shoe.maxY - 1.6, width: shoe.width, height: 1.8), cornerRadius: 0.9), with: .color(glove))
                    }
                }

                // Body rides the pelvis and leans from it
                g.drawLayer { b in
                    b.translateBy(x: 0, y: pelvisDrop)
                    b.translateBy(x: 48, y: 68)
                    b.rotate(by: .degrees(lean - 6))
                    b.translateBy(x: -48, y: -68)

                    let outer = Path(ellipseIn: CGRect(x: 10, y: 8, width: 64, height: 64))
                    let inner = Path(ellipseIn: CGRect(x: 35, y: 13, width: 46, height: 46))
                    let crescent = outer.subtracting(inner)

                    b.fill(crescent, with: .linearGradient(Gradient(colors: [color, color.opacity(0.76)]),
                                                           startPoint: CGPoint(x: 18, y: 14), endPoint: CGPoint(x: 52, y: 72)))
                    b.stroke(crescent, with: .color(.white.opacity(0.18)), lineWidth: 1.2)
                    for (cx, cy, r) in [(27.0, 62.0, 4.2), (44.0, 66.0, 3.0), (51.0, 59.0, 2.2), (19.5, 54.0, 1.8)] as [(CGFloat, CGFloat, CGFloat)] {
                        b.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r * 0.85, width: r * 2, height: r * 1.7)), with: .color(.black.opacity(0.13)))
                    }
                    var rim = Path()
                    for k in 0...12 {
                        let a = (200.0 + Double(k) * 4.2) * .pi / 180
                        let pt = CGPoint(x: 42 + 28.4 * CGFloat(cos(a)), y: 40 + 28.4 * CGFloat(sin(a)))
                        if k == 0 { rim.move(to: pt) } else { rim.addLine(to: pt) }
                    }
                    b.stroke(rim, with: .color(.white.opacity(0.38)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))

                    // Arms: IK from shoulders to hand targets; elbows fold away from the body
                    let arms: [(CGPoint, CGPoint, CGFloat)] = [(CGPoint(x: 12.5, y: 52), handL, 1), (CGPoint(x: 41, y: 51), handR, -1)]
                    for (shoulder, hand, bend) in arms {
                        let arm = Rig.ik(root: shoulder, target: hand, l1: 10.5, l2: 9.5, bend: bend)
                        let path = Rig.noodle(shoulder, arm.mid, arm.end)
                        b.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 4.4, lineCap: .round))
                        b.stroke(path, with: .color(.black.opacity(0.10)), style: StrokeStyle(lineWidth: 4.4, lineCap: .round))
                        let gr = CGRect(x: arm.end.x - 5, y: arm.end.y - 5, width: 10, height: 10)
                        b.fill(Path(ellipseIn: gr), with: .color(glove))
                        b.stroke(Path(ellipseIn: gr), with: .color(.black.opacity(0.16)), lineWidth: 1)
                    }

                    // Eyes only show when the shades slide down (thinking) or pop up (surprised)
                    let thinking = mood == .thinking
                    let surprised = expression == .surprised
                    let dy: CGFloat = shadeY + (thinking ? 5.5 : (surprised ? -7 : 0))
                    if thinking || surprised {
                        let ey: CGFloat = thinking ? 33.2 : 38.5
                        let lx = gaze.dx * 1.2
                        let ly: CGFloat = thinking ? -1.2 : -gaze.dy
                        for ex in [17.2, 29.6] as [CGFloat] {
                            b.fill(Path(ellipseIn: CGRect(x: ex - 3.3, y: ey - 3.3, width: 6.6, height: 6.6)), with: .color(.white))
                            b.fill(Path(ellipseIn: CGRect(x: ex + lx - 1.7, y: ey + ly - 1.7, width: 3.4, height: 3.6)), with: .color(ink))
                        }
                    }

                    b.fill(Path(ellipseIn: CGRect(x: 13.5, y: 45.5, width: 6.5, height: 3.8)), with: .color(blush.opacity(happy ? 0.7 : 0.42)))
                    b.fill(Path(ellipseIn: CGRect(x: 30.5, y: 46.5, width: 6, height: 3.6)), with: .color(blush.opacity(happy ? 0.7 : 0.42)))

                    // Mouth
                    let open = mood == .speaking ? CGFloat(abs(sin(time * 8.5))) * 0.8 + 0.2 : (expression == .yawn ? 1.0 : 0)
                    if open > 0 {
                        let h = 3.5 + open * 7
                        b.fill(Path(roundedRect: CGRect(x: 18.5, y: 51.5, width: 12, height: h), cornerRadius: 5.5), with: .color(ink.opacity(0.9)))
                        b.fill(Path(ellipseIn: CGRect(x: 21.5, y: 51.5 + h - 4.2, width: 6, height: 3.6)), with: .color(blush.opacity(0.9)))
                    } else if happy {
                        var grin = Path()
                        grin.move(to: CGPoint(x: 14.5, y: 50))
                        grin.addQuadCurve(to: CGPoint(x: 34.5, y: 50), control: CGPoint(x: 24.5, y: 67))
                        grin.closeSubpath()
                        b.fill(grin, with: .color(.white))
                        b.stroke(grin, with: .color(ink.opacity(0.85)), style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
                    } else {
                        b.stroke(Path { p in
                            p.move(to: CGPoint(x: 15.5, y: 51))
                            p.addQuadCurve(to: CGPoint(x: 33, y: 49.5), control: CGPoint(x: 25, y: 57.5))
                        }, with: .color(ink.opacity(0.85)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                        b.stroke(Path { p in
                            p.move(to: CGPoint(x: 33.6, y: 48.4)); p.addLine(to: CGPoint(x: 35, y: 50.6))
                        }, with: .color(ink.opacity(0.6)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                    }

                    // Mirror shades
                    b.drawLayer { sh in
                        sh.translateBy(x: 0, y: dy)
                        sh.translateBy(x: 23, y: 36)
                        sh.rotate(by: .degrees((thinking ? 7 : 0) + shadeTilt))
                        sh.translateBy(x: -23, y: -36)
                        sh.stroke(Path { p in p.move(to: CGPoint(x: 11.5, y: 35)); p.addLine(to: CGPoint(x: 7.5, y: 33.4)) },
                                  with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        sh.fill(Path(roundedRect: CGRect(x: 21.8, y: 33.6, width: 3.4, height: 2.4), cornerRadius: 1.1), with: .color(ink))
                        for lx in [11.0, 23.8] as [CGFloat] {
                            let lens = Path(roundedRect: CGRect(x: lx, y: 31, width: 11.6, height: 10.4), cornerRadius: 4.6)
                            sh.fill(lens, with: .linearGradient(Gradient(colors: [Color(red: 0.05, green: 0.04, blue: 0.12), Color(red: 0.26, green: 0.12, blue: 0.48)]),
                                                                startPoint: CGPoint(x: lx, y: 31), endPoint: CGPoint(x: lx + 11, y: 42)))
                            sh.fill(Path(roundedRect: CGRect(x: lx + 1.4, y: 37, width: 8.8, height: 1.5), cornerRadius: 0.75), with: .color(Color(red: 1.0, green: 0.55, blue: 0.35).opacity(0.55)))
                            sh.stroke(lens, with: .color(.white.opacity(0.28)), lineWidth: 1)
                            let sweep: CGFloat = mood == .searching ? CGFloat(sin(time * 3.4)) * 3.2 : gaze.dx * 1.3
                            var glint = Path()
                            glint.move(to: CGPoint(x: lx + 2.8 + sweep, y: 32.6))
                            glint.addLine(to: CGPoint(x: lx + 5.6 + sweep, y: 32.6))
                            glint.addLine(to: CGPoint(x: lx + 3.4 + sweep, y: 37))
                            glint.addLine(to: CGPoint(x: lx + 0.8 + sweep, y: 37))
                            glint.closeSubpath()
                            sh.fill(glint, with: .color(.white.opacity(0.6)))
                            if expression == .dizzy {
                                var sp = Path()
                                for k in 0...16 {
                                    let a = Double(k) / 16.0 * .pi * 3 + time * 9
                                    let r = 0.6 + Double(k) * 0.22
                                    let pt = CGPoint(x: lx + 5.8 + CGFloat(cos(a) * r), y: 36.2 + CGFloat(sin(a) * r))
                                    if k == 0 { sp.move(to: pt) } else { sp.addLine(to: pt) }
                                }
                                sh.stroke(sp, with: .color(.white.opacity(0.85)), lineWidth: 1.2)
                            }
                        }
                        if flash > 0.02 {
                            sh.fill(star(CGPoint(x: 31, y: 33), 6.5 * flash), with: .color(.white.opacity(Double(flash))))
                        }
                    }
                }

                // Twinkling stars near the horn tips
                let tw1 = 0.6 + 0.4 * CGFloat(sin(time * 3.1))
                let tw2 = 0.6 + 0.4 * CGFloat(sin(time * 2.3 + 1.7))
                let boost: CGFloat = happy ? 1.5 : 1.0
                g.fill(star(CGPoint(x: 66, y: 12), 4.6 * tw1 * boost), with: .color(gold.opacity(0.95)))
                g.fill(star(CGPoint(x: 84, y: 40), 3.6 * tw2 * boost), with: .color(.white.opacity(0.85)))
                if happy || mood == .speaking {
                    g.fill(star(CGPoint(x: 79, y: 22), 2.6 * tw1), with: .color(gold.opacity(0.8)))
                }
                if expression == .sleep || expression == .yawn {
                    let z = CGFloat((time * 0.7).truncatingRemainder(dividingBy: 1.0))
                    g.draw(Text("z").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundColor(.white.opacity(Double(1 - z))),
                           at: CGPoint(x: 62 + z * 8, y: 30 - z * 12))
                }
            }
        }
    }
}
