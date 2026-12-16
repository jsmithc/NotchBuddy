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
            // Sharp angular Evangelion Unit-02 helmet silhouette with swept V-fins & tapered jaw
            p.move(to: CGPoint(x: 12, y: 2.0))
            p.addLine(to: CGPoint(x: 14.4, y: 6.2))
            p.addLine(to: CGPoint(x: 19.8, y: 3.0))
            p.addLine(to: CGPoint(x: 20.4, y: 11.2))
            p.addLine(to: CGPoint(x: 17.6, y: 18.2))
            p.addLine(to: CGPoint(x: 12, y: 22.2))
            p.addLine(to: CGPoint(x: 6.4, y: 18.2))
            p.addLine(to: CGPoint(x: 3.6, y: 11.2))
            p.addLine(to: CGPoint(x: 4.2, y: 3.0))
            p.addLine(to: CGPoint(x: 9.6, y: 6.2))
            p.closeSubpath()
        case "shinji":
            // Refined anime hair + tapered jawline silhouette
            p.move(to: CGPoint(x: 12, y: 2.8))
            p.addCurve(to: CGPoint(x: 20.4, y: 11.2), control1: CGPoint(x: 17.4, y: 2.8), control2: CGPoint(x: 21.0, y: 6.5))
            p.addLine(to: CGPoint(x: 18.6, y: 16.5))
            p.addQuadCurve(to: CGPoint(x: 12, y: 21.6), control: CGPoint(x: 16.6, y: 20.8))
            p.addQuadCurve(to: CGPoint(x: 5.4, y: 16.5), control: CGPoint(x: 7.4, y: 20.8))
            p.addLine(to: CGPoint(x: 3.6, y: 11.2))
            p.addCurve(to: CGPoint(x: 12, y: 2.8), control1: CGPoint(x: 3.0, y: 6.5), control2: CGPoint(x: 6.6, y: 2.8))
            p.closeSubpath()
        default:
            p.addEllipse(in: CGRect(x: 3, y: 3, width: 18, height: 18))
        }
        return p
    }
}

/// Bespoke, articulated 120fps vector renderers for all 7 built-in NotchBuddy styles.
/// Every companion has its own multi-part skeletal animation rather than generic bobbing.
struct DefaultBuddyArtwork: View {
    let kind: BuddyPetKind
    let color: Color
    let mood: BuddyMood
    let blinking: Bool
    let time: Double

    var body: some View {
        switch kind {
        case .eva02:
            eva02MechaWithAsuka
        case .shinji:
            fullBodyShinji
        case .orb:
            pipPlasmaCore
        case .cat:
            mochiArticulatedCat
        case .pup:
            biscuitArticulatedPup
        case .spirit:
            bloopJellySpirit
        case .bot:
            byteCyberDrone
        }
    }

    // MARK: - 1. Evangelion Production Model-02 + Refined Anime Asuka on Shoulder Pylon

