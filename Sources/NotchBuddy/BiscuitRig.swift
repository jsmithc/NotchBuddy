import SwiftUI

/// Biscuit, the cookie-head pup. Rig: squashable body, nodding/tilting head, two floppy ears with lag and flap,
/// stub tail with wag amplitude + speed, two front paws, and an IK hind leg that can scratch behind the ear.
/// Pose vector: 0 sx · 1 sy · 2 hop · 3 rot° · 4 head tilt° · 5 head drop · 6 ear lift° · 7 wag amp° · 8 wag Hz
/// · 9 pawL lift · 10 pawR lift · 11 scratch · 12 play-bow · 13 tongue · 14 shake · 15 look · 16 ear flap
fileprivate func biscuitKey(sx: CGFloat = 1, sy: CGFloat = 1, hop: CGFloat = 0, rot: CGFloat = 0, tilt: CGFloat = 0, drop: CGFloat = 0,
                            earLift: CGFloat = 0, wag: CGFloat = 14, hz: CGFloat = 5, pawL: CGFloat = 0, pawR: CGFloat = 0,
                            scratch: CGFloat = 0, bow: CGFloat = 0, tongue: CGFloat = 0, shake: CGFloat = 0, look: CGFloat = 0, flap: CGFloat = 0) -> [CGFloat] {
    [sx, sy, hop, rot, tilt, drop, earLift, wag, hz, pawL, pawR, scratch, bow, tongue, shake, look, flap]
}

extension DefaultBuddyArtwork {

