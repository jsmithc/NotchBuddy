import SwiftUI

/// Byte, the microchip critter. Rig: hopping/leaning package, eight pin legs that scurry or ripple like fingers,
/// and a screen that runs real "programs": boot sequence, spinner, radar, mic waveform, heart eyes, sleep cursor and zap.
/// Pose vector: 0 sx · 1 sy · 2 hop · 3 lean° · 4 scurry · 5 pin wave · 6 screen mode · 7 shake · 8 zap · 9 look
/// · 10 dx · 11 boot progress · 12 confetti
fileprivate func byteKey(sx: CGFloat = 1, sy: CGFloat = 1, hop: CGFloat = 0, lean: CGFloat = 0, scurry: CGFloat = 0, wave: CGFloat = 0,
                         screen: CGFloat = 0, shake: CGFloat = 0, zap: CGFloat = 0, look: CGFloat = 0, dx: CGFloat = 0,
                         boot: CGFloat = 0, confetti: CGFloat = 0) -> [CGFloat] {
    [sx, sy, hop, lean, scurry, wave, screen, shake, zap, look, dx, boot, confetti]
}

fileprivate func byteRnd(_ i: Int, _ s: Double) -> CGFloat {
    let v = sin(Double(i) * 12.9898 + s * 78.233) * 43758.5453
    return CGFloat(v - floor(v))
}

extension DefaultBuddyArtwork {

    fileprivate func bytePose() -> [CGFloat] {
        let t = time
        let b = CGFloat(sin(t * 2.0))
        let base = byteKey(sy: 1 + b * 0.012, wave: 0.12, screen: 0)

        if expression == .sleep {
            return byteKey(sy: 0.97, lean: 4, wave: 0, screen: 6)
        }
        switch mood {
        case .happy:
            let beat = Rig.fract(t / 0.5)
            let air = CGFloat(Rig.pulse(beat))
            let land = CGFloat(max(0, 1 - beat * 7))
            return byteKey(sx: 1 + land * 0.12 - air * 0.05, sy: 1 - land * 0.12 + air * 0.09, hop: air * 12, lean: CGFloat(sin(t * 6.3)) * 4, scurry: 1, wave: 1, screen: 5, confetti: 1)
        case .speaking:
            let k = CGFloat(Rig.kick(t * 3.4, attack: 0.25))
            return byteKey(sx: 1 + k * 0.03, sy: 1 - k * 0.04, hop: k * 2.5, wave: 0.5 + k * 0.4, screen: 0, look: CGFloat(sin(t * 1.3)) * 0.4)
        case .thinking:
            // Crunching: spinner on screen, pins drumming, a slight shiver
            return byteKey(sy: 1 + CGFloat(sin(t * 18)) * 0.01, lean: 2, wave: 0.55, screen: 2, shake: 0.25)
        case .searching:
            // Patrol: radar sweep, scuttling legs and side-to-side hops
            let dx = Rig.loop([[-6], [-6], [6], [6]], t / 2.8, snap: true)[0]
            return byteKey(hop: CGFloat(abs(sin(t * 7))) * 1.5, lean: dx * 0.6, scurry: 1, wave: 0.3, screen: 3, dx: dx)
        case .listening:
            // Mic mode: live waveform on screen, pins leaning in
            return byteKey(sy: 1.03, hop: 0.5, lean: -5, wave: 0.35, screen: 4)
        default:
            break
        }

        let c = t.truncatingRemainder(dividingBy: 20.0)
        guard let slot = Rig.slot(c, [(2, 2.6), (6, 3.0), (10, 3.4), (14, 2.6), (17.5, 2.6)]) else { return base }
        let p = slot.p
        let w = Rig.env(p, 0.1, 0.12)
        var clip = base
        switch slot.index {
        case 0:
            // Boot-up: jolts awake, boot bar wipes across, then the face pops in with a glitch
            clip = byteKey(sy: 1 + CGFloat(Rig.spring(p - 0.7, decay: 7, freq: 22)) * 0.08, wave: 0.2, screen: 1, shake: p < 0.2 ? 0.9 : 0.1, boot: CGFloat(p))
        case 1:
            // Finger-wave: pins ripple in sequence as if drumming, eyes twinkling
            clip = byteKey(lean: CGFloat(sin(p * .pi * 2)) * 1.5, wave: 1.0, screen: 0)
        case 2:
            // Power nap: screen dims to a blinking cursor, then jolts awake
            let wake = CGFloat(Rig.spring(p - 0.85, decay: 8, freq: 26)) * 0.07
            clip = byteKey(sy: (p < 0.85 ? 0.97 : 1) + wake, lean: 4 * CGFloat(Rig.pulse(p)), wave: 0, screen: p < 0.85 ? 6 : 0)
        case 3:
            // Static zap: lightning arcs pin to pin across the top, eyes go >_<
            clip = byteKey(sx: 1 + CGFloat(sin(t * 60)) * 0.015, hop: 0, wave: 0.8, screen: 7, shake: 0.8, zap: CGFloat(Rig.env(p, 0.12, 0.2)))
        default:
            // Look around: scuttles a couple of steps each way, eyes darting
            let dx = Rig.loop([[-5], [-5], [5], [5]], p * 1.1, snap: true)[0]
            clip = byteKey(hop: CGFloat(abs(sin(t * 9))) * 1.2, lean: dx * 0.8, scurry: 1, wave: 0.2, look: dx / 5, dx: dx)
        }
        return Rig.mix(base, clip, w)
    }