    private var eva02MechaWithAsuka: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)

            // Authentic Eva-02 metallic palette (deep vermilion, specular coral-red, gunmetal, amber-orange, ivory)
            let redBright = Color(red: 0.89, green: 0.16, blue: 0.18)
            let redMid = Color(red: 0.69, green: 0.08, blue: 0.12)
            let redShadow = Color(red: 0.36, green: 0.03, blue: 0.07)
            let orangeHi = Color(red: 1.00, green: 0.56, blue: 0.14)
            let orangeDeep = Color(red: 0.82, green: 0.30, blue: 0.06)
            let ivory = Color(red: 0.93, green: 0.94, blue: 0.97)
            let ivoryShadow = Color(red: 0.68, green: 0.72, blue: 0.79)
            let gunmetal = Color(red: 0.11, green: 0.12, blue: 0.16)
            let panelLine = Color(red: 0.06, green: 0.04, blue: 0.06)
            let opticColor: Color = {
                switch mood {
                case .searching: return Color(red: 0.18, green: 1.00, blue: 0.80)
                case .thinking: return Color(red: 1.00, green: 0.78, blue: 0.18)
                case .happy: return Color(red: 0.35, green: 1.00, blue: 0.55)
                default: return Color(red: 0.24, green: 0.97, blue: 0.45)
                }
            }()

            // Articulated mecha parameters (independent neck pivot, hydraulic pylon breath, sensor sweep)
            let pylonBreath = CGFloat(sin(time * 1.9)) * 1.1
            let ventGlow = 0.45 + 0.55 * abs(sin(time * (mood == .searching ? 5.5 : 2.1)))
            let headYaw: CGFloat = {
                switch mood {
                case .searching: return CGFloat(sin(time * 3.8)) * 2.8
                case .thinking: return CGFloat(sin(time * 1.4)) * 1.8
                case .listening: return -2.2
                default: return CGFloat(sin(time * 0.95)) * 1.3
                }
            }()
            let headTiltDeg: Double = {
                switch mood {
                case .listening: return -5.5
                case .thinking: return sin(time * 1.4) * 4.5
                case .searching: return sin(time * 3.8) * 3.8
                case .happy: return sin(time * 5.0) * 3.0
                default: return sin(time * 0.95) * 1.8
                }
            }()

            // A. Tall Left Shoulder Pylon (iconic Eva-02 wing-fin silhouette)
            var leftPylon = Path()
            leftPylon.move(to: CGPoint(x: 6, y: 92))
            leftPylon.addLine(to: CGPoint(x: 9, y: 40 + pylonBreath))
            leftPylon.addLine(to: CGPoint(x: 16, y: 28 + pylonBreath))
            leftPylon.addLine(to: CGPoint(x: 24, y: 34 + pylonBreath))
            leftPylon.addLine(to: CGPoint(x: 26, y: 74))
            leftPylon.addLine(to: CGPoint(x: 24, y: 92))
            leftPylon.closeSubpath()
            context.fill(leftPylon, with: .linearGradient(Gradient(colors: [redBright, redMid, redShadow]), startPoint: CGPoint(x: 8, y: 28), endPoint: CGPoint(x: 26, y: 92)))
            context.stroke(leftPylon, with: .color(panelLine.opacity(0.8)), lineWidth: 1.0)
            // Left pylon dark inner housing & glowing orange vent slit
            var leftCap = Path()
            leftCap.move(to: CGPoint(x: 11, y: 42 + pylonBreath))
            leftCap.addLine(to: CGPoint(x: 16, y: 31 + pylonBreath))
            leftCap.addLine(to: CGPoint(x: 22, y: 36 + pylonBreath))
            leftCap.addLine(to: CGPoint(x: 21, y: 49 + pylonBreath))
            leftCap.closeSubpath()
            context.fill(leftCap, with: .color(gunmetal))
            context.fill(Path(roundedRect: CGRect(x: 13.2, y: 38 + pylonBreath, width: 6.2, height: 2.2), cornerRadius: 1), with: .color(orangeHi.opacity(0.5 + 0.5 * ventGlow)))
            // White diagonal armor stripe on left pylon
            var leftStripe = Path()
            leftStripe.move(to: CGPoint(x: 9.5, y: 57 + pylonBreath * 0.6))
            leftStripe.addLine(to: CGPoint(x: 24.5, y: 61 + pylonBreath * 0.6))
            leftStripe.addLine(to: CGPoint(x: 24.8, y: 66 + pylonBreath * 0.6))
            leftStripe.addLine(to: CGPoint(x: 9.2, y: 62 + pylonBreath * 0.6))
            leftStripe.closeSubpath()
            context.fill(leftStripe, with: .color(ivory.opacity(0.92)))

            // B. Armored Torso & Collar Assembly (grounded solidly at bottom)
            var chest = Path()
            chest.move(to: CGPoint(x: 18, y: 95))
            chest.addLine(to: CGPoint(x: 23, y: 74))
            chest.addLine(to: CGPoint(x: 42, y: 68))
            chest.addLine(to: CGPoint(x: 61, y: 74))
            chest.addLine(to: CGPoint(x: 66, y: 95))
            chest.closeSubpath()
            context.fill(chest, with: .linearGradient(Gradient(colors: [redMid, redShadow]), startPoint: CGPoint(x: 42, y: 68), endPoint: CGPoint(x: 42, y: 95)))
            // Gunmetal ribbed neck core
            context.fill(Path(roundedRect: CGRect(x: 34, y: 61, width: 16, height: 15), cornerRadius: 3), with: .color(gunmetal))
            for ry in [65.0, 69.0, 73.0] {
                context.stroke(Path { p in
                    p.move(to: CGPoint(x: 35, y: ry)); p.addLine(to: CGPoint(x: 49, y: ry))
                }, with: .color(.white.opacity(0.14)), lineWidth: 0.9)
            }
            // V-shaped white & orange pectoral armor plate
            var pecPlate = Path()
            pecPlate.move(to: CGPoint(x: 27, y: 80))
            pecPlate.addLine(to: CGPoint(x: 42, y: 86))
            pecPlate.addLine(to: CGPoint(x: 57, y: 80))
            pecPlate.addLine(to: CGPoint(x: 53, y: 94))
            pecPlate.addLine(to: CGPoint(x: 31, y: 94))
            pecPlate.closeSubpath()
            context.fill(pecPlate, with: .linearGradient(Gradient(colors: [orangeHi, orangeDeep]), startPoint: CGPoint(x: 42, y: 80), endPoint: CGPoint(x: 42, y: 94)))
            context.stroke(pecPlate, with: .color(panelLine.opacity(0.7)), lineWidth: 0.9)

            // C. Broad Right Shoulder Armor Deck (seat platform for Asuka)
            var rightDeck = Path()
            rightDeck.move(to: CGPoint(x: 55, y: 74 + pylonBreath * 0.5))
            rightDeck.addLine(to: CGPoint(x: 86, y: 70 + pylonBreath * 0.5))
            rightDeck.addLine(to: CGPoint(x: 93, y: 78 + pylonBreath * 0.5))
            rightDeck.addLine(to: CGPoint(x: 91, y: 95))
            rightDeck.addLine(to: CGPoint(x: 56, y: 95))
            rightDeck.closeSubpath()
            context.fill(rightDeck, with: .linearGradient(Gradient(colors: [redBright, redMid, redShadow]), startPoint: CGPoint(x: 68, y: 70), endPoint: CGPoint(x: 86, y: 95)))
            context.stroke(rightDeck, with: .color(panelLine.opacity(0.8)), lineWidth: 1.0)
            // White shoulder trim + gunmetal bevel
            var rightTrim = Path()
            rightTrim.move(to: CGPoint(x: 60, y: 78 + pylonBreath * 0.5))
            rightTrim.addLine(to: CGPoint(x: 88, y: 75 + pylonBreath * 0.5))
            rightTrim.addLine(to: CGPoint(x: 89, y: 79.5 + pylonBreath * 0.5))
            rightTrim.addLine(to: CGPoint(x: 60, y: 82.5 + pylonBreath * 0.5))
            rightTrim.closeSubpath()
            context.fill(rightTrim, with: .color(ivory.opacity(0.92)))

            // D. Articulated EVA-02 Head (rotates & pivots cleanly on armored neck!)
            context.drawLayer { headCtx in
                let cx: CGFloat = 42.0 + headYaw * 0.45
                let cy: CGFloat = 48.0
                headCtx.translateBy(x: cx, y: cy)
                headCtx.rotate(by: .degrees(headTiltDeg))
                headCtx.translateBy(x: -cx, y: -cy)

                // Back swept aerodynamic head fins (razor-sharp Eva-02 silhouette)
                var lFin = Path()
                lFin.move(to: CGPoint(x: cx - 7, y: 27))
                lFin.addLine(to: CGPoint(x: cx - 22, y: 10))
                lFin.addLine(to: CGPoint(x: cx - 23.5, y: 21))
                lFin.addLine(to: CGPoint(x: cx - 18, y: 39))
                lFin.closeSubpath()
                headCtx.fill(lFin, with: .linearGradient(Gradient(colors: [orangeHi, redBright, redShadow]), startPoint: CGPoint(x: cx - 22, y: 10), endPoint: CGPoint(x: cx - 10, y: 39)))
                headCtx.stroke(lFin, with: .color(panelLine.opacity(0.75)), lineWidth: 0.9)

                var rFin = Path()
                rFin.move(to: CGPoint(x: cx + 7, y: 27))
                rFin.addLine(to: CGPoint(x: cx + 21, y: 10))
                rFin.addLine(to: CGPoint(x: cx + 22.5, y: 21))
                rFin.addLine(to: CGPoint(x: cx + 17.5, y: 39))
                rFin.closeSubpath()
                headCtx.fill(rFin, with: .linearGradient(Gradient(colors: [orangeHi, redBright, redShadow]), startPoint: CGPoint(x: cx + 21, y: 10), endPoint: CGPoint(x: cx + 10, y: 39)))
                headCtx.stroke(rFin, with: .color(panelLine.opacity(0.75)), lineWidth: 0.9)

                // Predatory narrow helmet cranium & cheek plates
                var skull = Path()
                skull.move(to: CGPoint(x: cx, y: 14))
                skull.addLine(to: CGPoint(x: cx + 13.5, y: 23))
                skull.addLine(to: CGPoint(x: cx + 19, y: 40))
                skull.addLine(to: CGPoint(x: cx + 15.5, y: 58))
                skull.addLine(to: CGPoint(x: cx + 7.5, y: 71))
                skull.addLine(to: CGPoint(x: cx, y: 74.5))
                skull.addLine(to: CGPoint(x: cx - 7.5, y: 71))
                skull.addLine(to: CGPoint(x: cx - 15.5, y: 58))
                skull.addLine(to: CGPoint(x: cx - 19, y: 40))
                skull.addLine(to: CGPoint(x: cx - 13.5, y: 23))
                skull.closeSubpath()
                headCtx.fill(skull, with: .linearGradient(Gradient(colors: [redBright, redMid, redShadow]), startPoint: CGPoint(x: cx - 14, y: 16), endPoint: CGPoint(x: cx + 16, y: 72)))
                headCtx.stroke(skull, with: .color(panelLine.opacity(0.85)), lineWidth: 1.0)

                // Crisp left/right metallic brow bevels (gives sharp 3D mecha planes)
                var leftPlane = Path()
                leftPlane.move(to: CGPoint(x: cx - 13.5, y: 23))
                leftPlane.addLine(to: CGPoint(x: cx - 4, y: 31))
                leftPlane.addLine(to: CGPoint(x: cx - 17.5, y: 40))
                leftPlane.closeSubpath()
                headCtx.fill(leftPlane, with: .color(.white.opacity(0.14)))

                // Iconic Unit-02 central ivory/orange armored forehead crest + vertical sensor slit
                var crest = Path()
                crest.move(to: CGPoint(x: cx, y: 9.5))
                crest.addLine(to: CGPoint(x: cx + 5.2, y: 24))
                crest.addLine(to: CGPoint(x: cx + 3.2, y: 38))
                crest.addLine(to: CGPoint(x: cx, y: 41.5))
                crest.addLine(to: CGPoint(x: cx - 3.2, y: 38))
                crest.addLine(to: CGPoint(x: cx - 5.2, y: 24))
                crest.closeSubpath()
                headCtx.fill(crest, with: .linearGradient(Gradient(colors: [ivory, orangeHi, orangeDeep]), startPoint: CGPoint(x: cx, y: 10), endPoint: CGPoint(x: cx, y: 41)))
                headCtx.stroke(crest, with: .color(panelLine.opacity(0.75)), lineWidth: 0.85)
                headCtx.fill(Path(roundedRect: CGRect(x: cx - 0.9, y: 17, width: 1.8, height: 11), cornerRadius: 0.8), with: .color(gunmetal))

                // Deep recessed angular visor housing
                var visor = Path()
                visor.move(to: CGPoint(x: cx - 15.8, y: 39.5))
                visor.addLine(to: CGPoint(x: cx - 3.5, y: 43))
                visor.addLine(to: CGPoint(x: cx, y: 41.5))
                visor.addLine(to: CGPoint(x: cx + 3.5, y: 43))
                visor.addLine(to: CGPoint(x: cx + 15.8, y: 39.5))
                visor.addLine(to: CGPoint(x: cx + 13.8, y: 55.5))
                visor.addLine(to: CGPoint(x: cx, y: 58.5))
                visor.addLine(to: CGPoint(x: cx - 13.8, y: 55.5))
                visor.closeSubpath()
                headCtx.fill(visor, with: .color(gunmetal))
                headCtx.stroke(visor, with: .color(redShadow), lineWidth: 1.0)

                // Iconic FOUR razor-sharp angled emerald optical sensors (distinct upper/lower pairs!)
                let gazeX = headYaw * 0.55
                let opticPulse = 0.84 + 0.16 * sin(time * (mood == .speaking ? 9.5 : 3.4))
                let shutterScale: CGFloat = blinking ? 0.16 : 1.0

                func drawAngledOptic(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, tilt: CGFloat) {
                    let effH = max(0.8, h * shutterScale)
                    var lens = Path()
                    lens.move(to: CGPoint(x: x + gazeX - w * 0.5, y: y - tilt - effH * 0.45))
                    lens.addLine(to: CGPoint(x: x + gazeX + w * 0.5, y: y + tilt - effH * 0.45))
                    lens.addLine(to: CGPoint(x: x + gazeX + w * 0.42, y: y + tilt + effH * 0.55))
                    lens.addLine(to: CGPoint(x: x + gazeX - w * 0.42, y: y - tilt + effH * 0.55))
                    lens.closeSubpath()

                    // Soft glow + bright emerald core + crisp white specular glint
                    headCtx.fill(lens, with: .color(opticColor.opacity(0.30 * opticPulse)))
                    headCtx.stroke(lens, with: .color(opticColor.opacity(0.55 * opticPulse)), lineWidth: 1.4)
                    headCtx.fill(lens, with: .color(opticColor.opacity(opticPulse)))
                    if !blinking {
                        headCtx.fill(Path(ellipseIn: CGRect(x: x + gazeX - 0.8, y: y - 0.9, width: 1.7, height: 1.4)), with: .color(.white.opacity(0.85)))
                    }
                }

                // Upper wider predatory pair (angled sharply down toward nose bridge)
                drawAngledOptic(x: cx - 8.6, y: 45.2, w: 6.2, h: 3.0, tilt: 1.2)
                drawAngledOptic(x: cx + 8.6, y: 45.2, w: 6.2, h: 3.0, tilt: -1.2)
                // Lower tighter precision pair
                drawAngledOptic(x: cx - 7.4, y: 51.6, w: 4.8, h: 2.3, tilt: 0.8)
                drawAngledOptic(x: cx + 7.4, y: 51.6, w: 4.8, h: 2.3, tilt: -0.8)

                // Cheek armor side vents (gunmetal slits)
                for side in [-1.0, 1.0] as [CGFloat] {
                    headCtx.stroke(Path { p in
                        p.move(to: CGPoint(x: cx + side * 14.5, y: 56))
                        p.addLine(to: CGPoint(x: cx + side * 10.5, y: 64))
                    }, with: .color(panelLine.opacity(0.75)), lineWidth: 1.1)
                }

                // Sharp armored ivory jawline & articulated mandible (ONLY drops when actively streaming!)
                let jawDrop: CGFloat = mood == .speaking ? CGFloat(abs(sin(time * 9.0))) * 3.4 : 0
                if jawDrop > 0.3 {
                    // Glowing emerald vocal aperture inside jaw
                    headCtx.fill(Path(roundedRect: CGRect(x: cx - 5.8, y: 59.5, width: 11.6, height: 2.0 + jawDrop * 0.7), cornerRadius: 1.0), with: .color(gunmetal))
                    headCtx.fill(Path(roundedRect: CGRect(x: cx - 4.4, y: 60.2, width: 8.8, height: 1.1 + jawDrop * 0.45), cornerRadius: 0.6), with: .color(opticColor.opacity(0.92)))
                }

                var jaw = Path()
                jaw.move(to: CGPoint(x: cx - 10.5, y: 59.5 + jawDrop * 0.4))
                jaw.addLine(to: CGPoint(x: cx, y: 61.5 + jawDrop * 0.4))
                jaw.addLine(to: CGPoint(x: cx + 10.5, y: 59.5 + jawDrop * 0.4))
                jaw.addLine(to: CGPoint(x: cx + 7.2, y: 71.0 + jawDrop))
                jaw.addLine(to: CGPoint(x: cx, y: 75.5 + jawDrop))
                jaw.addLine(to: CGPoint(x: cx - 7.2, y: 71.0 + jawDrop))
                jaw.closeSubpath()
                headCtx.fill(jaw, with: .linearGradient(Gradient(colors: [ivory, ivoryShadow]), startPoint: CGPoint(x: cx - 8, y: 60), endPoint: CGPoint(x: cx + 8, y: 75)))
                headCtx.stroke(jaw, with: .color(panelLine.opacity(0.8)), lineWidth: 0.9)
                // Central chin seam line
                headCtx.stroke(Path { p in
                    p.move(to: CGPoint(x: cx, y: 62.5 + jawDrop * 0.4))
                    p.addLine(to: CGPoint(x: cx, y: 74.5 + jawDrop))
                }, with: .color(panelLine.opacity(0.35)), lineWidth: 0.8)
            }

            // E. Refined Miniature Anime Asuka Seated on the Right Shoulder Pylon (NOT a blobby chibi!)
            if s >= 22 {
                let ax: CGFloat = 76.5
                let seatY: CGFloat = 70.5 + pylonBreath * 0.5
                let wind = CGFloat(sin(time * 2.8))
                let wind2 = CGFloat(cos(time * 3.7 + 0.6))
                let asukaHeadTilt = Double(sin(time * 1.9 + 0.4)) * 4.5 + (mood == .listening ? -6.0 : 0)
                let bootKickDeg = Double(sin(time * (mood == .happy ? 7.0 : 2.3))) * (mood == .happy ? 14.0 : 7.0)

                let hairBase = Color(red: 0.80, green: 0.30, blue: 0.13)
                let hairHi = Color(red: 0.94, green: 0.47, blue: 0.22)
                let hairDeep = Color(red: 0.50, green: 0.15, blue: 0.07)
                let skin = Color(red: 0.99, green: 0.87, blue: 0.79)
                let skinShade = Color(red: 0.90, green: 0.73, blue: 0.64)
                let suitRed = Color(red: 0.84, green: 0.12, blue: 0.19)
                let suitDark = Color(red: 0.48, green: 0.05, blue: 0.10)
                let suitBlack = Color(red: 0.12, green: 0.12, blue: 0.16)

                // Flowing multi-strand auburn hair billowing behind her shoulders
                var backHairL = Path()
                backHairL.move(to: CGPoint(x: ax - 5.5, y: seatY - 26))
                backHairL.addCurve(to: CGPoint(x: ax - 13.5 + wind * 2.2, y: seatY - 3), control1: CGPoint(x: ax - 11, y: seatY - 19), control2: CGPoint(x: ax - 14 + wind, y: seatY - 11))
                backHairL.addLine(to: CGPoint(x: ax - 4.5 + wind * 1.2, y: seatY - 5))
                backHairL.closeSubpath()
                context.fill(backHairL, with: .linearGradient(Gradient(colors: [hairBase, hairDeep]), startPoint: CGPoint(x: ax - 6, y: seatY - 26), endPoint: CGPoint(x: ax - 12, y: seatY - 3)))

                var backHairR = Path()
                backHairR.move(to: CGPoint(x: ax + 4.5, y: seatY - 26))
                backHairR.addCurve(to: CGPoint(x: ax + 14.5 + wind2 * 2.4, y: seatY - 2), control1: CGPoint(x: ax + 11, y: seatY - 18), control2: CGPoint(x: ax + 15 + wind2, y: seatY - 10))
                backHairR.addLine(to: CGPoint(x: ax + 4.0 + wind2 * 1.1, y: seatY - 6))
                backHairR.closeSubpath()
                context.fill(backHairR, with: .linearGradient(Gradient(colors: [hairHi, hairBase, hairDeep]), startPoint: CGPoint(x: ax + 5, y: seatY - 26), endPoint: CGPoint(x: ax + 14, y: seatY - 2)))

                // Seated Plugsuit thighs & dangling shins over shoulder edge (clearly seated, not standing!)
                // Seated lap & knee fold shadow
                context.fill(Path(roundedRect: CGRect(x: ax - 5.2, y: seatY - 2.6, width: 10.6, height: 4.4), cornerRadius: 2.0), with: .color(suitDark))
                // Back dangling shin
                var legL = Path()
                legL.move(to: CGPoint(x: ax - 4.0, y: seatY + 0.5))
                legL.addLine(to: CGPoint(x: ax - 5.2, y: seatY + 11.2))
                legL.addLine(to: CGPoint(x: ax - 2.2, y: seatY + 11.6))
                legL.addLine(to: CGPoint(x: ax - 1.2, y: seatY + 0.5))
                legL.closeSubpath()
                context.fill(legL, with: .color(suitDark))
                context.fill(Path(roundedRect: CGRect(x: ax - 5.5, y: seatY + 10.0, width: 3.8, height: 2.2), cornerRadius: 0.9), with: .color(suitBlack))

                // Front swinging shin & boot
                context.drawLayer { legCtx in
                    legCtx.translateBy(x: ax + 2.2, y: seatY + 0.5)
                    legCtx.rotate(by: .degrees(bootKickDeg))
                    var legR = Path()
                    legR.move(to: CGPoint(x: -1.8, y: 0))
                    legR.addLine(to: CGPoint(x: -1.4, y: 11.4))
                    legR.addLine(to: CGPoint(x: 1.9, y: 11.2))
                    legR.addLine(to: CGPoint(x: 1.7, y: 0))
                    legR.closeSubpath()
                    legCtx.fill(legR, with: .color(suitRed))
                    legCtx.fill(Path(roundedRect: CGRect(x: -1.6, y: 9.8, width: 4.2, height: 2.3), cornerRadius: 0.9), with: .color(suitBlack))
                }

                // Slender Plugsuit 02 torso (defined waist, chest panel, black neck/wrist trim)
                var torso = Path()
                torso.move(to: CGPoint(x: ax - 4.8, y: seatY - 16))
                torso.addLine(to: CGPoint(x: ax + 4.8, y: seatY - 16))
                torso.addLine(to: CGPoint(x: ax + 3.4, y: seatY - 7))
                torso.addLine(to: CGPoint(x: ax + 5.2, y: seatY + 0.5))
                torso.addLine(to: CGPoint(x: ax - 5.0, y: seatY + 0.5))
                torso.addLine(to: CGPoint(x: ax - 3.4, y: seatY - 7))
                torso.closeSubpath()
                context.fill(torso, with: .linearGradient(Gradient(colors: [suitRed, suitDark]), startPoint: CGPoint(x: ax - 4, y: seatY - 16), endPoint: CGPoint(x: ax + 4, y: seatY)))
                // Orange plugsuit chest insert + black waist trim
                context.fill(Path(roundedRect: CGRect(x: ax - 2.6, y: seatY - 14.5, width: 5.2, height: 4.2), cornerRadius: 1.2), with: .color(orangeHi))
                context.fill(Path(roundedRect: CGRect(x: ax - 3.4, y: seatY - 8.2, width: 6.8, height: 2.0), cornerRadius: 0.8), with: .color(suitBlack))
                // Left hand resting confidently on hip
                context.stroke(Path { p in
                    p.move(to: CGPoint(x: ax - 4.5, y: seatY - 14.5))
                    p.addLine(to: CGPoint(x: ax - 7.8, y: seatY - 9.5))
                    p.addLine(to: CGPoint(x: ax - 4.2, y: seatY - 6.0))
                }, with: .color(suitRed), style: StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round))

                // Right animated gesturing arm (points confidently when speaking/searching, rests smoothly at idle)
                let armAngle: Double = {
                    switch mood {
                    case .speaking: return -46 + sin(time * 7.5) * 18
                    case .happy: return -68 + sin(time * 8.5) * 20
                    case .searching: return -35 + sin(time * 3.5) * 8
                    default: return -12 + sin(time * 2.0) * 6
                    }
                }()
                context.drawLayer { armCtx in
                    armCtx.translateBy(x: ax + 4.4, y: seatY - 14.2)
                    armCtx.rotate(by: .degrees(armAngle))
                    armCtx.stroke(Path { p in
                        p.move(to: .zero)
                        p.addLine(to: CGPoint(x: 6.8, y: -1.2))
                    }, with: .color(suitRed), style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
                    armCtx.fill(Path(ellipseIn: CGRect(x: 5.8, y: -2.4, width: 2.6, height: 2.6)), with: .color(skin))
                }

                // Delicate neck
                context.fill(Path(roundedRect: CGRect(x: ax - 1.5, y: seatY - 19.5, width: 3.0, height: 4.2), cornerRadius: 1.2), with: .color(skinShade))

                // Refined anime head (tapered chin — NOT a circle!)
                context.drawLayer { aHead in
                    let hx = ax
                    let hy = seatY - 25.5
                    aHead.translateBy(x: hx, y: hy)
                    aHead.rotate(by: .degrees(asukaHeadTilt))
                    aHead.translateBy(x: -hx, y: -hy)

                    var face = Path()
                    face.move(to: CGPoint(x: hx - 6.0, y: hy - 5.5))
                    face.addCurve(to: CGPoint(x: hx + 6.0, y: hy - 5.5), control1: CGPoint(x: hx - 5.5, y: hy - 10.5), control2: CGPoint(x: hx + 5.5, y: hy - 10.5))
                    face.addLine(to: CGPoint(x: hx + 5.6, y: hy + 1.8))
                    face.addQuadCurve(to: CGPoint(x: hx, y: hy + 6.6), control: CGPoint(x: hx + 4.2, y: hy + 5.8))
                    face.addQuadCurve(to: CGPoint(x: hx - 5.6, y: hy + 1.8), control: CGPoint(x: hx - 4.2, y: hy + 5.8))
                    face.closeSubpath()
                    aHead.fill(face, with: .color(skin))

                    // Tapered front bangs + side-framing locks
                    var bangs = Path()
                    bangs.move(to: CGPoint(x: hx - 7.0, y: hy + 1.5))
                    bangs.addCurve(to: CGPoint(x: hx, y: hy - 10.8), control1: CGPoint(x: hx - 8.2, y: hy - 7.5), control2: CGPoint(x: hx - 4.5, y: hy - 10.8))
                    bangs.addCurve(to: CGPoint(x: hx + 7.0, y: hy + 1.5), control1: CGPoint(x: hx + 4.5, y: hy - 10.8), control2: CGPoint(x: hx + 8.2, y: hy - 7.5))
                    bangs.addLine(to: CGPoint(x: hx + 5.2, y: hy - 1.5))
                    bangs.addLine(to: CGPoint(x: hx + 2.6, y: hy - 4.2))
                    bangs.addLine(to: CGPoint(x: hx + 0.5, y: hy - 0.6))
                    bangs.addLine(to: CGPoint(x: hx - 2.2, y: hy - 4.2))
                    bangs.addLine(to: CGPoint(x: hx - 5.0, y: hy - 1.2))
                    bangs.closeSubpath()
                    aHead.fill(bangs, with: .linearGradient(Gradient(colors: [hairHi, hairBase]), startPoint: CGPoint(x: hx, y: hy - 10.5), endPoint: CGPoint(x: hx, y: hy + 1)))

                    // Twin crimson A10 neural interface clips (angled accurately on crown!)
                    for side in [-1.0, 1.0] as [CGFloat] {
                        var clip = Path()
                        let cxClip = hx + side * 4.5
                        let cyClip = hy - 8.8
                        clip.addRoundedRect(in: CGRect(x: cxClip - 1.7, y: cyClip - 1.7, width: 3.4, height: 3.4), cornerSize: CGSize(width: 0.7, height: 0.7))
                        aHead.fill(clip, with: .color(Color(red: 0.96, green: 0.14, blue: 0.18)))
                        aHead.fill(Path(ellipseIn: CGRect(x: cxClip - 0.55, y: cyClip - 0.55, width: 1.1, height: 1.1)), with: .color(.white.opacity(0.9)))
                    }

                    // Crisp anime eyes with subtle white sclera, cerulean iris & delicate upper lashes
                    for ex in [hx - 2.45, hx + 2.45] {
                        if blinking {
                            aHead.stroke(Path { p in
                                p.move(to: CGPoint(x: ex - 1.4, y: hy + 0.9)); p.addLine(to: CGPoint(x: ex + 1.4, y: hy + 0.9))
                            }, with: .color(panelLine), lineWidth: 0.9)
                        } else {
                            aHead.fill(Path(roundedRect: CGRect(x: ex - 1.45, y: hy - 0.35, width: 2.9, height: 2.2), cornerRadius: 0.9), with: .color(.white))
                            aHead.fill(Path(ellipseIn: CGRect(x: ex - 0.95, y: hy - 0.25, width: 1.9, height: 2.0)), with: .color(Color(red: 0.14, green: 0.52, blue: 0.92)))
                            aHead.fill(Path(ellipseIn: CGRect(x: ex - 0.45, y: hy + 0.15, width: 0.85, height: 0.85)), with: .color(panelLine))
                            aHead.fill(Path(ellipseIn: CGRect(x: ex - 0.65, y: hy - 0.05, width: 0.65, height: 0.65)), with: .color(.white))
                            aHead.stroke(Path { p in
                                p.move(to: CGPoint(x: ex - 1.55, y: hy - 0.1))
                                p.addQuadCurve(to: CGPoint(x: ex + 1.55, y: hy - 0.1), control: CGPoint(x: ex, y: hy - 1.15))
                            }, with: .color(panelLine.opacity(0.9)), style: StrokeStyle(lineWidth: 0.85, lineCap: .round))
                        }
                    }

                    // Confident smirk (ONLY opens when actively streaming!)
                    if mood == .speaking {
                        aHead.fill(Path(ellipseIn: CGRect(x: hx - 1.1, y: hy + 3.4, width: 2.2, height: 1.1 + CGFloat(abs(sin(time * 9.0))) * 1.2)), with: .color(Color(red: 0.78, green: 0.22, blue: 0.28)))
                    } else {
                        aHead.stroke(Path { p in
                            p.move(to: CGPoint(x: hx - 1.4, y: hy + 4.0))
                            p.addQuadCurve(to: CGPoint(x: hx + 1.7, y: hy + 3.6), control: CGPoint(x: hx + 0.2, y: hy + 5.0))
                        }, with: .color(Color(red: 0.42, green: 0.18, blue: 0.20)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
                    }
                }
            }
        }
    }

    // MARK: - 2. Full-Body Refined Anime Shinji Ikari (Tokyo-3 Uniform + SDAT + Headphones, Grounded Stance)

    private var fullBodyShinji: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            // Scale full-body figure +9% centered vertically so head-to-sneakers fills the Buddy stage cleanly
            context.translateBy(x: 50, y: 55)
            context.scaleBy(x: 1.09, y: 1.09)
            context.translateBy(x: -50, y: -57)

            let hairDark = Color(red: 0.13, green: 0.11, blue: 0.13)
            let hairMid = Color(red: 0.23, green: 0.19, blue: 0.21)
            let hairHi = Color(red: 0.40, green: 0.36, blue: 0.43)
            let skin = Color(red: 0.98, green: 0.86, blue: 0.78)
            let skinShade = Color(red: 0.87, green: 0.71, blue: 0.62)
            let shirtLight = Color(red: 0.94, green: 0.96, blue: 0.99)
            let shirtShade = Color(red: 0.77, green: 0.82, blue: 0.90)
            let trouserDark = Color(red: 0.13, green: 0.15, blue: 0.21)
            let trouserMid = Color(red: 0.21, green: 0.24, blue: 0.33)
            let eyeSlate = Color(red: 0.24, green: 0.46, blue: 0.74)
            let sdatBlue = Color(red: 0.24, green: 0.68, blue: 0.96)
            let ink = Color(red: 0.08, green: 0.08, blue: 0.11)

            // Grounded skeletal kinematics: feet stay planted; hips/torso gently shift weight & breathe!
            let weightShift = CGFloat(sin(time * 1.45)) * 1.4
            let breathY = CGFloat(sin(time * 2.1)) * 0.75
            let hairSway = CGFloat(sin(time * 2.4)) * 1.3
            let headTiltDeg: Double = {
                switch mood {
                case .listening: return -6.5
                case .thinking: return 5.5 + sin(time * 1.3) * 3.5
                case .searching: return sin(time * 3.6) * 5.0
                case .happy: return sin(time * 4.8) * 3.5
                default: return sin(time * 1.45 - 0.3) * 2.4
                }
            }()

            // A. Soft grounded shadow under planted sneakers (anchors full-body figure — zero midair bobbing!)
            context.fill(Path(ellipseIn: CGRect(x: 31, y: 92.5, width: 38, height: 5.5)), with: .color(.black.opacity(0.45)))

            // B. Planted Legs & Tokyo-3 Trousers (y: 59 -> 92)
            let hipX: CGFloat = 50.0 + weightShift * 0.65
            let hipY: CGFloat = 60.0 + breathY * 0.3

            // Left leg (slightly forward/relaxed)
            var leftLeg = Path()
            leftLeg.move(to: CGPoint(x: hipX - 8.2, y: hipY))
            leftLeg.addLine(to: CGPoint(x: hipX - 0.8, y: hipY + 2))
            leftLeg.addLine(to: CGPoint(x: 46.8, y: 90.0))
            leftLeg.addLine(to: CGPoint(x: 38.6, y: 90.0))
            leftLeg.closeSubpath()
            context.fill(leftLeg, with: .linearGradient(Gradient(colors: [trouserMid, trouserDark]), startPoint: CGPoint(x: 41, y: hipY), endPoint: CGPoint(x: 44, y: 90)))

            // Right leg
            var rightLeg = Path()
            rightLeg.move(to: CGPoint(x: hipX + 0.8, y: hipY + 2))
            rightLeg.addLine(to: CGPoint(x: hipX + 8.2, y: hipY))
            rightLeg.addLine(to: CGPoint(x: 61.4, y: 90.0))
            rightLeg.addLine(to: CGPoint(x: 53.2, y: 90.0))
            rightLeg.closeSubpath()
            context.fill(rightLeg, with: .linearGradient(Gradient(colors: [trouserMid, trouserDark]), startPoint: CGPoint(x: 54, y: hipY), endPoint: CGPoint(x: 59, y: 90)))

            // Classic black-and-white sneakers firmly planted
            for (sx, facing) in [(37.0, -1.0), (52.8, 1.0)] as [(CGFloat, CGFloat)] {
                let shoeRect = CGRect(x: sx, y: 89.2, width: 10.2, height: 5.2)
                context.fill(Path(roundedRect: shoeRect, cornerRadius: 2.2), with: .color(Color(red: 0.14, green: 0.15, blue: 0.19)))
                // White rubber sole & toe cap
                context.fill(Path(roundedRect: CGRect(x: sx, y: 92.8, width: 10.2, height: 1.7), cornerRadius: 0.8), with: .color(shirtLight))
                context.fill(Path(roundedRect: CGRect(x: facing < 0 ? sx + 0.4 : sx + 6.4, y: 90.2, width: 3.4, height: 2.4), cornerRadius: 1.0), with: .color(shirtLight.opacity(0.88)))
            }

            // C. Upper Body — White Short-Sleeve Tokyo-3 Uniform Shirt + Belt + Arms (y: 37 -> 62)
            let torsoX: CGFloat = 50.0 + weightShift
            let shoulderY: CGFloat = 38.5 + breathY

            // Left arm holding signature SDAT cassette player!
            let sdatThumbPulse = CGFloat(sin(time * 3.2)) * 1.2
            context.drawLayer { lArm in
                let shoulderPt = CGPoint(x: torsoX - 9.5, y: shoulderY + 3.0)
                let elbowPt = CGPoint(x: torsoX - 15.5, y: shoulderY + 13.5)
                let handPt = CGPoint(x: torsoX - 10.5, y: shoulderY + 18.0 + sdatThumbPulse * 0.5)
                // Short white sleeve
                var sleeve = Path()
                sleeve.move(to: CGPoint(x: shoulderPt.x + 1, y: shoulderPt.y - 2.2))
                sleeve.addLine(to: CGPoint(x: shoulderPt.x - 5.2, y: shoulderPt.y + 6.5))
                sleeve.addLine(to: CGPoint(x: shoulderPt.x - 0.5, y: shoulderPt.y + 8.5))
                sleeve.addLine(to: CGPoint(x: shoulderPt.x + 3.0, y: shoulderPt.y + 2.0))
                sleeve.closeSubpath()
                lArm.fill(sleeve, with: .linearGradient(Gradient(colors: [shirtLight, shirtShade]), startPoint: shoulderPt, endPoint: elbowPt))
                // Slender forearm
                lArm.stroke(Path { p in
                    p.move(to: CGPoint(x: shoulderPt.x - 2.4, y: shoulderPt.y + 6.8))
                    p.addLine(to: elbowPt)
                    p.addLine(to: handPt)
                }, with: .color(skin), style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round))
                // Signature SDAT cassette player in hand!
                lArm.fill(Path(roundedRect: CGRect(x: handPt.x - 4.2, y: handPt.y - 3.6, width: 6.4, height: 8.6), cornerRadius: 1.5), with: .color(Color(red: 0.19, green: 0.22, blue: 0.29)))
                lArm.fill(Path(roundedRect: CGRect(x: handPt.x - 3.2, y: handPt.y - 2.4, width: 4.4, height: 2.6), cornerRadius: 0.6), with: .color(sdatBlue.opacity(0.85)))
                lArm.fill(Path(ellipseIn: CGRect(x: handPt.x - 1.6, y: handPt.y + 0.8, width: 3.2, height: 3.2)), with: .color(skin))
                // Thin headphone cable curving cleanly up from SDAT to collar
                lArm.stroke(Path { p in
                    p.move(to: CGPoint(x: handPt.x - 1.0, y: handPt.y - 3.4))
                    p.addQuadCurve(to: CGPoint(x: torsoX - 4.5, y: shoulderY + 1.5), control: CGPoint(x: torsoX - 16, y: shoulderY + 7))
                }, with: .color(.white.opacity(0.32)), style: StrokeStyle(lineWidth: 0.75, lineCap: .round))
            }

            // Right articulated arm (expressive per mood: hand-to-chin when thinking, gesturing when speaking, small wave when happy!)
            context.drawLayer { rArm in
                let shoulderPt = CGPoint(x: torsoX + 9.5, y: shoulderY + 3.0)
                var sleeve = Path()
                sleeve.move(to: CGPoint(x: shoulderPt.x - 1, y: shoulderPt.y - 2.2))
                sleeve.addLine(to: CGPoint(x: shoulderPt.x + 5.2, y: shoulderPt.y + 6.5))
                sleeve.addLine(to: CGPoint(x: shoulderPt.x + 0.5, y: shoulderPt.y + 8.5))
                sleeve.addLine(to: CGPoint(x: shoulderPt.x - 3.0, y: shoulderPt.y + 2.0))
                sleeve.closeSubpath()
                rArm.fill(sleeve, with: .linearGradient(Gradient(colors: [shirtLight, shirtShade]), startPoint: shoulderPt, endPoint: CGPoint(x: shoulderPt.x + 5, y: shoulderPt.y + 9)))

                let elbowPt: CGPoint
                let handPt: CGPoint
                switch mood {
                case .thinking:
                    // Thoughtful hand raised near chin
                    elbowPt = CGPoint(x: torsoX + 15.5, y: shoulderY + 11.5)
                    handPt = CGPoint(x: torsoX + 5.5, y: shoulderY - 1.5 + CGFloat(sin(time * 2.0)) * 0.9)
                case .speaking:
                    // Expressive conversational gesture while streaming
                    let g = CGFloat(sin(time * 6.5)) * 2.6
                    elbowPt = CGPoint(x: torsoX + 16.0, y: shoulderY + 12.5)
                    handPt = CGPoint(x: torsoX + 20.5, y: shoulderY + 6.0 + g)
                case .happy:
                    // Warm wave!
                    let w = CGFloat(sin(time * 8.0)) * 3.8
                    elbowPt = CGPoint(x: torsoX + 17.0, y: shoulderY + 8.0)
                    handPt = CGPoint(x: torsoX + 21.5 + w, y: shoulderY - 4.0)
                case .searching:
                    elbowPt = CGPoint(x: torsoX + 16.0, y: shoulderY + 11.0)
                    handPt = CGPoint(x: torsoX + 18.0, y: shoulderY + 4.5 + CGFloat(sin(time * 4.0)) * 1.5)
                default:
                    // Natural relaxed arm sway
                    let sway = CGFloat(sin(time * 1.45 + 0.5)) * 1.8
                    elbowPt = CGPoint(x: torsoX + 14.0, y: shoulderY + 13.5)
                    handPt = CGPoint(x: torsoX + 14.5 + sway, y: shoulderY + 23.0)
                }

                rArm.stroke(Path { p in
                    p.move(to: CGPoint(x: shoulderPt.x + 2.4, y: shoulderPt.y + 6.8))
                    p.addLine(to: elbowPt)
                    p.addLine(to: handPt)
                }, with: .color(skin), style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round))
                rArm.fill(Path(ellipseIn: CGRect(x: handPt.x - 1.9, y: handPt.y - 1.9, width: 3.8, height: 3.8)), with: .color(skin))
            }

            // Crisp Tokyo-3 dress shirt torso
            var shirt = Path()
            shirt.move(to: CGPoint(x: torsoX - 9.8, y: shoulderY + 1.5))
            shirt.addQuadCurve(to: CGPoint(x: torsoX + 9.8, y: shoulderY + 1.5), control: CGPoint(x: torsoX, y: shoulderY - 1.0))
            shirt.addLine(to: CGPoint(x: hipX + 8.2, y: hipY + 0.5))
            shirt.addLine(to: CGPoint(x: hipX - 8.2, y: hipY + 0.5))
            shirt.closeSubpath()
            context.fill(shirt, with: .linearGradient(Gradient(colors: [shirtLight, shirtShade]), startPoint: CGPoint(x: torsoX - 8, y: shoulderY), endPoint: CGPoint(x: torsoX + 8, y: hipY)))
            // Shirt placket & subtle pocket
            context.stroke(Path { p in
                p.move(to: CGPoint(x: torsoX, y: shoulderY + 4))
                p.addLine(to: CGPoint(x: hipX, y: hipY))
            }, with: .color(trouserMid.opacity(0.24)), lineWidth: 0.9)
            context.stroke(Path(roundedRect: CGRect(x: torsoX + 2.6, y: shoulderY + 8.5, width: 4.2, height: 4.5), cornerRadius: 0.8), with: .color(trouserMid.opacity(0.25)), lineWidth: 0.7)
            // Belt & silver buckle
            context.fill(Path(roundedRect: CGRect(x: hipX - 8.4, y: hipY - 1.4, width: 16.8, height: 2.8), cornerRadius: 0.8), with: .color(ink))
            context.fill(Path(roundedRect: CGRect(x: hipX - 1.8, y: hipY - 1.2, width: 3.6, height: 2.4), cornerRadius: 0.5), with: .color(Color(white: 0.78)))

            // Open shirt collar V + neck
            context.fill(Path(roundedRect: CGRect(x: torsoX - 2.6, y: shoulderY - 5.2, width: 5.2, height: 8.5), cornerRadius: 2.0), with: .color(skinShade))
            for side in [-1.0, 1.0] as [CGFloat] {
                var collar = Path()
                collar.move(to: CGPoint(x: torsoX + side * 3.0, y: shoulderY - 0.8))
                collar.addLine(to: CGPoint(x: torsoX + side * 6.4, y: shoulderY + 2.8))
                collar.addLine(to: CGPoint(x: torsoX, y: shoulderY + 5.8))
                collar.closeSubpath()
                context.fill(collar, with: .color(shirtLight))
                context.stroke(collar, with: .color(shirtShade), lineWidth: 0.6)
            }

            // Retro headphones resting around neck (when not listening; moves over ears when listening!)
            let wearingHeadphones = (mood == .listening)
            if !wearingHeadphones {
                context.stroke(Path { p in
                    p.move(to: CGPoint(x: torsoX - 5.2, y: shoulderY + 1.5))
                    p.addQuadCurve(to: CGPoint(x: torsoX + 5.2, y: shoulderY + 1.5), control: CGPoint(x: torsoX, y: shoulderY + 5.5))
                }, with: .color(Color(white: 0.72)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                context.fill(Path(roundedRect: CGRect(x: torsoX - 7.0, y: shoulderY - 0.5, width: 3.2, height: 4.6), cornerRadius: 1.3), with: .color(Color(red: 0.16, green: 0.18, blue: 0.24)))
                context.fill(Path(roundedRect: CGRect(x: torsoX + 3.8, y: shoulderY - 0.5, width: 3.2, height: 4.6), cornerRadius: 1.3), with: .color(Color(red: 0.16, green: 0.18, blue: 0.24)))
            }

            // D. Refined Anime Head (proper 1:3.5 full-body proportion, tapered chin, layered dark-brown hair!)
            context.drawLayer { headCtx in
                let hx: CGFloat = torsoX
                let hy: CGFloat = shoulderY - 14.8
                headCtx.translateBy(x: hx, y: hy + 8)
                headCtx.rotate(by: .degrees(headTiltDeg))
                headCtx.translateBy(x: -hx, y: -(hy + 8))

                // Back hair silhouette
                headCtx.fill(Path(ellipseIn: CGRect(x: hx - 12.6, y: hy - 14.0, width: 25.2, height: 23.5)), with: .linearGradient(Gradient(colors: [hairMid, hairDark]), startPoint: CGPoint(x: hx - 6, y: hy - 14), endPoint: CGPoint(x: hx + 8, y: hy + 10)))

                // Subtle ears
                headCtx.fill(Path(ellipseIn: CGRect(x: hx - 11.4, y: hy - 1.5, width: 3.0, height: 5.2)), with: .color(skinShade))
                headCtx.fill(Path(ellipseIn: CGRect(x: hx + 8.4, y: hy - 1.5, width: 3.0, height: 5.2)), with: .color(skinShade))

                // Refined tapered anime face (clean cheekbones + pointed chin — zero chibi roundness!)
                var face = Path()
                face.move(to: CGPoint(x: hx - 9.8, y: hy - 7.0))
                face.addCurve(to: CGPoint(x: hx + 9.8, y: hy - 7.0), control1: CGPoint(x: hx - 9.0, y: hy - 13.5), control2: CGPoint(x: hx + 9.0, y: hy - 13.5))
                face.addLine(to: CGPoint(x: hx + 9.3, y: hy + 2.5))
                face.addQuadCurve(to: CGPoint(x: hx, y: hy + 11.2), control: CGPoint(x: hx + 7.2, y: hy + 9.4))
                face.addQuadCurve(to: CGPoint(x: hx - 9.3, y: hy + 2.5), control: CGPoint(x: hx - 7.2, y: hy + 9.4))
                face.closeSubpath()
                headCtx.fill(face, with: .linearGradient(Gradient(colors: [skin, Color(red: 0.95, green: 0.81, blue: 0.72)]), startPoint: CGPoint(x: hx, y: hy - 8), endPoint: CGPoint(x: hx, y: hy + 11)))

                // Layered natural Shinji bangs (curved parted anime strands swaying softly!)
                var bangs = Path()
                bangs.move(to: CGPoint(x: hx - 12.2, y: hy + 1.2))
                bangs.addCurve(to: CGPoint(x: hx, y: hy - 14.8), control1: CGPoint(x: hx - 13.5, y: hy - 10.5), control2: CGPoint(x: hx - 6.8, y: hy - 14.8))
                bangs.addCurve(to: CGPoint(x: hx + 12.2, y: hy + 1.2), control1: CGPoint(x: hx + 6.8, y: hy - 14.8), control2: CGPoint(x: hx + 13.5, y: hy - 10.5))
                bangs.addLine(to: CGPoint(x: hx + 10.0, y: hy + 3.2))
                bangs.addQuadCurve(to: CGPoint(x: hx + 7.4 + hairSway * 0.4, y: hy - 4.2), control: CGPoint(x: hx + 9.6, y: hy - 2.0))
                bangs.addQuadCurve(to: CGPoint(x: hx + 4.8 + hairSway * 0.7, y: hy + 0.5), control: CGPoint(x: hx + 6.8, y: hy - 0.5))
                bangs.addQuadCurve(to: CGPoint(x: hx + 1.6 + hairSway * 0.5, y: hy - 5.2), control: CGPoint(x: hx + 3.8, y: hy - 3.6))
                bangs.addQuadCurve(to: CGPoint(x: hx - 1.2 + hairSway * 0.8, y: hy + 0.2), control: CGPoint(x: hx + 0.4, y: hy - 1.2))
                bangs.addQuadCurve(to: CGPoint(x: hx - 4.8 + hairSway * 0.5, y: hy - 4.8), control: CGPoint(x: hx - 2.8, y: hy - 3.8))
                bangs.addQuadCurve(to: CGPoint(x: hx - 7.8 + hairSway * 0.3, y: hy + 0.6), control: CGPoint(x: hx - 6.2, y: hy - 1.0))
                bangs.addLine(to: CGPoint(x: hx - 10.0, y: hy + 3.2))
                bangs.closeSubpath()
                headCtx.fill(bangs, with: .linearGradient(Gradient(colors: [hairMid, hairDark]), startPoint: CGPoint(x: hx, y: hy - 14.5), endPoint: CGPoint(x: hx, y: hy + 3)))

                // Subtle cool anime hair rim highlight
                headCtx.stroke(Path { p in
                    p.move(to: CGPoint(x: hx - 6.5, y: hy - 9.5))
                    p.addQuadCurve(to: CGPoint(x: hx + 6.5, y: hy - 9.5), control: CGPoint(x: hx, y: hy - 12.2))
                }, with: .color(hairHi.opacity(0.45)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))

                // If listening, render headphones over Shinji's ears!
                if wearingHeadphones {
                    headCtx.stroke(Path { p in
                        p.move(to: CGPoint(x: hx - 12.2, y: hy - 1.0))
                        p.addCurve(to: CGPoint(x: hx + 12.2, y: hy - 1.0), control1: CGPoint(x: hx - 13, y: hy - 17.5), control2: CGPoint(x: hx + 13, y: hy - 17.5))
                    }, with: .color(Color(white: 0.78)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
                    headCtx.fill(Path(roundedRect: CGRect(x: hx - 14.2, y: hy - 3.5, width: 3.6, height: 6.8), cornerRadius: 1.5), with: .color(trouserDark))
                    headCtx.fill(Path(roundedRect: CGRect(x: hx + 10.6, y: hy - 3.5, width: 3.6, height: 6.8), cornerRadius: 1.5), with: .color(trouserDark))
                }

                // Refined anime eyes (crisp upper lash, sleek slate-blue iris, tiny glint — no cartoon circles!)
                let gazeX: CGFloat = mood == .searching ? CGFloat(sin(time * 4.2)) * 1.3 : (mood == .thinking ? CGFloat(sin(time * 1.4)) * 0.9 : 0)
                let ey: CGFloat = hy + 1.4
                for (ex, side) in [(hx - 4.3, -1.0), (hx + 4.3, 1.0)] as [(CGFloat, CGFloat)] {
                    // Subtle expressive eyebrows
                    let browLift: CGFloat = mood == .thinking ? -0.8 : (mood == .happy ? -0.6 : 0)
                    let browTilt: CGFloat = mood == .thinking ? side * 0.7 : -side * 0.4
                    headCtx.stroke(Path { p in
                        p.move(to: CGPoint(x: ex - 2.3, y: ey - 3.8 + browLift + browTilt))
                        p.addLine(to: CGPoint(x: ex + 2.3, y: ey - 3.8 + browLift - browTilt))
                    }, with: .color(hairDark.opacity(0.8)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))

                    if mood == .happy {
                        headCtx.stroke(Path { p in
                            p.move(to: CGPoint(x: ex - 2.2, y: ey + 0.5))
                            p.addQuadCurve(to: CGPoint(x: ex + 2.2, y: ey + 0.5), control: CGPoint(x: ex, y: ey - 1.9))
                        }, with: .color(ink), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                    } else if blinking {
                        headCtx.stroke(Path { p in
                            p.move(to: CGPoint(x: ex - 2.2, y: ey + 0.3))
                            p.addLine(to: CGPoint(x: ex + 2.2, y: ey + 0.3))
                        }, with: .color(ink), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                    } else {
                        // Crisp almond sclera
                        headCtx.fill(Path(roundedRect: CGRect(x: ex - 2.3, y: ey - 1.5, width: 4.6, height: 3.1), cornerRadius: 1.3), with: .color(.white))
                        // Slate-blue iris
                        headCtx.fill(Path(ellipseIn: CGRect(x: ex + gazeX - 1.4, y: ey - 1.3, width: 2.8, height: 2.8)), with: .linearGradient(Gradient(colors: [Color(red: 0.12, green: 0.22, blue: 0.38), eyeSlate]), startPoint: CGPoint(x: ex, y: ey - 1.3), endPoint: CGPoint(x: ex, y: ey + 1.5)))
                        // Deep pupil + tiny clean highlight
                        headCtx.fill(Path(ellipseIn: CGRect(x: ex + gazeX - 0.6, y: ey - 0.5, width: 1.2, height: 1.2)), with: .color(ink))
                        headCtx.fill(Path(ellipseIn: CGRect(x: ex + gazeX - 1.0, y: ey - 1.0, width: 0.85, height: 0.85)), with: .color(.white))
                        // Sharp upper eyelash line
                        headCtx.stroke(Path { p in
                            p.move(to: CGPoint(x: ex - 2.6, y: ey - 0.8))
                            p.addQuadCurve(to: CGPoint(x: ex + 2.6, y: ey - 0.8), control: CGPoint(x: ex, y: ey - 2.4))
                        }, with: .color(ink), style: StrokeStyle(lineWidth: 1.35, lineCap: .round))
                    }
                }

                // Subtle nose shadow dot
                headCtx.fill(Path(ellipseIn: CGRect(x: hx - 0.4, y: hy + 4.2, width: 0.8, height: 0.9)), with: .color(skinShade))

                // Restrained, natural anime mouth (ONLY opens while actively streaming!)
                if mood == .speaking {
                    let openH = 1.0 + CGFloat(abs(sin(time * 8.6))) * 2.1
                    headCtx.fill(Path(ellipseIn: CGRect(x: hx - 1.5, y: hy + 6.4, width: 3.0, height: openH)), with: .color(Color(red: 0.72, green: 0.30, blue: 0.32)))
                } else if mood == .happy {
                    headCtx.stroke(Path { p in
                        p.move(to: CGPoint(x: hx - 2.0, y: hy + 6.8))
                        p.addQuadCurve(to: CGPoint(x: hx + 2.0, y: hy + 6.8), control: CGPoint(x: hx, y: hy + 8.6))
                    }, with: .color(Color(red: 0.42, green: 0.25, blue: 0.24)), style: StrokeStyle(lineWidth: 1.05, lineCap: .round))
                } else {
                    headCtx.stroke(Path { p in
                        p.move(to: CGPoint(x: hx - 1.6, y: hy + 7.2))
                        p.addQuadCurve(to: CGPoint(x: hx + 1.6, y: hy + 7.0), control: CGPoint(x: hx, y: hy + 7.6))
                    }, with: .color(Color(red: 0.44, green: 0.27, blue: 0.26)), style: StrokeStyle(lineWidth: 0.95, lineCap: .round))
                }
            }

            // E. Subtle floating SDAT sound wisps rising from headphones while idle/listening
            if s >= 28 && (mood == .idle || mood == .listening) {
                for i in 0..<2 {
                    let p = (time * 0.42 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1.0)
                    let wx = 70.0 + CGFloat(sin(p * .pi * 2 + Double(i))) * 4.0
                    let wy = 36.0 - CGFloat(p) * 20.0
                    let op = sin(p * .pi) * 0.55
                    context.stroke(Path { path in
                        path.move(to: CGPoint(x: wx - 2.5, y: wy))
                        path.addQuadCurve(to: CGPoint(x: wx + 2.5, y: wy - 2.0), control: CGPoint(x: wx, y: wy - 3.2))
                    }, with: .color(sdatBlue.opacity(op)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                }
            }
        }
    }

    // MARK: - 3. Pip — Living Liquid Plasma Orb with Counter-Rotating Energy Arcs & Acoustic Ripples

    private var pipPlasmaCore: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            let cx: CGFloat = 50, cy: CGFloat = 50
            let ink = Color(red: 0.08, green: 0.06, blue: 0.14)

            // Counter-rotating dual plasma rings
            for ring in 0..<2 {
                let dir: Double = ring == 0 ? 1.0 : -1.4
                let angle = time * (mood == .searching ? 2.4 : 1.1) * dir
                let rad: CGFloat = ring == 0 ? 41 : 35
                var arc = Path()
                arc.addArc(center: CGPoint(x: cx, y: cy), radius: rad, startAngle: .radians(angle), endAngle: .radians(angle + .pi * 0.72), clockwise: false)
                context.stroke(arc, with: .color(color.opacity(ring == 0 ? 0.55 : 0.35)), style: StrokeStyle(lineWidth: ring == 0 ? 2.4 : 1.6, lineCap: .round))
            }

            // Acoustic voice ripples ONLY while streaming
            if mood == .speaking {
                let p = (time * 1.4).truncatingRemainder(dividingBy: 1.0)
                context.stroke(Path(ellipseIn: CGRect(x: cx - 28 - CGFloat(p) * 18, y: cy - 28 - CGFloat(p) * 18, width: 56 + CGFloat(p) * 36, height: 56 + CGFloat(p) * 36)), with: .color(color.opacity((1.0 - p) * 0.65)), lineWidth: 2.0)
            }

            // Smooth 12-point organic liquid-morphing sphere
            var blob = Path()
            let steps = 24
            var pts: [CGPoint] = []
            for i in 0..<steps {
                let theta = Double(i) / Double(steps) * .pi * 2.0
                let wobble = sin(theta * 3.0 + time * 2.6) * 2.2 + cos(theta * 2.0 - time * 1.9) * 1.8
                let r = 29.0 + wobble
                pts.append(CGPoint(x: cx + CGFloat(cos(theta) * r), y: cy + CGFloat(sin(theta) * r)))
            }
            if let first = pts.first {
                blob.move(to: first)
                for i in 0..<steps {
                    let cur = pts[i]
                    let nxt = pts[(i + 1) % steps]
                    let mid = CGPoint(x: (cur.x + nxt.x) * 0.5, y: (cur.y + nxt.y) * 0.5)
                    blob.addQuadCurve(to: mid, control: cur)
                }
                blob.closeSubpath()
            }
            context.fill(blob, with: .radialGradient(Gradient(colors: [.white.opacity(0.9), color, color.opacity(0.68)]), center: CGPoint(x: 42, y: 38), startRadius: 4, endRadius: 34))

            // Swirling inner plasma highlight
            let swirlX = cx + CGFloat(cos(time * 1.9)) * 7
            let swirlY = cy - 6 + CGFloat(sin(time * 2.3)) * 5
            context.fill(Path(ellipseIn: CGRect(x: swirlX - 11, y: swirlY - 6, width: 22, height: 12)), with: .color(.white.opacity(0.24)))

            // Crisp expressive eyes & mouth
            drawSleekCompanionFace(in: &context, cx: cx, eyeY: 48, mouthY: 60, ink: ink)
        }
    }

    // MARK: - 4. Mochi — Grounded Articulated Cat (S-Curve Tail Swish, Asymmetric Ear Flicks, Whiskers, Kneading Paws)

    private var mochiArticulatedCat: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            let ink = Color(red: 0.09, green: 0.07, blue: 0.13)

            // Grounded shadow
            context.fill(Path(ellipseIn: CGRect(x: 24, y: 86, width: 52, height: 7)), with: .color(.black.opacity(0.36)))

            // S-curve swishing tail behind body
            let tailWave = CGFloat(sin(time * (mood == .happy ? 5.2 : 2.3)))
            let tailWave2 = CGFloat(cos(time * (mood == .happy ? 5.2 : 2.3) - 0.7))
            var tail = Path()
            tail.move(to: CGPoint(x: 68, y: 74))
            tail.addCurve(
                to: CGPoint(x: 84 + tailWave * 7, y: 36 + tailWave2 * 5),
                control1: CGPoint(x: 86, y: 72),
                control2: CGPoint(x: 74 + tailWave * 8, y: 52)
            )
            context.stroke(tail, with: .color(color.opacity(0.88)), style: StrokeStyle(lineWidth: 7.5, lineCap: .round))

            // Independent asymmetric ear flicks!
            let leftCycle = time.truncatingRemainder(dividingBy: 4.3)
            let leftFlick: Double = (leftCycle > 3.9 && leftCycle < 4.2) ? sin((leftCycle - 3.9) / 0.3 * .pi) * -14.0 : sin(time * 1.4) * 2.5
            let rightCycle = (time + 2.1).truncatingRemainder(dividingBy: 5.1)
            let rightFlick: Double = (rightCycle > 4.7 && rightCycle < 5.0) ? sin((rightCycle - 4.7) / 0.3 * .pi) * 14.0 : -sin(time * 1.4) * 2.5

            let headTilt = Double(sin(time * 1.5)) * 3.5 + (mood == .listening ? -6.0 : 0)
            let purrScale = 1.0 + CGFloat(sin(time * 4.5)) * 0.015

            // Seated sleek torso
            var body = Path()
            body.addRoundedRect(in: CGRect(x: 28, y: 54, width: 44, height: 34), cornerSize: CGSize(width: 20, height: 18))
            context.fill(body, with: .linearGradient(Gradient(colors: [color, color.opacity(0.74)]), startPoint: CGPoint(x: 36, y: 54), endPoint: CGPoint(x: 64, y: 88)))
            // Soft chest fur patch
            context.fill(Path(ellipseIn: CGRect(x: 41, y: 63, width: 18, height: 18)), with: .color(.white.opacity(0.18)))

            // Gently alternating kneading front paws
            let pawLiftL = CGFloat(max(0, sin(time * 3.2))) * 3.2
            let pawLiftR = CGFloat(max(0, sin(time * 3.2 + .pi))) * 3.2
            context.fill(Path(ellipseIn: CGRect(x: 33, y: 81 - pawLiftL, width: 13, height: 8)), with: .color(color.opacity(0.96)))
            context.fill(Path(ellipseIn: CGRect(x: 54, y: 81 - pawLiftR, width: 13, height: 8)), with: .color(color.opacity(0.96)))

            // Articulated Cat Head + Independently Flicking Ears + Flexing Whiskers
            context.drawLayer { headCtx in
                headCtx.translateBy(x: 50, y: 46)
                headCtx.rotate(by: .degrees(headTilt))
                headCtx.scaleBy(x: purrScale, y: 2.0 - purrScale)
                headCtx.translateBy(x: -50, y: -46)

                // Left ear
                headCtx.drawLayer { eL in
                    eL.translateBy(x: 32, y: 31)
                    eL.rotate(by: .degrees(leftFlick))
                    var ear = Path()
                    ear.move(to: CGPoint(x: -7, y: 6)); ear.addLine(to: CGPoint(x: -9, y: -17)); ear.addLine(to: CGPoint(x: 8, y: -2)); ear.closeSubpath()
                    eL.fill(ear, with: .color(color))
                    var inner = Path()
                    inner.move(to: CGPoint(x: -5, y: 2)); inner.addLine(to: CGPoint(x: -6, y: -11)); inner.addLine(to: CGPoint(x: 4, y: -2)); inner.closeSubpath()
                    eL.fill(inner, with: .color(.white.opacity(0.32)))
                }
                // Right ear
                headCtx.drawLayer { eR in
                    eR.translateBy(x: 68, y: 31)
                    eR.rotate(by: .degrees(rightFlick))
                    var ear = Path()
                    ear.move(to: CGPoint(x: 7, y: 6)); ear.addLine(to: CGPoint(x: 9, y: -17)); ear.addLine(to: CGPoint(x: -8, y: -2)); ear.closeSubpath()
                    eR.fill(ear, with: .color(color))
                    var inner = Path()
                    inner.move(to: CGPoint(x: 5, y: 2)); inner.addLine(to: CGPoint(x: 6, y: -11)); inner.addLine(to: CGPoint(x: -4, y: -2)); inner.closeSubpath()
                    eR.fill(inner, with: .color(.white.opacity(0.32)))
                }

                // Sculpted cat head
                headCtx.fill(Path(ellipseIn: CGRect(x: 23, y: 24, width: 54, height: 42)), with: .linearGradient(Gradient(colors: [color, color.opacity(0.84)]), startPoint: CGPoint(x: 35, y: 24), endPoint: CGPoint(x: 65, y: 66)))
                // Flexing whiskers
                let wFlex = CGFloat(sin(time * 2.8)) * 2.0
                for side in [-1.0, 1.0] as [CGFloat] {
                    for row in [-1.0, 1.0] as [CGFloat] {
                        headCtx.stroke(Path { p in
                            p.move(to: CGPoint(x: 50 + side * 20, y: 49 + row * 3.5))
                            p.addLine(to: CGPoint(x: 50 + side * 35, y: 48 + row * (5.5 + wFlex)))
                        }, with: .color(.white.opacity(0.42)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                    }
                }
                drawSleekCompanionFace(in: &headCtx, cx: 50, eyeY: 44, mouthY: 54, ink: ink, catNose: true)
            }
        }
    }

    // MARK: - 5. Biscuit — Grounded Articulated Pup (Fast Wagging Tail, Lagged Floppy Ears, Tippy-Tap Paws)

    private var biscuitArticulatedPup: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            let ink = Color(red: 0.09, green: 0.07, blue: 0.13)

            context.fill(Path(ellipseIn: CGRect(x: 24, y: 86, width: 52, height: 7)), with: .color(.black.opacity(0.36)))

            // Wagging tail behind body (accelerates excitedly on happy / listening!)
            let wagSpeed = (mood == .happy || mood == .listening) ? 11.5 : 5.5
            let wagDeg = sin(time * wagSpeed) * (mood == .happy ? 26.0 : 14.0)
            context.drawLayer { tCtx in
                tCtx.translateBy(x: 69, y: 71)
                tCtx.rotate(by: .degrees(wagDeg))
                var tail = Path()
                tail.move(to: .zero)
                tail.addQuadCurve(to: CGPoint(x: 15, y: -14), control: CGPoint(x: 14, y: -2))
                tCtx.stroke(tail, with: .color(color.opacity(0.86)), style: StrokeStyle(lineWidth: 7.2, lineCap: .round))
            }

            // Seated pup body
            context.fill(Path(roundedRect: CGRect(x: 29, y: 54, width: 42, height: 34), cornerRadius: 19), with: .linearGradient(Gradient(colors: [color, color.opacity(0.75)]), startPoint: CGPoint(x: 38, y: 54), endPoint: CGPoint(x: 62, y: 88)))
            context.fill(Path(ellipseIn: CGRect(x: 40, y: 62, width: 20, height: 19)), with: .color(.white.opacity(0.20)))

            // Cheerful tippy-tap front paws
            let tapSpeed = mood == .happy ? 9.5 : 4.2
            let tapL = CGFloat(max(0, sin(time * tapSpeed))) * (mood == .happy ? 5.5 : 2.5)
            let tapR = CGFloat(max(0, sin(time * tapSpeed + .pi))) * (mood == .happy ? 5.5 : 2.5)
            context.fill(Path(ellipseIn: CGRect(x: 33, y: 81 - tapL, width: 13, height: 8)), with: .color(color))
            context.fill(Path(ellipseIn: CGRect(x: 54, y: 81 - tapR, width: 13, height: 8)), with: .color(color))

            // Curious head tilt + secondary phase-lagged floppy ears!
            let headTilt = sin(time * 2.1) * 5.0 + (mood == .listening ? -8.5 : 0)
            let earSwing = sin(time * 2.1 - 0.55) * 9.5

            context.drawLayer { headCtx in
                headCtx.translateBy(x: 50, y: 45)
                headCtx.rotate(by: .degrees(headTilt))
                headCtx.translateBy(x: -50, y: -45)

                // Left & right floppy ears swinging with secondary inertia
                for (ex, side) in [(26.0, -1.0), (74.0, 1.0)] as [(CGFloat, CGFloat)] {
                    headCtx.drawLayer { eCtx in
                        eCtx.translateBy(x: ex, y: 34)
                        eCtx.rotate(by: .degrees(Double(side) * 10 + earSwing))
                        eCtx.fill(Path(roundedRect: CGRect(x: -7, y: -2, width: 14, height: 28), cornerRadius: 7), with: .color(color.opacity(0.76)))
                    }
                }

                // Head + lighter muzzle
                headCtx.fill(Path(ellipseIn: CGRect(x: 24, y: 23, width: 52, height: 44)), with: .linearGradient(Gradient(colors: [color, color.opacity(0.86)]), startPoint: CGPoint(x: 36, y: 23), endPoint: CGPoint(x: 64, y: 67)))
                headCtx.fill(Path(ellipseIn: CGRect(x: 37, y: 45, width: 26, height: 18)), with: .color(.white.opacity(0.24)))
                drawSleekCompanionFace(in: &headCtx, cx: 50, eyeY: 42, mouthY: 54, ink: ink, pupNose: true)
            }
        }
    }

    // MARK: - 6. Bloop — Bioluminescent Undulating Jelly Spirit (Traveling Tentacle Waves + Floating Core)

    private var bloopJellySpirit: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            let ink = Color(red: 0.08, green: 0.07, blue: 0.14)

            let pulse = CGFloat(sin(time * 2.4))
            let bellW: CGFloat = 58 + pulse * 4.5
            let bellH: CGFloat = 46 - pulse * 3.0
            let bellLeft = 50 - bellW * 0.5
            let bellTop: CGFloat = 17 + pulse * 2.0

            // 4 independent traveling-wave tentacles beneath bell
            for i in 0..<4 {
                let baseX = bellLeft + 10 + CGFloat(i) * ((bellW - 20) / 3.0)
                let phase = time * 3.2 - Double(i) * 0.85
                let sway1 = CGFloat(sin(phase)) * 6.0
                let sway2 = CGFloat(sin(phase - 1.1)) * 8.0
                var tent = Path()
                tent.move(to: CGPoint(x: baseX, y: bellTop + bellH - 4))
                tent.addCurve(
                    to: CGPoint(x: baseX + sway2, y: 89 - CGFloat(i % 2) * 5),
                    control1: CGPoint(x: baseX + sway1, y: bellTop + bellH + 8),
                    control2: CGPoint(x: baseX - sway1 * 0.6, y: bellTop + bellH + 20)
                )
                context.stroke(tent, with: .color(color.opacity(0.68)), style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
            }

            // Translucent bioluminescent jelly dome
            var dome = Path()
            dome.move(to: CGPoint(x: bellLeft, y: bellTop + bellH))
            dome.addCurve(
                to: CGPoint(x: bellLeft + bellW, y: bellTop + bellH),
                control1: CGPoint(x: bellLeft - 2, y: bellTop - 10),
                control2: CGPoint(x: bellLeft + bellW + 2, y: bellTop - 10)
            )
            // Scalloped waving lower rim
            for seg in stride(from: 3, through: 0, by: -1) {
                let x0 = bellLeft + CGFloat(seg) * (bellW / 4.0)
                let xMid = x0 + bellW / 8.0
                let dip = CGFloat(sin(time * 3.5 + Double(seg) * 1.2)) * 3.2
                dome.addQuadCurve(to: CGPoint(x: x0, y: bellTop + bellH), control: CGPoint(x: xMid, y: bellTop + bellH + 5 + dip))
            }
            dome.closeSubpath()
            context.fill(dome, with: .radialGradient(Gradient(colors: [.white.opacity(0.75), color, color.opacity(0.62)]), center: CGPoint(x: 44, y: bellTop + 14), startRadius: 3, endRadius: 42))

            // Glowing inner bioluminescent core pulsing gently
            let corePulse = 0.55 + 0.35 * sin(time * 3.0)
            context.fill(Path(ellipseIn: CGRect(x: 38, y: bellTop + 10, width: 24, height: 14)), with: .color(.white.opacity(0.28 * corePulse)))

            drawSleekCompanionFace(in: &context, cx: 50, eyeY: bellTop + 26, mouthY: bellTop + 37, ink: ink)
        }
    }

    // MARK: - 7. Byte — Articulated Cyber Drone (Swiveling Radar Antenna, Tilting Gyro-Thrusters, Live CRT Visor)

    private var byteCyberDrone: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            context.scaleBy(x: s / 100.0, y: s / 100.0)
            let gunmetal = Color(red: 0.08, green: 0.10, blue: 0.15)
            let screenTint: Color = mood == .thinking ? .orange : (mood == .happy ? .green : .cyan)

            let bodyRoll = sin(time * 1.7) * 3.2
            let podOffset = CGFloat(sin(time * 3.4)) * 2.5

            // Twin independent side gyro-thruster pods (counter-tilt to body roll + live thruster flame!)
            for (px, side) in [(13.0, -1.0), (87.0, 1.0)] as [(CGFloat, CGFloat)] {
                context.drawLayer { pCtx in
                    let py = 54 + (side < 0 ? podOffset : -podOffset)
                    pCtx.translateBy(x: px, y: py)
                    pCtx.rotate(by: .degrees(-bodyRoll * 1.8))
                    // Thruster plume
                    let flameH = 8.0 + CGFloat(abs(sin(time * 14.0 + Double(side)))) * 6.0
                    var flame = Path()
                    flame.move(to: CGPoint(x: -3.2, y: 10))
                    flame.addLine(to: CGPoint(x: 3.2, y: 10))
                    flame.addLine(to: CGPoint(x: 0, y: 10 + flameH))
                    flame.closeSubpath()
                    pCtx.fill(flame, with: .color(screenTint.opacity(0.65)))
                    // Thruster pod shell
                    pCtx.fill(Path(roundedRect: CGRect(x: -5.5, y: -11, width: 11, height: 22), cornerRadius: 4.5), with: .linearGradient(Gradient(colors: [color, color.opacity(0.65)]), startPoint: CGPoint(x: 0, y: -11), endPoint: CGPoint(x: 0, y: 11)))
                    pCtx.fill(Path(roundedRect: CGRect(x: -2.2, y: -5, width: 4.4, height: 10), cornerRadius: 2), with: .color(gunmetal))
                }
            }

            // Articulated chassis + swiveling radar antenna
            context.drawLayer { bCtx in
                bCtx.translateBy(x: 50, y: 52)
                bCtx.rotate(by: .degrees(bodyRoll))
                bCtx.translateBy(x: -50, y: -52)

                // Swiveling antenna mast + live beacon ping
                let antSwing = sin(time * (mood == .searching ? 6.5 : 2.1)) * (mood == .searching ? 22.0 : 8.0)
                bCtx.drawLayer { aCtx in
                    aCtx.translateBy(x: 50, y: 29)
                    aCtx.rotate(by: .degrees(antSwing))
                    aCtx.stroke(Path { p in
                        p.move(to: .zero); p.addLine(to: CGPoint(x: 0, y: -15))
                    }, with: .color(color.opacity(0.85)), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                    let ping = (time * 1.8).truncatingRemainder(dividingBy: 1.0)
                    if mood == .searching || mood == .thinking {
                        aCtx.stroke(Path(ellipseIn: CGRect(x: -4 - CGFloat(ping) * 10, y: -19 - CGFloat(ping) * 10, width: 8 + CGFloat(ping) * 20, height: 8 + CGFloat(ping) * 20)), with: .color(screenTint.opacity((1 - ping) * 0.7)), lineWidth: 1.3)
                    }
                    aCtx.fill(Path(ellipseIn: CGRect(x: -4.2, y: -19.2, width: 8.4, height: 8.4)), with: .color(screenTint))
                }

                // Chassis shell
                let chassis = Path(roundedRect: CGRect(x: 20, y: 28, width: 60, height: 48), cornerRadius: 15)
                bCtx.fill(chassis, with: .linearGradient(Gradient(colors: [color, color.opacity(0.74)]), startPoint: CGPoint(x: 28, y: 28), endPoint: CGPoint(x: 72, y: 76)))
                bCtx.stroke(chassis, with: .color(.white.opacity(0.22)), lineWidth: 1.2)

                // Recessed OLED visor screen
                let visorRect = CGRect(x: 27, y: 36, width: 46, height: 32)
                bCtx.fill(Path(roundedRect: visorRect, cornerRadius: 9), with: .color(gunmetal))

                // Subtle CRT scanlines
                for sy in stride(from: 39.0, to: 67.0, by: 4.5) {
                    bCtx.stroke(Path { p in
                        p.move(to: CGPoint(x: 29, y: sy)); p.addLine(to: CGPoint(x: 71, y: sy))
                    }, with: .color(.white.opacity(0.04)), lineWidth: 0.8)
                }

                // Dynamic OLED display states (speaking = live 5-bar spectrum ONLY while streaming!)
                if mood == .speaking {
                    for i in 0..<5 {
                        let bh = 5.0 + CGFloat(abs(sin(time * 9.5 + Double(i) * 1.1))) * 15.0
                        let bx = 34.5 + CGFloat(i) * 6.8
                        bCtx.fill(Path(roundedRect: CGRect(x: bx, y: 52 - bh * 0.5, width: 4.2, height: bh), cornerRadius: 2.1), with: .color(screenTint))
                    }
                } else if mood == .searching {
                    let scanX = 43.0 + CGFloat(sin(time * 5.2)) * 12.0
                    bCtx.fill(Path(roundedRect: CGRect(x: scanX - 6, y: 49, width: 12, height: 6), cornerRadius: 3), with: .color(screenTint))
                    bCtx.fill(Path(roundedRect: CGRect(x: scanX - 10, y: 50.5, width: 20, height: 3), cornerRadius: 1.5), with: .color(screenTint.opacity(0.32)))
                } else if mood == .happy {
                    for ex in [40.0, 60.0] as [CGFloat] {
                        bCtx.stroke(Path { p in
                            p.move(to: CGPoint(x: ex - 5.5, y: 54))
                            p.addQuadCurve(to: CGPoint(x: ex + 5.5, y: 54), control: CGPoint(x: ex, y: 44))
                        }, with: .color(screenTint), style: StrokeStyle(lineWidth: 3.0, lineCap: .round))
                    }
                } else {
                    let look = mood == .thinking ? CGFloat(sin(time * 1.8)) * 3.0 : CGFloat(sin(time * 0.9)) * 1.2
                    let eh: CGFloat = blinking ? 1.8 : 11.5
                    for ex in [40.0, 60.0] as [CGFloat] {
                        bCtx.fill(Path(roundedRect: CGRect(x: ex + look - 4.0, y: 52 - eh * 0.5, width: 8.0, height: eh), cornerRadius: 3.5), with: .color(screenTint))
                    }
                }
            }
        }
    }

    // MARK: - Shared Sleek Companion Face Helper (Pip, Mochi, Biscuit, Bloop)

    private func drawSleekCompanionFace(
        in context: inout GraphicsContext,
        cx: CGFloat,
        eyeY: CGFloat,
        mouthY: CGFloat,
        ink: Color,
        catNose: Bool = false,
        pupNose: Bool = false
    ) {
        let look = mood == .searching ? CGFloat(sin(time * 4.5)) * 3.5 : (mood == .thinking ? CGFloat(sin(time * 1.6)) * 2.2 : CGFloat(sin(time * 0.85)) * 0.8)

        for ex in [cx - 11.0, cx + 11.0] {
            if mood == .happy {
                context.stroke(Path { p in
                    p.move(to: CGPoint(x: ex - 4.5, y: eyeY + 2.0))
                    p.addQuadCurve(to: CGPoint(x: ex + 4.5, y: eyeY + 2.0), control: CGPoint(x: ex, y: eyeY - 5.0))
                }, with: .color(ink), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
            } else {
                let eh: CGFloat = blinking ? 1.6 : 9.6
                let ew: CGFloat = (catNose && mood == .searching) ? 5.6 : 7.6
                context.fill(Path(roundedRect: CGRect(x: ex + look - ew * 0.5, y: eyeY - eh * 0.5, width: ew, height: eh), cornerRadius: ew * 0.48), with: .color(ink))
                if !blinking {
                    context.fill(Path(ellipseIn: CGRect(x: ex + look - 1.2, y: eyeY - 3.0, width: 2.8, height: 2.8)), with: .color(.white.opacity(0.92)))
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
        if mood == .speaking {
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
