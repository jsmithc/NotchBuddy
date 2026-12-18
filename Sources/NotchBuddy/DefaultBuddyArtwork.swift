import SwiftUI

/// Shared silhouette proportions keep the full companion and 13pt button recognizably related.
enum BuddySilhouette {
    static func path(_ name: String) -> Path {
        var p = Path()
        switch name {
        case "cat":
            p.move(to: CGPoint(x: 4, y: 12)); p.addQuadCurve(to: CGPoint(x: 4, y: 3), control: CGPoint(x: 2, y: 1))
            p.addLine(to: CGPoint(x: 9, y: 7)); p.addQuadCurve(to: CGPoint(x: 15, y: 7), control: CGPoint(x: 12, y: 6))
            p.addLine(to: CGPoint(x: 20, y: 3)); p.addQuadCurve(to: CGPoint(x: 20, y: 12), control: CGPoint(x: 22, y: 1))
            p.addCurve(to: CGPoint(x: 4, y: 12), control1: CGPoint(x: 23, y: 26), control2: CGPoint(x: 1, y: 26)); p.closeSubpath()
        case "dog":
            p.move(to: CGPoint(x: 7, y: 6)); p.addQuadCurve(to: CGPoint(x: 17, y: 6), control: CGPoint(x: 12, y: 3))
            p.addCurve(to: CGPoint(x: 21, y: 17), control1: CGPoint(x: 23, y: 4), control2: CGPoint(x: 25, y: 19))
            p.addLine(to: CGPoint(x: 19, y: 15)); p.addCurve(to: CGPoint(x: 5, y: 15), control1: CGPoint(x: 19, y: 24), control2: CGPoint(x: 5, y: 24))
            p.addCurve(to: CGPoint(x: 7, y: 6), control1: CGPoint(x: -4, y: 25), control2: CGPoint(x: 1, y: 3)); p.closeSubpath()
        case "moon":
            // Chubby crescent, bulge on the left
            let outer = Path(ellipseIn: CGRect(x: 2, y: 2, width: 20, height: 20))
            let inner = Path(ellipseIn: CGRect(x: 9.8, y: 3.6, width: 14.4, height: 14.4))
            p = outer.subtracting(inner)
        case "ghost":
            p.move(to: CGPoint(x: 3, y: 13)); p.addCurve(to: CGPoint(x: 21, y: 13), control1: CGPoint(x: 3, y: -2), control2: CGPoint(x: 21, y: -2))
            p.addQuadCurve(to: CGPoint(x: 20, y: 22), control: CGPoint(x: 22, y: 19))
            p.addQuadCurve(to: CGPoint(x: 15, y: 20), control: CGPoint(x: 18, y: 18))
            p.addQuadCurve(to: CGPoint(x: 10, y: 22), control: CGPoint(x: 12, y: 25))
            p.addQuadCurve(to: CGPoint(x: 5, y: 20), control: CGPoint(x: 7, y: 18))
            p.addQuadCurve(to: CGPoint(x: 3, y: 13), control: CGPoint(x: 2, y: 24)); p.closeSubpath()
        case "robot":
            p.addRoundedRect(in: CGRect(x: 3, y: 7, width: 18, height: 14), cornerSize: CGSize(width: 4, height: 4))
            p.addRoundedRect(in: CGRect(x: 11, y: 3, width: 2, height: 6), cornerSize: CGSize(width: 1, height: 1))
            p.addEllipse(in: CGRect(x: 9.5, y: 1, width: 5, height: 5))
        case "drake":
            // Round drake head with two swept horns
            p.move(to: CGPoint(x: 6, y: 2)); p.addQuadCurve(to: CGPoint(x: 9.5, y: 9), control: CGPoint(x: 4.5, y: 6.5))
            p.addLine(to: CGPoint(x: 5.5, y: 10)); p.closeSubpath()
            p.move(to: CGPoint(x: 18, y: 2)); p.addQuadCurve(to: CGPoint(x: 14.5, y: 9), control: CGPoint(x: 19.5, y: 6.5))
            p.addLine(to: CGPoint(x: 18.5, y: 10)); p.closeSubpath()
            p.addEllipse(in: CGRect(x: 3, y: 7, width: 18, height: 15))
        case "owl":
            // Ear-tufted owl: pointed tufts, egg body
            p.move(to: CGPoint(x: 5, y: 2.5)); p.addLine(to: CGPoint(x: 10, y: 6.5)); p.addLine(to: CGPoint(x: 14, y: 6.5))
            p.addLine(to: CGPoint(x: 19, y: 2.5)); p.addLine(to: CGPoint(x: 20, y: 11))
            p.addCurve(to: CGPoint(x: 12, y: 22.5), control1: CGPoint(x: 20.5, y: 18), control2: CGPoint(x: 17, y: 22.5))
            p.addCurve(to: CGPoint(x: 4, y: 11), control1: CGPoint(x: 7, y: 22.5), control2: CGPoint(x: 3.5, y: 18))
            p.closeSubpath()
        default:
            p.addEllipse(in: CGRect(x: 3, y: 3, width: 18, height: 18))
        }
        return p
    }
}

