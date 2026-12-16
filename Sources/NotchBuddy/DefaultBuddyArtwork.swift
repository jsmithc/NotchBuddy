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
        case "eva02":
            // Clean angular Evangelion Unit-02 helmet silhouette with twin V-fins and jaw
            p.move(to: CGPoint(x: 12, y: 2.2))
            p.addLine(to: CGPoint(x: 14.6, y: 6.4))
            p.addLine(to: CGPoint(x: 19.6, y: 3.4))
            p.addLine(to: CGPoint(x: 20.5, y: 11.5))
            p.addLine(to: CGPoint(x: 18.2, y: 18.4))
            p.addLine(to: CGPoint(x: 12, y: 22.0))
            p.addLine(to: CGPoint(x: 5.8, y: 18.4))
            p.addLine(to: CGPoint(x: 3.5, y: 11.5))
            p.addLine(to: CGPoint(x: 4.4, y: 3.4))
            p.addLine(to: CGPoint(x: 9.4, y: 6.4))
            p.closeSubpath()
        case "shinji":
            // Clean chibi anime hair + rounded face silhouette
            p.move(to: CGPoint(x: 12, y: 3.0))
            p.addCurve(to: CGPoint(x: 20.8, y: 11.4), control1: CGPoint(x: 17.8, y: 3.0), control2: CGPoint(x: 21.4, y: 6.8))
            p.addQuadCurve(to: CGPoint(x: 19.2, y: 16.0), control: CGPoint(x: 21.5, y: 14.5))
            p.addCurve(to: CGPoint(x: 4.8, y: 16.0), control1: CGPoint(x: 18.5, y: 22.6), control2: CGPoint(x: 5.5, y: 22.6))
            p.addQuadCurve(to: CGPoint(x: 3.2, y: 11.4), control: CGPoint(x: 2.5, y: 14.5))
            p.addCurve(to: CGPoint(x: 12, y: 3.0), control1: CGPoint(x: 2.6, y: 6.8), control2: CGPoint(x: 6.2, y: 3.0))
            p.closeSubpath()
        default:
            p.addEllipse(in: CGRect(x: 3, y: 3, width: 18, height: 18))
        }
        return p
    }
}

struct DefaultBuddyArtwork: View {
    let kind: BuddyPetKind
    let color: Color
    let mood: BuddyMood
    let blinking: Bool
    let time: Double

    var body: some View {
        switch kind {
        case .eva02:
            eva02WithAsuka
        case .shinji:
            miniShinji
        default:
            classicCompanion
        }
    }

    // MARK: - Evangelion Unit-02 with Chibi Asuka perched on its shoulder