    var byteMicrochipCritter: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            let screenBG = Color(red: 0.05, green: 0.07, blue: 0.11)
            let tint: Color = {
                switch mood {
                case .thinking: return Color(red: 1.0, green: 0.7, blue: 0.2)
                case .happy: return Color(red: 0.4, green: 1.0, blue: 0.55)
                case .searching: return Color(red: 0.4, green: 0.9, blue: 1.0)
                default: return Color(red: 0.45, green: 0.95, blue: 0.95)
                }
            }()
            let pinMetal = Color(red: 0.86, green: 0.83, blue: 0.74)

            let pose = bytePose()
            let sx = pose[0], sy = pose[1], hop = pose[2], lean = Double(pose[3])
            let scurry = pose[4], wave = pose[5], screen = Int(pose[6].rounded())
            let shake = pose[7], zap = pose[8], look = pose[9], dx = pose[10], bootP = pose[11], confetti = pose[12]

            let shW: CGFloat = 52 - hop * 1.2
            context.fill(Path(ellipseIn: CGRect(x: 50 - shW / 2 + dx * 0.6, y: 87, width: shW, height: 6)), with: .color(.black.opacity(0.34)))

            let jitter = CGPoint(x: (byteRnd(1, floor(time * 40)) - 0.5) * 2.4 * shake, y: (byteRnd(2, floor(time * 40)) - 0.5) * 1.6 * shake)

            context.drawLayer { g in
                g.translateBy(x: dx + jitter.x, y: -hop + jitter.y)
                g.translateBy(x: 50, y: 88)
                g.rotate(by: .degrees(lean))
                g.scaleBy(x: sx, y: sy)
                g.translateBy(x: -50, y: -88)

                // Pin legs: scurry in alternation, or ripple outward like fingers
                for side in [-1.0, 1.0] as [CGFloat] {
                    for i in 0..<4 {
                        let ph = time * (scurry > 0.5 ? 11.0 : 7.0) - Double(i) * 0.95 + (side < 0 ? 0 : .pi)
                        let step = CGFloat(sin(ph)) * (scurry > 0.5 ? 3.0 : 0.5)
                        let rippleAng = sin(time * 7.5 - Double(i) * 0.9 + (side < 0 ? 0 : 0.5)) * Double(wave) * 26
                        let anchorX: CGFloat = side < 0 ? 18.5 : 81.5
                        let py: CGFloat = 38 + CGFloat(i) * 11 + step
                        g.drawLayer { pin in
                            pin.translateBy(x: anchorX, y: py + 3)
                            pin.rotate(by: .degrees(rippleAng * Double(side)))
                            let rect = CGRect(x: side < 0 ? -11.5 : -0.5, y: -3, width: 12, height: 6)
                            pin.fill(Path(roundedRect: rect, cornerRadius: 2.2), with: .color(pinMetal))
                            pin.fill(Path(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 2.2), cornerRadius: 1.1), with: .color(.white.opacity(0.35)))
                        }
                    }
                }