/// Bespoke, articulated 120fps vector renderers for all 7 built-in NotchBuddy styles.
/// Every companion has its own multi-part skeletal animation rather than generic bobbing.
/// Short-lived facial expressions layered over the mood (idle routines and reactions).
enum PetExpression: Equatable { case normal, yawn, sleep, wink, surprised, dizzy }

struct DefaultBuddyArtwork: View {
    let kind: BuddyPetKind
    let color: Color
    let mood: BuddyMood
    let blinking: Bool
    let time: Double
    /// Where the pet is looking, -1...1 on each axis (+dy is up). Usually the cursor.
    var gaze: CGVector = .zero
    var expression: PetExpression = .normal

    var body: some View {
        switch kind {
        case .drake:
            emberPocketDrake
        case .owl:
            noxMoonOwl
        case .moon:
            nightnotchMoon
        case .orb:
            pipPlasmaCore
        case .cat:
            mochiSakuraCat
        case .pup:
            biscuitCookiePup
        case .spirit:
            bloopPlanktonJelly
        case .bot:
            byteMicrochipCritter
        }
    }

    // MARK: - 3. Pip — Living Liquid Plasma Orb with Counter-Rotating Energy Arcs & Acoustic Ripples

    private var pipPlasmaCore: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            let cx: CGFloat = 50, cy: CGFloat = 54
            let ink = Color(red: 0.08, green: 0.06, blue: 0.14)
            let asleep = expression == .sleep
            let energy: Double = asleep ? 0.35 : (mood == .searching ? 2.2 : (mood == .thinking ? 1.5 : 1.0))

            // Orbit rings: one tilted ellipse in front, one behind, spinning faster while working.
            for ring in 0..<2 {
                let dir: Double = ring == 0 ? 1.0 : -1.3
                let angle = time * 1.1 * energy * dir
                let rx: CGFloat = ring == 0 ? 44 : 38
                let ry: CGFloat = ring == 0 ? 14 : 11
                var arc = Path()
                for i in 0...28 {
                    let th = angle + Double(i) / 28.0 * .pi * 0.8
                    let pt = CGPoint(x: cx + CGFloat(cos(th)) * rx, y: cy + 4 + CGFloat(sin(th)) * ry - CGFloat(ring) * 6)
                    if i == 0 { arc.move(to: pt) } else { arc.addLine(to: pt) }
                }
                context.stroke(arc, with: .color(color.opacity(asleep ? 0.18 : (ring == 0 ? 0.5 : 0.3))), style: StrokeStyle(lineWidth: ring == 0 ? 2.2 : 1.5, lineCap: .round))
            }