    fileprivate func biscuitPose() -> [CGFloat] {
        let t = time
        let b = CGFloat(sin(t * 2.0))
        let base = biscuitKey(sx: 1 + b * 0.015, sy: 1 - b * 0.015, tilt: CGFloat(sin(t * 0.7)) * 2.5, wag: 12, hz: 4.6)

        if expression == .sleep {
            // Curled-up doze: head drooped, ears flat, tail still, tiny snore heave
            return biscuitKey(sx: 1.05 + b * 0.02, sy: 0.93 - b * 0.03, tilt: 9, drop: 5, earLift: -6, wag: 2, hz: 1)
        }

        switch mood {
        case .happy:
            // Zoomies: jump on every beat, ears streaming, tail propeller, tongue out
            let beat = Rig.fract(t / 0.55)
            let air = CGFloat(Rig.pulse(beat))
            let land = CGFloat(max(0, 1 - beat * 6))
            return biscuitKey(sx: 1 + land * 0.12 - air * 0.05, sy: 1 - land * 0.12 + air * 0.1, hop: air * 9, rot: CGFloat(sin(t * 11)) * 2, tilt: CGFloat(sin(t * 5.5)) * 6, drop: -air * 2, earLift: 10, wag: 40, hz: 14, pawL: air * 5, pawR: air * 5, tongue: 1, flap: 1)
        case .speaking:
            // Barks: head snaps up and back on each one, whole body rocks, ears flap
            let k = CGFloat(Rig.kick(t * 2.7, attack: 0.2))
            return biscuitKey(sx: 1 - k * 0.02, sy: 1 + k * 0.04, hop: k * 4.5, rot: -k * 1.5, tilt: -k * 4, drop: -k * 3.5, earLift: k * 8, wag: 26, hz: 9, pawL: k * 2, pawR: k * 2, flap: k)
        case .thinking:
            // Big head cock, one paw lifted, an ear perked, tail sweeping slowly
            return biscuitKey(tilt: 14 + CGFloat(sin(t * 0.9)) * 2, drop: -1, earLift: 12, wag: 9, hz: 1.4, pawR: 7, look: -0.5)
        case .searching:
            // Sniffing along the ground: nose bobbing, head sweeping, front paws stepping
            let sweep = Rig.loop([[-1], [-1], [1], [1]], t / 3.2, snap: true)[0]
            return biscuitKey(sy: 0.97, tilt: sweep * 6, drop: 6 + CGFloat(sin(t * 15)) * 1.1, earLift: 6, wag: 8, hz: 2.5, pawL: CGFloat(max(0, sin(t * 5))) * 3, pawR: CGFloat(max(0, sin(t * 5 + .pi))) * 3, look: sweep)
        case .listening:
            // Quizzical head cock with ears up, a soft hopeful wag
            let tune = CGFloat(sin(t * 2.6))
            return biscuitKey(sy: 1.04, tilt: -13 + tune * 1.5, drop: -1.5, earLift: 16, wag: 16, hz: 4, look: tune * 0.3)
        default:
            break
        }

        let c = t.truncatingRemainder(dividingBy: 26.0)
        guard let slot = Rig.slot(c, [(2, 3.4), (7, 2.8), (11.5, 3.4), (16, 3.6), (21, 3.2)]) else { return base }
        let p = slot.p
        let w = Rig.env(p, 0.14, 0.14)
        var clip = base
        switch slot.index {
        case 0:
            // Scratch behind the ear: head leans into it, eyes blissed out, leg a blur
            let e = CGFloat(Rig.env(p, 0.15, 0.15))
            clip = biscuitKey(rot: -1.5 * e, tilt: 10 * e, drop: 2 * e, earLift: -4, wag: 6, hz: 6, scratch: 1, tongue: 0.4)
        case 1:
            // Shake-off: a violent wobble that decays, ears whipping around
            let decay = CGFloat(exp(-Double(p) * 2.2))
            clip = biscuitKey(rot: CGFloat(sin(t * 38)) * 8 * decay, tilt: CGFloat(sin(t * 38 + 1)) * 8 * decay, earLift: 6, wag: 20, hz: 12, shake: decay, flap: 1.6 * decay)
        case 2:
            // Sniff-sniff then a pleased snort
            let sweep = CGFloat(sin(p * .pi * 3))
            clip = biscuitKey(sy: 0.97, tilt: sweep * 5, drop: 6 + CGFloat(sin(t * 15)) * 1.1, earLift: 6, wag: 8, hz: 2.5, look: sweep)
        case 3:
            // Sit pretty: sits tall, both paws up begging, head tilting with a hopeful tongue
            let e = CGFloat(Rig.env(p, 0.2, 0.2))
            clip = biscuitKey(sy: 1 + 0.05 * e, hop: CGFloat(abs(sin(t * 5))) * 1.5 * e, tilt: CGFloat(sin(t * 3)) * 6, earLift: 8, wag: 24, hz: 8, pawL: 13 * e, pawR: 13 * e, tongue: e)
        default:
            // Play-bow: chest to the floor, rear up, tail a blur, ready to pounce
            let e = CGFloat(Rig.env(p, 0.2, 0.2))
            clip = biscuitKey(sx: 1 + 0.06 * e, sy: 1 - 0.1 * e, hop: CGFloat(abs(sin(t * 7))) * 2 * e, drop: 7 * e, earLift: 10, wag: 34, hz: 13, bow: e, tongue: 0.8 * e)
        }
        return Rig.mix(base, clip, w)
    }

    var biscuitCookiePup: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            let ink = Color(red: 0.14, green: 0.09, blue: 0.08)
            let tongueC = Color(red: 1.0, green: 0.45, blue: 0.52)
            let cream = Color(red: 1.0, green: 0.95, blue: 0.84)
            let collar = Color(red: 0.88, green: 0.22, blue: 0.28)
            let gold = Color(red: 1.0, green: 0.8, blue: 0.28)

            let pose = biscuitPose()
            let sx = pose[0], sy = pose[1], hop = pose[2]
            let rot = Double(pose[3]), tilt = Double(pose[4]), drop = pose[5]
            let earLift = Double(pose[6]), wag = Double(pose[7]), hz = Double(pose[8])
            let pawL = pose[9], pawR = pose[10], scratch = pose[11], bow = pose[12]
            let tongue = pose[13], look = pose[15], flap = Double(pose[16])