                // Package
                let pkg = Path(roundedRect: CGRect(x: 18, y: 24, width: 64, height: 62), cornerRadius: 11)
                g.fill(pkg, with: .linearGradient(Gradient(colors: [color, color.opacity(0.7)]), startPoint: CGPoint(x: 26, y: 24), endPoint: CGPoint(x: 74, y: 86)))
                g.stroke(pkg, with: .color(.white.opacity(0.22)), lineWidth: 1.2)
                var notch = Path()
                notch.addArc(center: CGPoint(x: 50, y: 24), radius: 6.5, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
                notch.closeSubpath()
                g.fill(notch, with: .color(screenBG.opacity(0.85)))
                let led = 0.5 + 0.5 * CGFloat(sin(time * (screen == 7 ? 30 : 4)))
                g.fill(Path(ellipseIn: CGRect(x: 23, y: 29, width: 4.4, height: 4.4)), with: .color(tint.opacity(0.35 + 0.6 * Double(led))))

                // Circuit traces carry data pulses while it works
                let traces: [[CGPoint]] = [
                    [CGPoint(x: 18, y: 41), CGPoint(x: 27, y: 41), CGPoint(x: 31, y: 45)],
                    [CGPoint(x: 82, y: 52), CGPoint(x: 73, y: 52), CGPoint(x: 69, y: 48)],
                    [CGPoint(x: 18, y: 63), CGPoint(x: 27, y: 63), CGPoint(x: 31, y: 67)],
                    [CGPoint(x: 82, y: 74), CGPoint(x: 73, y: 74), CGPoint(x: 69, y: 70)]
                ]
                let working = [2, 3, 4].contains(screen) || mood == .speaking
                for (idx, pts) in traces.enumerated() {
                    var tp = Path(); tp.move(to: pts[0]); for q in pts.dropFirst() { tp.addLine(to: q) }
                    g.stroke(tp, with: .color(tint.opacity(0.35)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
                    if working {
                        let f = (time * 1.6 + Double(idx) * 0.27).truncatingRemainder(dividingBy: 1.0) * 2.0
                        let a = f < 1 ? pts[0] : pts[1], bb = f < 1 ? pts[1] : pts[2]
                        let u = CGFloat(f < 1 ? f : f - 1)
                        g.fill(Path(ellipseIn: CGRect(x: a.x + (bb.x - a.x) * u - 1.6, y: a.y + (bb.y - a.y) * u - 1.6, width: 3.2, height: 3.2)), with: .color(tint))
                    }
                }

                // Screen
                let plate = CGRect(x: 29, y: 35, width: 42, height: 40)
                g.fill(Path(roundedRect: plate, cornerRadius: 7), with: .color(screenBG))
                g.stroke(Path(roundedRect: plate, cornerRadius: 7), with: .color(tint.opacity(0.28)), lineWidth: 1)

                g.drawLayer { sc in
                    sc.clip(to: Path(roundedRect: plate, cornerRadius: 7))
                    for sy2 in stride(from: 38.0, to: 74.0, by: 4.0) {
                        sc.stroke(Path { p in p.move(to: CGPoint(x: 31, y: sy2)); p.addLine(to: CGPoint(x: 69, y: sy2)) }, with: .color(.white.opacity(0.035)), lineWidth: 0.8)
                    }
                    func px(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ a: Double) {
                        sc.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: 1.2), with: .color(tint.opacity(a)))
                    }
                    let eyeY: CGFloat = 46
                    switch screen {
                    case 1:
                        // Boot: progress bar, then the face resolves out of glitch noise
                        if bootP < 0.55 {
                            sc.draw(Text("BOOT").font(.system(size: 7, weight: .heavy, design: .monospaced)).foregroundColor(tint.opacity(0.9)), at: CGPoint(x: 50, y: 48))
                            px(34, 56, 32, 4, 0.25)
                            px(34, 56, 32 * CGFloat(min(1, Double(bootP) / 0.5)), 4, 1)
                        } else {
                            let g2 = 1 - Double(bootP - 0.55) / 0.45
                            for i in 0..<9 {
                                let rx = 31 + byteRnd(i, floor(time * 24)) * 34, ry = 38 + byteRnd(i + 20, floor(time * 24)) * 32
                                px(rx, ry, 6 + byteRnd(i + 40, 1) * 8, 2, g2)
                            }
                            for ex in [38.0, 57.0] as [CGFloat] { px(ex + CGFloat(g2) * 3 * (byteRnd(5, floor(time * 30)) - 0.5) * 4, eyeY, 5.4, 10, 1 - g2 * 0.5) }
                            px(43, 65, 14, 2.8, 1 - g2)
                        }
                    case 2:
                        // Spinner: eight dots chasing, "thinking…" caption
                        for i in 0..<8 {
                            let a = Double(i) / 8.0 * .pi * 2 - time * 6
                            let head = (Double(i) / 8.0 - Rig.fract(time * 0.95)).truncatingRemainder(dividingBy: 1.0)
                            let fade = 0.2 + 0.8 * max(0, 1 - Rig.fract(-head))
                            px(50 + CGFloat(cos(a)) * 11 - 2.2, 53 + CGFloat(sin(a)) * 11 - 2.2, 4.4, 4.4, fade)
                        }
                    case 3:
                        // Radar: rotating sweep with a trailing wedge and a blinking contact
                        let a0 = time * 4.2
                        for k in 0..<8 {
                            let a = a0 - Double(k) * 0.12
                            sc.stroke(Path { p in p.move(to: CGPoint(x: 50, y: 55)); p.addLine(to: CGPoint(x: 50 + CGFloat(cos(a)) * 17, y: 55 + CGFloat(sin(a)) * 17)) },
                                      with: .color(tint.opacity(0.9 - Double(k) * 0.11)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                        }
                        sc.stroke(Path(ellipseIn: CGRect(x: 36, y: 41, width: 28, height: 28)), with: .color(tint.opacity(0.3)), lineWidth: 0.9)
                        sc.stroke(Path(ellipseIn: CGRect(x: 43, y: 48, width: 14, height: 14)), with: .color(tint.opacity(0.22)), lineWidth: 0.9)
                        let blip = 0.35 + 0.65 * max(0, sin(time * 4.2 - 0.5))
                        px(56, 46, 3.6, 3.6, blip)
                    case 4:
                        // Microphone waveform, mirrored bars reacting
                        for i in 0..<9 {
                            let h = 3 + abs(CGFloat(sin(time * 7.3 + Double(i) * 1.4) * cos(time * 3.1 + Double(i)))) * 20
                            px(32.5 + CGFloat(i) * 4.2, 55 - h / 2, 3, h, 0.9)
                        }
                    case 5:
                        // Heart eyes and a big pixel grin
                        for ex in [39.0, 61.0] as [CGFloat] {
                            let beat = 1 + 0.12 * CGFloat(sin(time * 12))
                            for (hx, hy) in [(-3, -2), (0, -2), (3, -2), (-4.5, 1), (-1.5, 1), (1.5, 1), (4.5, 1), (-3, 4), (0, 4), (3, 4), (0, 7)] as [(CGFloat, CGFloat)] {
                                sc.fill(Path(roundedRect: CGRect(x: ex + (hx - 1.7) * beat, y: 44 + (hy - 1.7) * beat, width: 3.4 * beat, height: 3.4 * beat), cornerRadius: 0.8), with: .color(Color(red: 1, green: 0.4, blue: 0.5)))
                            }
                        }
                        sc.stroke(Path { p in
                            p.move(to: CGPoint(x: 41, y: 63)); p.addLine(to: CGPoint(x: 45.5, y: 67.5)); p.addLine(to: CGPoint(x: 54.5, y: 67.5)); p.addLine(to: CGPoint(x: 59, y: 63))
                        }, with: .color(tint), style: StrokeStyle(lineWidth: 3, lineCap: .butt, lineJoin: .miter))
                    case 6:
                        // Sleep: dim cursor and drifting z's
                        let on = Rig.fract(time * 0.9) < 0.55
                        px(37, 62, 9, 3, on ? 0.9 : 0.12)
                        for i in 0..<2 {
                            let z = Rig.fract(time * 0.5 + Double(i) * 0.5)
                            sc.draw(Text("z").font(.system(size: 8 + CGFloat(z) * 3, weight: .heavy, design: .monospaced)).foregroundColor(tint.opacity(1 - z)),
                                    at: CGPoint(x: 54 + CGFloat(z) * 9, y: 52 - CGFloat(z) * 12))
                        }
                        for ex in [36.0, 55.0] as [CGFloat] { px(ex, eyeY + 6, 9, 2.4, 0.35) }
                    case 7:
                        // >_< static zap face
                        for (ex, dir) in [(40.0, 1.0), (60.0, -1.0)] as [(CGFloat, CGFloat)] {
                            sc.stroke(Path { p in
                                p.move(to: CGPoint(x: ex - 5 * dir, y: eyeY + 1)); p.addLine(to: CGPoint(x: ex + 3 * dir, y: eyeY + 5.5)); p.addLine(to: CGPoint(x: ex - 5 * dir, y: eyeY + 10))
                            }, with: .color(tint), style: StrokeStyle(lineWidth: 3, lineCap: .butt, lineJoin: .miter))
                        }
                        px(43, 65, 14, 2.8, 0.9)
                    default:
                        // Face
                        if expression == .dizzy {
                            for ex in [38.0, 57.0] as [CGFloat] {
                                px(ex, eyeY, 5, 5, 1); px(ex + 5, eyeY + 5, 5, 5, 1); px(ex - 5, eyeY + 5, 5, 5, 1); px(ex + 5, eyeY - 5, 5, 5, 1); px(ex - 5, eyeY - 5, 5, 5, 1)
                            }
                        } else if expression == .sleep || expression == .yawn {
                            for ex in [36.0, 55.0] as [CGFloat] { px(ex, eyeY + 4, 9, 2.4, 1) }
                        } else if mood == .happy || expression == .wink {
                            for (i, ex) in ([40.0, 60.0] as [CGFloat]).enumerated() {
                                if expression == .wink && i == 1 { px(ex - 4.5, eyeY + 3, 9, 2.6, 1); continue }
                                sc.stroke(Path { p in
                                    p.move(to: CGPoint(x: ex - 5.5, y: eyeY + 7)); p.addLine(to: CGPoint(x: ex, y: eyeY + 1.5)); p.addLine(to: CGPoint(x: ex + 5.5, y: eyeY + 7))
                                }, with: .color(tint), style: StrokeStyle(lineWidth: 3.4, lineCap: .butt, lineJoin: .miter))
                            }
                        } else {
                            let lx: CGFloat = look != 0 ? look * 5 : (mood == .thinking ? 3 : gaze.dx * 3.5 + CGFloat(sin(time * 0.9)) * 0.8)
                            let ly: CGFloat = mood == .thinking ? -3 : -gaze.dy * 2.5
                            let eh: CGFloat = blinking ? 2 : (mood == .listening || expression == .surprised ? 13 : 10)
                            for ex in [38.0, 57.0] as [CGFloat] { px(ex + lx, eyeY + ly + (10 - eh) / 2, 5.4, eh, 1) }
                        }
                        let my: CGFloat = 64
                        if expression == .yawn || expression == .surprised {
                            px(46, my - 2, 8, 8, 0.9)
                        } else if mood == .speaking {
                            for i in 0..<5 {
                                let bh = 2.5 + CGFloat(abs(sin(time * 9 + Double(i) * 1.1))) * 7
                                px(37 + CGFloat(i) * 5.8, my + 2 - bh / 2, 3.8, bh, 1)
                            }
                        } else if mood == .happy {
                            sc.stroke(Path { p in
                                p.move(to: CGPoint(x: 41, y: my - 1)); p.addLine(to: CGPoint(x: 45.5, y: my + 3.5)); p.addLine(to: CGPoint(x: 54.5, y: my + 3.5)); p.addLine(to: CGPoint(x: 59, y: my - 1))
                            }, with: .color(tint), style: StrokeStyle(lineWidth: 3, lineCap: .butt, lineJoin: .miter))
                        } else {
                            px(43, my + 1, 14, 2.8, 0.85)
                        }
                    }
                }

                // Static zap: a jagged arc leaping between the top pins
                if zap > 0.05 {
                    var arc = Path()
                    let n = 9
                    for i in 0...n {
                        let u = CGFloat(i) / CGFloat(n)
                        let pt = CGPoint(x: 12 + 76 * u, y: 20 - CGFloat(sin(Double(u) * .pi)) * 14 + (byteRnd(i, floor(time * 28)) - 0.5) * 9)
                        if i == 0 { arc.move(to: pt) } else { arc.addLine(to: pt) }
                    }
                    g.stroke(arc, with: .color(tint.opacity(0.35 * Double(zap))), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    g.stroke(arc, with: .color(.white.opacity(0.95 * Double(zap))), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                }

                // Confetti: pixel bits launched from the top, falling under gravity
                if confetti > 0.1 {
                    let cols: [Color] = [Color(red: 1, green: 0.5, blue: 0.6), tint, Color(red: 1, green: 0.85, blue: 0.3), .white]
                    for i in 0..<12 {
                        let u = Rig.fract(time * 0.8 + Double(i) / 12.0)
                        let vx = (byteRnd(i, 3) - 0.5) * 80
                        let x = 50 + vx * CGFloat(u)
                        let y = 26 - 46 * CGFloat(u) + 62 * CGFloat(u * u)
                        g.fill(Path(roundedRect: CGRect(x: x, y: y, width: 3, height: 3), cornerRadius: 0.6), with: .color(cols[i % 4].opacity(1 - u * u)))
                    }
                }
            }
        }
    }
}