            // Voice ripples while replying.
            if mood == .speaking {
                let p = (time * 1.4).truncatingRemainder(dividingBy: 1.0)
                let r = 30 + CGFloat(p) * 18
                context.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(color.opacity((1.0 - p) * 0.55)), lineWidth: 1.8)
            }

            // Antenna sprout: lags behind the body and leans toward what Pip looks at.
            let sway = CGFloat(sin(time * 2.1 - 0.6)) * (asleep ? 1.5 : 4.5) + gaze.dx * 5
            let tip = CGPoint(x: cx + 4 + sway, y: 12 + CGFloat(cos(time * 2.1)) * 1.5 - gaze.dy * 2)
            var stem = Path()
            stem.move(to: CGPoint(x: cx + 2, y: cy - 27))
            stem.addQuadCurve(to: tip, control: CGPoint(x: cx + 1 + sway * 0.2, y: 20))
            context.stroke(stem, with: .color(color.opacity(0.9)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            let glow = asleep ? 0.35 : 0.75 + 0.25 * sin(time * 3.2)
            context.fill(Path(ellipseIn: CGRect(x: tip.x - 6, y: tip.y - 6, width: 12, height: 12)), with: .color(color.opacity(0.25 * glow)))
            context.fill(Path(ellipseIn: CGRect(x: tip.x - 3.6, y: tip.y - 3.6, width: 7.2, height: 7.2)), with: .radialGradient(Gradient(colors: [.white, color]), center: CGPoint(x: tip.x - 1, y: tip.y - 1), startRadius: 0, endRadius: 4.5))

            // Body: a soft gel orb with a gentle, slow wobble (cleaner silhouette than before).
            var blob = Path()
            let steps = 32
            var pts: [CGPoint] = []
            let wobbleAmp = asleep ? 0.6 : (mood == .speaking ? 1.8 : 1.1)
            for i in 0..<steps {
                let theta = Double(i) / Double(steps) * .pi * 2.0
                let wobble = (sin(theta * 3.0 + time * 2.2) + cos(theta * 2.0 - time * 1.7) * 0.8) * wobbleAmp
                let rx = 31.0 + wobble, ry = 29.0 + wobble
                pts.append(CGPoint(x: cx + CGFloat(cos(theta) * rx), y: cy + CGFloat(sin(theta) * ry)))
            }
            blob.move(to: CGPoint(x: (pts[steps - 1].x + pts[0].x) * 0.5, y: (pts[steps - 1].y + pts[0].y) * 0.5))
            for i in 0..<steps {
                let cur = pts[i], nxt = pts[(i + 1) % steps]
                blob.addQuadCurve(to: CGPoint(x: (cur.x + nxt.x) * 0.5, y: (cur.y + nxt.y) * 0.5), control: cur)
            }
            blob.closeSubpath()
            context.fill(blob, with: .radialGradient(Gradient(colors: [.white.opacity(0.95), color, color.opacity(0.62)]), center: CGPoint(x: cx - 9, y: cy - 12), startRadius: 3, endRadius: 38))
            // Darker underside and a thin rim so Pip reads as round on any background.
            context.drawLayer { layer in
                layer.clip(to: blob)
                layer.fill(Path(ellipseIn: CGRect(x: cx - 36, y: cy + 8, width: 72, height: 40)), with: .color(ink.opacity(0.16)))
            }
            context.stroke(blob, with: .color(.white.opacity(0.22)), lineWidth: 1.0)

            // Inner plasma swirl and a crisp specular highlight.
            let swirlX = cx + CGFloat(cos(time * 1.3 * energy)) * 8
            let swirlY = cy + 16 + CGFloat(sin(time * 1.7 * energy)) * 3
            context.fill(Path(ellipseIn: CGRect(x: swirlX - 10, y: swirlY - 5, width: 20, height: 10)), with: .color(.white.opacity(0.09)))
            context.fill(Path(ellipseIn: CGRect(x: cx - 21, y: cy - 22, width: 13, height: 8)), with: .color(.white.opacity(0.55)))
            context.fill(Path(ellipseIn: CGRect(x: cx - 6, y: cy - 25, width: 4, height: 4)), with: .color(.white.opacity(0.6)))

            // Cheeks: warmer when happy or just petted.
            let blush = mood == .happy ? 0.55 : 0.28
            for bx in [cx - 19.0, cx + 13.0] {
                context.fill(Path(ellipseIn: CGRect(x: bx + gaze.dx * 2, y: cy + 5, width: 6, height: 3.6)), with: .color(Color(red: 1, green: 0.45, blue: 0.6).opacity(blush)))
            }

            drawSleekCompanionFace(in: &context, cx: cx, eyeY: cy - 4, mouthY: cy + 8, ink: ink, eyeScale: 1.15)
        }
    }

    // MARK: - Shared Sleek Companion Face Helper (Pip, Mochi, Biscuit, Bloop)

    func drawSleekCompanionFace(
        in context: inout GraphicsContext,
        cx: CGFloat,
        eyeY: CGFloat,
        mouthY: CGFloat,
        ink: Color,
        catNose: Bool = false,
        pupNose: Bool = false,
        eyeScale: CGFloat = 1.0
    ) {
        // Eyes follow the gaze (usually the cursor); working moods add their own glances.
        let drift = mood == .searching ? CGFloat(sin(time * 4.5)) * 3.5 : (mood == .thinking ? CGFloat(sin(time * 1.6)) * 2.2 : 0)
        let look = drift + gaze.dx * 4.0
        let lookY: CGFloat = mood == .thinking ? -2.5 : -gaze.dy * 3.0
        let wide: CGFloat = mood == .listening || expression == .surprised ? 1.2 : 1.0

        for (i, ex) in [cx - 11.0 * eyeScale, cx + 11.0 * eyeScale].enumerated() {
            if expression == .sleep || (expression == .yawn) {
                context.stroke(Path { p in
                    p.move(to: CGPoint(x: ex - 4.5, y: eyeY))
                    p.addQuadCurve(to: CGPoint(x: ex + 4.5, y: eyeY), control: CGPoint(x: ex, y: eyeY + 3.5))
                }, with: .color(ink), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                continue
            }
            if expression == .wink && i == 1 {
                context.stroke(Path { p in
                    p.move(to: CGPoint(x: ex - 4.5, y: eyeY + 1))
                    p.addQuadCurve(to: CGPoint(x: ex + 4.5, y: eyeY + 1), control: CGPoint(x: ex, y: eyeY - 4))
                }, with: .color(ink), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                continue
            }
            if expression == .dizzy {
                var spiral = Path()
                for k in 0...18 {
                    let th = Double(k) / 18.0 * .pi * 3.0 + time * 9.0
                    let r = 1.0 + Double(k) * 0.22
                    let pt = CGPoint(x: ex + CGFloat(cos(th) * r), y: eyeY + CGFloat(sin(th) * r))
                    if k == 0 { spiral.move(to: pt) } else { spiral.addLine(to: pt) }
                }
                context.stroke(spiral, with: .color(ink), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                continue
            }
            if mood == .happy {
                context.stroke(Path { p in
                    p.move(to: CGPoint(x: ex - 4.5, y: eyeY + 2.0))
                    p.addQuadCurve(to: CGPoint(x: ex + 4.5, y: eyeY + 2.0), control: CGPoint(x: ex, y: eyeY - 5.0))
                }, with: .color(ink), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
            } else {
                let eh: CGFloat = blinking ? 1.6 : 9.6 * eyeScale * wide
                let ew: CGFloat = ((catNose && mood == .searching) ? 5.6 : 7.6) * eyeScale * (blinking ? 1 : wide)
                let ey = eyeY + (blinking ? 0 : lookY)
                context.fill(Path(roundedRect: CGRect(x: ex + look - ew * 0.5, y: ey - eh * 0.5, width: ew, height: eh), cornerRadius: ew * 0.48), with: .color(ink))
                if !blinking {
                    context.fill(Path(ellipseIn: CGRect(x: ex + look - 1.2 + gaze.dx, y: ey - 3.0 * eyeScale, width: 2.8 * eyeScale, height: 2.8 * eyeScale)), with: .color(.white.opacity(0.92)))
                }
            }
        }

        if catNose {
            var nose = Path()
            nose.move(to: CGPoint(x: cx - 2.4, y: mouthY - 4.5))
            nose.addLine(to: CGPoint(x: cx + 2.4, y: mouthY - 4.5))
            nose.addLine(to: CGPoint(x: cx, y: mouthY - 1.8))
            nose.closeSubpath()
            context.fill(nose, with: .color(ink.opacity(0.75)))
        } else if pupNose {
            context.fill(Path(ellipseIn: CGRect(x: cx - 3.6, y: mouthY - 5.5, width: 7.2, height: 5.0)), with: .color(ink.opacity(0.85)))
        }

        // Mouth ONLY animates talking while streaming text!
        if expression == .yawn {
            context.fill(Path(ellipseIn: CGRect(x: cx - 4.5, y: mouthY - 2.0, width: 9.0, height: 8.5)), with: .color(ink.opacity(0.84)))
        } else if expression == .sleep {
            context.fill(Path(ellipseIn: CGRect(x: cx - 2.0, y: mouthY + 0.5, width: 4.0, height: 2.6)), with: .color(ink.opacity(0.6)))
        } else if expression == .surprised || expression == .dizzy {
            context.stroke(Path(ellipseIn: CGRect(x: cx - 3.0, y: mouthY - 0.5, width: 6.0, height: 6.0)), with: .color(ink.opacity(0.82)), lineWidth: 2.0)
        } else if mood == .speaking {
            let openH = 3.2 + CGFloat(abs(sin(time * 8.5))) * 4.5
            context.fill(Path(ellipseIn: CGRect(x: cx - 4.0, y: mouthY - 1.0, width: 8.0, height: openH)), with: .color(ink.opacity(0.84)))
        } else if mood == .thinking || mood == .searching {
            context.fill(Path(ellipseIn: CGRect(x: cx - 2.6, y: mouthY, width: 5.2, height: 4.5)), with: .color(ink.opacity(0.68)))
        } else {
            context.stroke(Path { p in
                p.move(to: CGPoint(x: cx - 6.0, y: mouthY + 0.5))
                p.addQuadCurve(to: CGPoint(x: cx + 6.0, y: mouthY + 0.5), control: CGPoint(x: cx, y: mouthY + (mood == .happy ? 7.5 : 5.2)))
            }, with: .color(ink.opacity(0.82)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        }
    }
}