            let shW: CGFloat = 56 - hop * 0.8
            context.fill(Path(ellipseIn: CGRect(x: 50 - shW / 2, y: 86, width: shW, height: 7)), with: .color(.black.opacity(0.34)))

            context.drawLayer { g in
                g.translateBy(x: 0, y: -hop)
                g.translateBy(x: 50, y: 88)
                g.rotate(by: .degrees(rot))
                g.scaleBy(x: sx, y: sy)
                g.translateBy(x: -50, y: -88)

                // Tail: wags from the base; raised high in a play-bow
                g.drawLayer { tl in
                    tl.translateBy(x: 69, y: 76 - bow * 6)
                    tl.rotate(by: .degrees(-25 - Double(bow) * 40 + sin(time * hz * 1.0) * wag))
                    tl.fill(Path(roundedRect: CGRect(x: -3.5, y: -17, width: 7, height: 18), cornerRadius: 3.5), with: .color(color.opacity(0.9)))
                    tl.fill(Path(ellipseIn: CGRect(x: -3.5, y: -19, width: 7, height: 7)), with: .color(cream.opacity(0.9)))
                }

                // Haunches, body, bib
                g.fill(Path(ellipseIn: CGRect(x: 23, y: 66, width: 20, height: 22)), with: .color(color.opacity(0.82)))
                g.fill(Path(ellipseIn: CGRect(x: 57, y: 66, width: 20, height: 22)), with: .color(color.opacity(0.82)))
                g.fill(Path(roundedRect: CGRect(x: 29, y: 52, width: 42, height: 36), cornerRadius: 19),
                       with: .linearGradient(Gradient(colors: [color, color.opacity(0.76)]), startPoint: CGPoint(x: 36, y: 52), endPoint: CGPoint(x: 64, y: 88)))
                g.fill(Path(ellipseIn: CGRect(x: 39, y: 60, width: 22, height: 26)), with: .color(cream.opacity(0.72)))

                // IK hind leg scratching behind the ear
                if scratch > 0.05 {
                    let hip = CGPoint(x: 66, y: 76)
                    let jitter = CGPoint(x: CGFloat(sin(time * 34)) * 2.2, y: CGFloat(cos(time * 34)) * 3.0)
                    let target = Rig.lerp(CGPoint(x: 66, y: 86), CGPoint(x: 73 + jitter.x, y: 42 + jitter.y), Double(scratch))
                    let leg = Rig.ik(root: hip, target: target, l1: 19, l2: 19, bend: -1)
                    let lp = Rig.noodle(hip, leg.mid, leg.end)
                    g.stroke(lp, with: .color(color.opacity(0.92)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    g.fill(Path(ellipseIn: CGRect(x: leg.end.x - 5, y: leg.end.y - 3.5, width: 10, height: 7)), with: .color(cream))
                }

                // Front paws: tippy-taps, begging paws raised, or stretched forward in a bow
                let spread = bow * 7
                for (i, px) in [33.0, 54.0].enumerated() {
                    let lift = i == 0 ? pawL : pawR
                    let begging = lift > 8
                    let c = begging
                        ? CGPoint(x: px + 6.5 + (i == 0 ? 3 : -3), y: 70 - (lift - 8) * 1.2)
                        : CGPoint(x: px + 6.5 + (i == 0 ? -spread : spread), y: 85 - lift)
                    if begging {
                        g.stroke(Path { p in p.move(to: CGPoint(x: px + 6.5, y: 66)); p.addLine(to: c) }, with: .color(color), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    }
                    g.fill(Path(ellipseIn: CGRect(x: c.x - 6.5, y: c.y - 4, width: 13, height: 8)), with: .color(cream))
                    g.stroke(Path(ellipseIn: CGRect(x: c.x - 6.5, y: c.y - 4, width: 13, height: 8)), with: .color(color.opacity(0.5)), lineWidth: 1)
                }

                // Collar with a bone tag that swings against the motion
                g.fill(Path(roundedRect: CGRect(x: 34, y: 61 + drop * 0.5, width: 32, height: 5), cornerRadius: 2.5), with: .color(collar))
                let tagSwing = CGFloat(sin(time * 3.1)) * 1.4 - CGFloat(rot) * 0.4
                g.fill(Path(roundedRect: CGRect(x: 46 + tagSwing, y: 65 + drop * 0.5, width: 8, height: 5), cornerRadius: 2.5), with: .color(gold))

                // Head
                g.drawLayer { h in
                    h.translateBy(x: 0, y: drop)
                    h.translateBy(x: 50, y: 46)
                    h.rotate(by: .degrees(tilt))
                    h.translateBy(x: -50, y: -46)

                    let head = Path(ellipseIn: CGRect(x: 22, y: 20, width: 56, height: 47))
                    h.fill(head, with: .linearGradient(Gradient(colors: [color, color.opacity(0.86)]), startPoint: CGPoint(x: 34, y: 20), endPoint: CGPoint(x: 66, y: 67)))
                    h.stroke(head, with: .color(.white.opacity(0.14)), lineWidth: 1)
                    for (cx, cy, r) in [(35.0, 29.0, 2.6), (62.0, 26.0, 2.2), (68.0, 36.0, 1.9), (44.0, 24.0, 1.7)] as [(CGFloat, CGFloat, CGFloat)] {
                        h.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 1.7)), with: .color(.black.opacity(0.26)))
                    }
                    h.fill(Path(ellipseIn: CGRect(x: 36, y: 44, width: 28, height: 20)), with: .color(cream.opacity(0.82)))

                    if tongue > 0.05 {
                        let pant = CGFloat(abs(sin(time * 8.5))) * 3.2 * tongue
                        h.fill(Path(roundedRect: CGRect(x: 45, y: 58, width: 10, height: 5 + 3 * tongue + pant), cornerRadius: 5), with: .color(tongueC))
                        h.stroke(Path { p in p.move(to: CGPoint(x: 50, y: 59)); p.addLine(to: CGPoint(x: 50, y: 62 + pant)) }, with: .color(.black.opacity(0.18)), lineWidth: 0.9)
                    }

                    // Floppy ears with lag, lift and flap (the scratching side is pressed back)
                    for (ex, side) in [(27.0, -1.0), (73.0, 1.0)] as [(CGFloat, CGFloat)] {
                        let lag = sin(time * 2.0 - 0.6) * 6 + flap * sin(time * 24 + Double(side)) * 14
                        let pressed = (scratch > 0.1 && side > 0) ? 18.0 * Double(scratch) : 0
                        h.drawLayer { e in
                            e.translateBy(x: ex, y: 27)
                            e.rotate(by: .degrees(Double(-side) * (13 + earLift) + lag + pressed * Double(side)))
                            let ear = Path(roundedRect: CGRect(x: -8, y: -3, width: 16, height: 33), cornerRadius: 8)
                            e.fill(ear, with: .color(color))
                            e.fill(ear, with: .linearGradient(Gradient(colors: [.black.opacity(0.30), .black.opacity(0.46)]), startPoint: CGPoint(x: 0, y: -3), endPoint: CGPoint(x: 0, y: 30)))
                            e.fill(Path(roundedRect: CGRect(x: -4.5 * side - 1.2, y: 1, width: 2.4, height: 18), cornerRadius: 1.2), with: .color(.white.opacity(0.18)))
                        }
                    }

                    var gz = gaze
                    gz.dx = look != 0 ? look : gaze.dx
                    let bliss = scratch > 0.4
                    let face = DefaultBuddyArtwork(kind: kind, color: color, mood: mood, blinking: blinking || bliss, time: time, gaze: gz,
                                                   expression: bliss && expression == .normal ? .sleep : expression)
                    face.drawSleekCompanionFace(in: &h, cx: 50, eyeY: 41, mouthY: 55, ink: ink, pupNose: true, eyeScale: 0.95)
                }
            }
        }
    }
}