    private var eva02WithAsuka: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)

            let evaRed = Color(red: 0.87, green: 0.14, blue: 0.19)
            let evaDarkRed = Color(red: 0.58, green: 0.07, blue: 0.12)
            let evaOrange = Color(red: 0.98, green: 0.52, blue: 0.12)
            let armorWhite = Color(red: 0.95, green: 0.96, blue: 0.99)
            let gunmetal = Color(red: 0.14, green: 0.15, blue: 0.19)
            let visorGreen = mood == .searching
                ? Color(red: 0.22, green: 1.00, blue: 0.78)
                : (mood == .thinking ? Color(red: 1.00, green: 0.80, blue: 0.22) : Color(red: 0.25, green: 0.98, blue: 0.48))

            // 1. EVA-02 Armored Pylon Shoulders (shift slightly left so Asuka perches cleanly on right shoulder!)
            var leftPylon = Path()
            leftPylon.move(to: CGPoint(x: 10, y: 74))
            leftPylon.addLine(to: CGPoint(x: 16, y: 48))
            leftPylon.addLine(to: CGPoint(x: 28, y: 54))
            leftPylon.addLine(to: CGPoint(x: 26, y: 84))
            leftPylon.addLine(to: CGPoint(x: 12, y: 84))
            leftPylon.closeSubpath()
            context.fill(leftPylon, with: .linearGradient(Gradient(colors: [evaRed, evaDarkRed]), startPoint: CGPoint(x: 10, y: 48), endPoint: CGPoint(x: 26, y: 84)))
            context.fill(Path(roundedRect: CGRect(x: 14, y: 54, width: 7, height: 4), cornerRadius: 1.5), with: .color(armorWhite))

            var rightShoulder = Path()
            rightShoulder.move(to: CGPoint(x: 56, y: 68))
            rightShoulder.addLine(to: CGPoint(x: 84, y: 65))
            rightShoulder.addLine(to: CGPoint(x: 88, y: 86))
            rightShoulder.addLine(to: CGPoint(x: 54, y: 86))
            rightShoulder.closeSubpath()
            context.fill(rightShoulder, with: .linearGradient(Gradient(colors: [evaRed, evaDarkRed]), startPoint: CGPoint(x: 56, y: 65), endPoint: CGPoint(x: 86, y: 86)))
            // White shoulder trim stripe
            context.fill(Path(roundedRect: CGRect(x: 61, y: 72, width: 22, height: 3.5), cornerRadius: 1.5), with: .color(armorWhite.opacity(0.9)))

            // 2. Unit-02 Head (centered slightly left-of-center at x=43 so Asuka on right shoulder balances perfectly!)
            let cx: CGFloat = 43.0
            let headBob = CGFloat(sin(time * 2.2)) * 1.1

            // Swept twin V-fins / horns behind brow
            var leftFin = Path()
            leftFin.move(to: CGPoint(x: cx - 10, y: 31 + headBob))
            leftFin.addLine(to: CGPoint(x: cx - 26, y: 12 + headBob))
            leftFin.addLine(to: CGPoint(x: cx - 22, y: 38 + headBob))
            leftFin.closeSubpath()
            context.fill(leftFin, with: .linearGradient(Gradient(colors: [evaOrange, evaRed]), startPoint: CGPoint(x: cx - 26, y: 12), endPoint: CGPoint(x: cx - 10, y: 38)))

            var rightFin = Path()
            rightFin.move(to: CGPoint(x: cx + 10, y: 31 + headBob))
            rightFin.addLine(to: CGPoint(x: cx + 24, y: 12 + headBob))
            rightFin.addLine(to: CGPoint(x: cx + 21, y: 38 + headBob))
            rightFin.closeSubpath()
            context.fill(rightFin, with: .linearGradient(Gradient(colors: [evaOrange, evaRed]), startPoint: CGPoint(x: cx + 24, y: 12), endPoint: CGPoint(x: cx + 10, y: 38)))

            // Main armored helmet shell
            var helmet = Path()
            helmet.move(to: CGPoint(x: cx, y: 15 + headBob))
            helmet.addLine(to: CGPoint(x: cx + 17, y: 27 + headBob))
            helmet.addLine(to: CGPoint(x: cx + 23, y: 48 + headBob))
            helmet.addLine(to: CGPoint(x: cx + 16, y: 70 + headBob))
            helmet.addLine(to: CGPoint(x: cx, y: 80 + headBob))
            helmet.addLine(to: CGPoint(x: cx - 16, y: 70 + headBob))
            helmet.addLine(to: CGPoint(x: cx - 23, y: 48 + headBob))
            helmet.addLine(to: CGPoint(x: cx - 17, y: 27 + headBob))
            helmet.closeSubpath()
            context.fill(helmet, with: .linearGradient(Gradient(colors: [evaRed, evaDarkRed]), startPoint: CGPoint(x: cx - 18, y: 18), endPoint: CGPoint(x: cx + 18, y: 78)))
            context.stroke(helmet, with: .color(.white.opacity(0.22)), lineWidth: 1.2)

            // Center orange/white forehead crest plate
            var crest = Path()
            crest.move(to: CGPoint(x: cx, y: 12 + headBob))
            crest.addLine(to: CGPoint(x: cx + 6.5, y: 28 + headBob))
            crest.addLine(to: CGPoint(x: cx, y: 39 + headBob))
            crest.addLine(to: CGPoint(x: cx - 6.5, y: 28 + headBob))
            crest.closeSubpath()
            context.fill(crest, with: .linearGradient(Gradient(colors: [armorWhite, evaOrange]), startPoint: CGPoint(x: cx, y: 12), endPoint: CGPoint(x: cx, y: 39)))

            // Dark recessed optical visor mask
            var mask = Path()
            mask.move(to: CGPoint(x: cx - 17, y: 40 + headBob))
            mask.addLine(to: CGPoint(x: cx, y: 36 + headBob))
            mask.addLine(to: CGPoint(x: cx + 17, y: 40 + headBob))
            mask.addLine(to: CGPoint(x: cx + 15, y: 58 + headBob))
            mask.addLine(to: CGPoint(x: cx, y: 62 + headBob))
            mask.addLine(to: CGPoint(x: cx - 15, y: 58 + headBob))
            mask.closeSubpath()
            context.fill(mask, with: .color(gunmetal))

            // Iconic FOUR glowing emerald optical sensors!
            let lookX: CGFloat = mood == .searching ? CGFloat(sin(time * 4.5)) * 2.2 : (mood == .thinking ? CGFloat(sin(time * 1.8)) * 1.4 : 0)
            let sensorPulse = 0.85 + 0.15 * sin(time * (mood == .speaking ? 9.0 : 3.2))
            let eyeH: CGFloat = blinking ? 1.1 : (mood == .happy ? 2.4 : 4.2)
            let eyeCoords: [(CGFloat, CGFloat)] = [
                (cx - 10.5, 44.5), (cx + 10.5, 44.5),
                (cx - 8.5, 52.5), (cx + 8.5, 52.5)
            ]
            for (ex, ey) in eyeCoords {
                if mood == .happy {
                    var arc = Path()
                    arc.move(to: CGPoint(x: ex - 3.0, y: ey + 1.0 + headBob))
                    arc.addQuadCurve(to: CGPoint(x: ex + 3.0, y: ey + 1.0 + headBob), control: CGPoint(x: ex, y: ey - 2.6 + headBob))
                    context.stroke(arc, with: .color(visorGreen), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                } else {
                    let glowRect = CGRect(x: ex + lookX - 4.2, y: ey + headBob - eyeH * 0.7, width: 8.4, height: eyeH * 1.4)
                    context.fill(Path(ellipseIn: glowRect), with: .color(visorGreen.opacity(0.32 * sensorPulse)))
                    let coreRect = CGRect(x: ex + lookX - 2.8, y: ey + headBob - eyeH * 0.5, width: 5.6, height: eyeH)
                    context.fill(Path(roundedRect: coreRect, cornerRadius: 2.2), with: .color(visorGreen.opacity(sensorPulse)))
                }
            }

            // Armored white jaw / speaking vocal vent (ONLY opens/pulses when streaming!)
            let jawOpen: CGFloat = mood == .speaking ? CGFloat(abs(sin(time * 8.5))) * 3.8 : 0
            var chin = Path()
            chin.move(to: CGPoint(x: cx - 10, y: 65 + headBob + jawOpen * 0.4))
            chin.addLine(to: CGPoint(x: cx + 10, y: 65 + headBob + jawOpen * 0.4))
            chin.addLine(to: CGPoint(x: cx + 6, y: 76 + headBob + jawOpen))
            chin.addLine(to: CGPoint(x: cx, y: 79 + headBob + jawOpen))
            chin.addLine(to: CGPoint(x: cx - 6, y: 76 + headBob + jawOpen))
            chin.closeSubpath()
            context.fill(chin, with: .color(armorWhite))
            if mood == .speaking {
                context.fill(Path(roundedRect: CGRect(x: cx - 6, y: 63.5 + headBob, width: 12, height: 2.2 + jawOpen * 0.6), cornerRadius: 1.1), with: .color(visorGreen.opacity(0.9)))
            }

            // 3. Mini Chibi Asuka perched proudly on Unit-02's right shoulder! (ax = 75, ay = 52)
            if s >= 22 {
                let ax: CGFloat = 76.0
                let asukaHop: CGFloat = mood == .happy ? -CGFloat(abs(sin(time * 6.8))) * 3.2 : CGFloat(sin(time * 2.5 - 0.5)) * 1.4
                let ay: CGFloat = 51.0 + asukaHop
                let hairSway = CGFloat(sin(time * 3.0)) * 1.8
                let asukaHair = Color(red: 0.92, green: 0.40, blue: 0.15)
                let asukaHairDark = Color(red: 0.72, green: 0.24, blue: 0.08)
                let skin = Color(red: 1.00, green: 0.87, blue: 0.78)
                let plugsuitRed = Color(red: 0.90, green: 0.14, blue: 0.22)

                // Back long flowing copper hair behind chibi Asuka
                var backHair = Path()
                backHair.move(to: CGPoint(x: ax - 11, y: ay - 6))
                backHair.addCurve(to: CGPoint(x: ax - 15 + hairSway, y: ay + 14), control1: CGPoint(x: ax - 15, y: ay + 2), control2: CGPoint(x: ax - 17, y: ay + 9))
                backHair.addLine(to: CGPoint(x: ax + 15 + hairSway, y: ay + 14))
                backHair.addCurve(to: CGPoint(x: ax + 11, y: ay - 6), control1: CGPoint(x: ax + 17, y: ay + 9), control2: CGPoint(x: ax + 15, y: ay + 2))
                backHair.closeSubpath()
                context.fill(backHair, with: .linearGradient(Gradient(colors: [asukaHair, asukaHairDark]), startPoint: CGPoint(x: ax, y: ay - 6), endPoint: CGPoint(x: ax, y: ay + 14)))

                // Tiny crimson plugsuit torso sitting on shoulder
                context.fill(Path(roundedRect: CGRect(x: ax - 7.5, y: ay + 7.5, width: 15, height: 11.5), cornerRadius: 5), with: .color(plugsuitRed))
                // Orange plugsuit chest accent
                context.fill(Path(roundedRect: CGRect(x: ax - 4.5, y: ay + 9.5, width: 9, height: 4.5), cornerRadius: 2), with: .color(evaOrange))

                // Animated waving chibi arm!
                let waveDeg = (mood == .happy || mood == .speaking) ? sin(time * 9.0) * 24.0 : sin(time * 2.6) * 8.0
                var armCtx = context
                armCtx.translateBy(x: ax + 6.5, y: ay + 11)
                armCtx.rotate(by: .degrees(-28 + waveDeg))
                armCtx.fill(Path(roundedRect: CGRect(x: 0, y: -2, width: 8.5, height: 3.6), cornerRadius: 1.8), with: .color(plugsuitRed))
                armCtx.fill(Path(ellipseIn: CGRect(x: 7.0, y: -2.2, width: 3.6, height: 3.6)), with: .color(skin))

                // Chibi head
                context.fill(Path(ellipseIn: CGRect(x: ax - 10.5, y: ay - 11, width: 21, height: 20)), with: .color(skin))

                // Front hair cap + signature bangs
                var bangs = Path()
                bangs.move(to: CGPoint(x: ax - 11.5, y: ay - 1))
                bangs.addCurve(to: CGPoint(x: ax + 11.5, y: ay - 1), control1: CGPoint(x: ax - 11, y: ay - 15), control2: CGPoint(x: ax + 11, y: ay - 15))
                bangs.addLine(to: CGPoint(x: ax + 7, y: ay - 4))
                bangs.addLine(to: CGPoint(x: ax + 3, y: ay - 0.5))
                bangs.addLine(to: CGPoint(x: ax, y: ay - 4.5))
                bangs.addLine(to: CGPoint(x: ax - 3.5, y: ay - 0.5))
                bangs.addLine(to: CGPoint(x: ax - 7.5, y: ay - 4))
                bangs.closeSubpath()
                context.fill(bangs, with: .color(asukaHair))

                // Iconic twin red A10 interface clips!
                context.fill(Path(roundedRect: CGRect(x: ax - 9.5, y: ay - 12.2, width: 4.2, height: 4.2), cornerRadius: 1.1), with: .color(Color(red: 0.98, green: 0.16, blue: 0.20)))
                context.fill(Path(roundedRect: CGRect(x: ax + 5.3, y: ay - 12.2, width: 4.2, height: 4.2), cornerRadius: 1.1), with: .color(Color(red: 0.98, green: 0.16, blue: 0.20)))
                context.fill(Path(ellipseIn: CGRect(x: ax - 8.2, y: ay - 10.9, width: 1.6, height: 1.6)), with: .color(.white.opacity(0.85)))
                context.fill(Path(ellipseIn: CGRect(x: ax + 6.6, y: ay - 10.9, width: 1.6, height: 1.6)), with: .color(.white.opacity(0.85)))

                // Asuka's bright blue anime eyes + expressive mouth
                let aEyeH: CGFloat = blinking ? 0.9 : 3.2
                for ex in [ax - 4.2, ax + 4.2] {
                    if mood == .happy {
                        var arc = Path()
                        arc.move(to: CGPoint(x: ex - 2.0, y: ay + 1.8))
                        arc.addQuadCurve(to: CGPoint(x: ex + 2.0, y: ay + 1.8), control: CGPoint(x: ex, y: ay - 0.8))
                        context.stroke(arc, with: .color(Color(red: 0.15, green: 0.12, blue: 0.16)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                    } else {
                        context.fill(Path(ellipseIn: CGRect(x: ex - 1.8, y: ay + 1.2 - aEyeH * 0.5, width: 3.6, height: aEyeH)), with: .color(Color(red: 0.16, green: 0.58, blue: 0.98)))
                        if !blinking {
                            context.fill(Path(ellipseIn: CGRect(x: ex - 0.8, y: ay + 0.1, width: 1.4, height: 1.4)), with: .color(.white))
                        }
                    }
                }
                // Cute smirk / talking mouth (ONLY opens when streaming!)
                if mood == .speaking {
                    context.fill(Path(ellipseIn: CGRect(x: ax - 1.6, y: ay + 4.4, width: 3.2, height: 1.6 + CGFloat(abs(sin(time * 8.5))) * 1.8)), with: .color(Color(red: 0.82, green: 0.22, blue: 0.28)))
                } else {
                    var smirk = Path()
                    smirk.move(to: CGPoint(x: ax - 2.4, y: ay + 5.2))
                    smirk.addQuadCurve(to: CGPoint(x: ax + 2.6, y: ay + 4.8), control: CGPoint(x: ax + 0.2, y: ay + 7.2))
                    context.stroke(smirk, with: .color(Color(red: 0.35, green: 0.16, blue: 0.18)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
                }
            }
        }
    }

    // MARK: - Cute Mini Chibi Shinji

    private var miniShinji: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)

            let hairDark = Color(red: 0.20, green: 0.17, blue: 0.18)
            let hairMid = Color(red: 0.31, green: 0.26, blue: 0.27)
            let hairHighlight = Color(red: 0.48, green: 0.42, blue: 0.46)
            let skin = Color(red: 1.00, green: 0.88, blue: 0.80)
            let suitWhite = Color(red: 0.94, green: 0.96, blue: 0.99)
            let suitBlue = Color(red: 0.18, green: 0.38, blue: 0.82)
            let eyeBlue = Color(red: 0.26, green: 0.44, blue: 0.68)
            let syncCyan = Color(red: 0.24, green: 0.86, blue: 0.96)
            let hairSway = CGFloat(sin(time * 2.4)) * 1.5

            // 1. Mini Plugsuit 01 shoulders + high collar
            var torso = Path()
            torso.move(to: CGPoint(x: 24, y: 92))
            torso.addQuadCurve(to: CGPoint(x: 50, y: 72), control: CGPoint(x: 28, y: 74))
            torso.addQuadCurve(to: CGPoint(x: 76, y: 92), control: CGPoint(x: 72, y: 74))
            torso.closeSubpath()
            context.fill(torso, with: .linearGradient(Gradient(colors: [suitWhite, Color(red: 0.84, green: 0.88, blue: 0.95)]), startPoint: CGPoint(x: 50, y: 72), endPoint: CGPoint(x: 50, y: 92)))
            // Cobalt plugsuit shoulder stripes + collar band
            var leftStripe = Path()
            leftStripe.move(to: CGPoint(x: 28, y: 92)); leftStripe.addLine(to: CGPoint(x: 37, y: 76)); leftStripe.addLine(to: CGPoint(x: 42, y: 78)); leftStripe.addLine(to: CGPoint(x: 35, y: 92)); leftStripe.closeSubpath()
            context.fill(leftStripe, with: .color(suitBlue))
            var rightStripe = Path()
            rightStripe.move(to: CGPoint(x: 72, y: 92)); rightStripe.addLine(to: CGPoint(x: 63, y: 76)); rightStripe.addLine(to: CGPoint(x: 58, y: 78)); rightStripe.addLine(to: CGPoint(x: 65, y: 92)); rightStripe.closeSubpath()
            context.fill(rightStripe, with: .color(suitBlue))
            // Glowing chest sync badge
            context.fill(Path(ellipseIn: CGRect(x: 45.5, y: 81.5, width: 9, height: 6.5)), with: .color(Color(red: 0.16, green: 0.20, blue: 0.30)))
            context.fill(Path(ellipseIn: CGRect(x: 47.2, y: 82.8, width: 5.6, height: 3.9)), with: .color(syncCyan.opacity(0.85 + 0.15 * sin(time * 4.0))))

            // 2. Back hair volume
            context.fill(Path(ellipseIn: CGRect(x: 16, y: 12, width: 68, height: 62)), with: .linearGradient(Gradient(colors: [hairMid, hairDark]), startPoint: CGPoint(x: 35, y: 12), endPoint: CGPoint(x: 65, y: 74)))

            // Cute small ears
            context.fill(Path(ellipseIn: CGRect(x: 17, y: 45, width: 9, height: 12)), with: .color(skin))
            context.fill(Path(ellipseIn: CGRect(x: 74, y: 45, width: 9, height: 12)), with: .color(skin))

            // 3. Soft rounded chibi face
            context.fill(Path(roundedRect: CGRect(x: 21, y: 24, width: 58, height: 54), cornerRadius: 27), with: .color(skin))

            // 4. Tousled dark-brown Shinji bangs (gently animated sway!)
            var bangs = Path()
            bangs.move(to: CGPoint(x: 17, y: 48))
            bangs.addCurve(to: CGPoint(x: 50, y: 11), control1: CGPoint(x: 15, y: 20), control2: CGPoint(x: 32, y: 11))
            bangs.addCurve(to: CGPoint(x: 83, y: 48), control1: CGPoint(x: 68, y: 11), control2: CGPoint(x: 85, y: 20))
            // Layered spiky-soft anime bangs across forehead
            bangs.addLine(to: CGPoint(x: 76 + hairSway * 0.4, y: 40))
            bangs.addLine(to: CGPoint(x: 70 + hairSway * 0.6, y: 49))
            bangs.addLine(to: CGPoint(x: 62 + hairSway * 0.5, y: 37))
            bangs.addLine(to: CGPoint(x: 53 + hairSway, y: 48))
            bangs.addLine(to: CGPoint(x: 47 + hairSway * 0.8, y: 36))
            bangs.addLine(to: CGPoint(x: 37 + hairSway * 0.6, y: 49))
            bangs.addLine(to: CGPoint(x: 30 + hairSway * 0.4, y: 38))
            bangs.addLine(to: CGPoint(x: 24 + hairSway * 0.2, y: 47))
            bangs.closeSubpath()
            context.fill(bangs, with: .linearGradient(Gradient(colors: [hairMid, hairDark]), startPoint: CGPoint(x: 50, y: 11), endPoint: CGPoint(x: 50, y: 50)))

            // Soft anime hair shine arc
            var shine = Path()
            shine.move(to: CGPoint(x: 31, y: 25))
            shine.addQuadCurve(to: CGPoint(x: 69, y: 25), control: CGPoint(x: 50, y: 18))
            context.stroke(shine, with: .color(hairHighlight.opacity(0.45)), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))

            // Rosy shy cheeks
            let blushOpacity = mood == .happy || mood == .listening ? 0.55 : 0.34
            context.fill(Path(ellipseIn: CGRect(x: 26, y: 58, width: 10, height: 5.5)), with: .color(Color.pink.opacity(blushOpacity)))
            context.fill(Path(ellipseIn: CGRect(x: 64, y: 58, width: 10, height: 5.5)), with: .color(Color.pink.opacity(blushOpacity)))

            // 5. Big expressive anime eyes
            let lookX: CGFloat = mood == .searching ? CGFloat(sin(time * 4.5)) * 3.0 : (mood == .thinking ? CGFloat(sin(time * 1.8)) * 2.0 : 0)
            let eyeY: CGFloat = 53.0
            for ex in [37.0, 63.0] as [CGFloat] {
                if mood == .happy {
                    var arc = Path()
                    arc.move(to: CGPoint(x: ex - 5.5, y: eyeY + 1.5))
                    arc.addQuadCurve(to: CGPoint(x: ex + 5.5, y: eyeY + 1.5), control: CGPoint(x: ex, y: eyeY - 6.0))
                    context.stroke(arc, with: .color(hairDark), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
                } else if blinking {
                    context.fill(Path(roundedRect: CGRect(x: ex - 5.5, y: eyeY - 0.8, width: 11, height: 2.0), cornerRadius: 1), with: .color(hairDark))
                } else {
                    // White sclera
                    context.fill(Path(ellipseIn: CGRect(x: ex - 6.2, y: eyeY - 6.5, width: 12.4, height: 13.0)), with: .color(.white))
                    // Slate-blue iris
                    context.fill(Path(ellipseIn: CGRect(x: ex + lookX - 4.4, y: eyeY - 4.6, width: 8.8, height: 9.8)), with: .linearGradient(Gradient(colors: [Color(red: 0.16, green: 0.28, blue: 0.48), eyeBlue]), startPoint: CGPoint(x: ex, y: eyeY - 5), endPoint: CGPoint(x: ex, y: eyeY + 5)))
                    // Pupil + dual crisp anime highlights
                    context.fill(Path(ellipseIn: CGRect(x: ex + lookX - 2.1, y: eyeY - 1.8, width: 4.2, height: 4.4)), with: .color(Color(red: 0.08, green: 0.11, blue: 0.18)))
                    context.fill(Path(ellipseIn: CGRect(x: ex + lookX - 3.0, y: eyeY - 3.8, width: 2.8, height: 2.8)), with: .color(.white))
                    context.fill(Path(ellipseIn: CGRect(x: ex + lookX + 1.2, y: eyeY + 1.6, width: 1.5, height: 1.5)), with: .color(.white.opacity(0.85)))
                    // Upper lash arc
                    var lash = Path()
                    lash.move(to: CGPoint(x: ex - 6.4, y: eyeY - 3.0))
                    lash.addQuadCurve(to: CGPoint(x: ex + 6.4, y: eyeY - 3.0), control: CGPoint(x: ex, y: eyeY - 8.2))
                    context.stroke(lash, with: .color(hairDark), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                }
            }

            // 6. Expressive mouth (ONLY animates talking while response is actively streaming!)
            if mood == .speaking {
                let openH = 2.6 + CGFloat(abs(sin(time * 8.2))) * 4.6
                context.fill(Path(ellipseIn: CGRect(x: 46.2, y: 65.5, width: 7.6, height: openH)), with: .color(Color(red: 0.80, green: 0.30, blue: 0.34)))
            } else if mood == .thinking || mood == .searching {
                context.fill(Path(ellipseIn: CGRect(x: 47.8, y: 66.8, width: 4.4, height: 3.8)), with: .color(Color(red: 0.45, green: 0.28, blue: 0.28)))
            } else {
                var smile = Path()
                smile.move(to: CGPoint(x: 45.0, y: 66.5))
                smile.addQuadCurve(to: CGPoint(x: 55.0, y: 66.5), control: CGPoint(x: 50.0, y: mood == .happy ? 73.5 : 70.6))
                context.stroke(smile, with: .color(Color(red: 0.36, green: 0.22, blue: 0.22)), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
            }
        }
    }

    // MARK: - Classic 5 Default Companions (Pip, Mochi, Biscuit, Bloop, Byte)

    private var classicCompanion: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 24, y: size.height / 24)
            let silhouette = BuddySilhouette.path(kind.glyphName)
            context.fill(silhouette, with: .linearGradient(Gradient(colors: [color, color.opacity(0.9), color.opacity(0.72)]), startPoint: CGPoint(x: 5, y: 3), endPoint: CGPoint(x: 19, y: 23)))
            var clipped = context
            clipped.clip(to: silhouette)
            clipped.fill(Path(ellipseIn: CGRect(x: 5 + sin(time * 1.5) * 0.5, y: 4, width: 10, height: 5)), with: .color(.white.opacity(0.14)))
            let ink = Color(red: 0.09, green: 0.07, blue: 0.13)
            if kind == .cat {
                for x in [5.0, 16.0] {
                    var ear = Path(); ear.move(to: CGPoint(x: x, y: 5)); ear.addLine(to: CGPoint(x: x + 3, y: 8)); ear.addLine(to: CGPoint(x: x, y: 9)); ear.closeSubpath()
                    clipped.fill(ear, with: .color(.white.opacity(0.32)))
                }
            }
            if kind == .pup {
                clipped.fill(Path(ellipseIn: CGRect(x: 2, y: 7, width: 5, height: 11)), with: .color(ink.opacity(0.15)))
                clipped.fill(Path(ellipseIn: CGRect(x: 8, y: 13, width: 8, height: 6)), with: .color(.white.opacity(0.24)))
            }
            if kind == .bot {
                clipped.fill(Path(roundedRect: CGRect(x: 5, y: 10, width: 14, height: 7), cornerRadius: 2.5), with: .color(ink))
            }

            let eyeY = kind == .bot ? 12.2 : kind == .cat ? 12.0 : 11.5
            let look = mood == .searching ? sin(time * 4.2) * 1.1 : (mood == .thinking ? sin(time * 1.6) * 0.6 : 0)

            if kind == .bot {
                if mood == .speaking {
                    // Live equalizer bars ONLY while streaming text!
                    for i in 0..<4 {
                        let barH = 1.4 + abs(sin(time * 8.5 + Double(i) * 0.9)) * 3.0
                        let bx = 7.4 + Double(i) * 2.6
                        clipped.fill(Path(roundedRect: CGRect(x: bx, y: 13.5 - barH * 0.5, width: 1.5, height: barH), cornerRadius: 0.75), with: .color(.cyan))
                    }
                } else if mood == .searching {
                    let scanX = 9.8 + sin(time * 5.0) * 3.0
                    clipped.fill(Path(roundedRect: CGRect(x: scanX, y: 12.7, width: 4.4, height: 1.6), cornerRadius: 0.8), with: .color(.cyan))
                } else if mood == .happy {
                    for x in [8.2, 13.8] {
                        var arc = Path()
                        arc.move(to: CGPoint(x: x - 0.6, y: 14.3))
                        arc.addQuadCurve(to: CGPoint(x: x + 2.6, y: 14.3), control: CGPoint(x: x + 1.0, y: 11.4))
                        clipped.stroke(arc, with: .color(.green), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
                    }
                } else {
                    let botColor: Color = mood == .thinking ? .orange : .cyan
                    let eyeH = blinking ? 0.5 : 2.6
                    for x in [8.0, 14.0] {
                        clipped.fill(Path(roundedRect: CGRect(x: x + look, y: eyeY + (blinking ? 1.0 : 0), width: 2.2, height: eyeH), cornerRadius: 1), with: .color(botColor))
                    }
                }
            } else {
                if mood == .happy {
                    for x in [8.0, 14.0] {
                        var arc = Path()
                        arc.move(to: CGPoint(x: x - 0.4, y: eyeY + 1.9))
                        arc.addQuadCurve(to: CGPoint(x: x + 2.4, y: eyeY + 1.9), control: CGPoint(x: x + 1.0, y: eyeY - 0.6))
                        clipped.stroke(arc, with: .color(ink), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
                    }
                } else {
                    let eyeHeight = blinking ? 0.5 : 2.7
                    for x in [8.0, 14.0] {
                        let rect = CGRect(x: x + look, y: eyeY + (blinking ? 1.1 : 0), width: 2.1, height: eyeHeight)
                        clipped.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(ink))
                        if !blinking {
                            clipped.fill(Path(ellipseIn: CGRect(x: x + look + 1.0, y: eyeY + 0.35, width: 0.75, height: 0.75)), with: .color(.white.opacity(0.9)))
                        }
                    }
                }
                if mood == .speaking {
                    clipped.fill(Path(ellipseIn: CGRect(x: 10.8, y: 15.3, width: 2.4, height: 1.2 + abs(sin(time * 8.2)) * 1.4)), with: .color(ink.opacity(0.84)))
                } else if mood == .thinking || mood == .searching {
                    clipped.fill(Path(ellipseIn: CGRect(x: 11.2, y: 15.8, width: 1.6, height: 1.5)), with: .color(ink.opacity(0.68)))
                } else {
                    var smile = Path()
                    smile.move(to: CGPoint(x: 10, y: 16))
                    smile.addQuadCurve(to: CGPoint(x: 14, y: 16), control: CGPoint(x: 12, y: mood == .happy ? 19.0 : 17.8))
                    clipped.stroke(smile, with: .color(ink.opacity(0.82)), style: StrokeStyle(lineWidth: 0.85, lineCap: .round))
                }
            }
        }
    }
}
