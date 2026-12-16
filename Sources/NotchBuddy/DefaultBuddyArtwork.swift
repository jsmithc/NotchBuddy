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
        default: p.addEllipse(in: CGRect(x: 3, y: 3, width: 18, height: 18))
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
        Canvas { context, size in
            context.scaleBy(x: size.width / 24, y: size.height / 24)
            let silhouette = BuddySilhouette.path(kind.glyphName)
            context.fill(silhouette, with: .linearGradient(Gradient(colors: [color, color.opacity(0.9), color.opacity(0.72)]), startPoint: CGPoint(x: 5, y: 3), endPoint: CGPoint(x: 19, y: 23)))
            var clipped = context
            clipped.clip(to: silhouette)
            clipped.fill(Path(ellipseIn: CGRect(x: 5, y: 4, width: 10, height: 5)), with: .color(.white.opacity(0.12)))
            let ink = Color(red: 0.09, green: 0.07, blue: 0.13)
            if kind == .cat {
                for x in [5.0, 16.0] {
                    var ear = Path(); ear.move(to: CGPoint(x: x, y: 5)); ear.addLine(to: CGPoint(x: x + 3, y: 8)); ear.addLine(to: CGPoint(x: x, y: 9)); ear.closeSubpath()
                    clipped.fill(ear, with: .color(.white.opacity(0.3)))
                }
            }
            if kind == .pup {
                clipped.fill(Path(ellipseIn: CGRect(x: 2, y: 7, width: 5, height: 11)), with: .color(ink.opacity(0.15)))
                clipped.fill(Path(ellipseIn: CGRect(x: 8, y: 13, width: 8, height: 6)), with: .color(.white.opacity(0.22)))
            }
            if kind == .bot {
                clipped.fill(Path(roundedRect: CGRect(x: 5, y: 10, width: 14, height: 7), cornerRadius: 2.5), with: .color(ink))
            }
            let eyeY = kind == .bot ? 12.2 : kind == .cat ? 12.0 : 11.5
            let eyeColor: Color = kind == .bot ? .white : ink
            let eyeHeight = blinking ? 0.5 : mood == .happy ? 0.9 : 2.6
            let look = mood == .searching ? sin(time * 2) * 0.6 : 0
            for x in [8.0, 14.0] {
                let rect = CGRect(x: x + look, y: eyeY, width: 2, height: eyeHeight)
                clipped.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(eyeColor))
            }
            if kind != .bot {
                var smile = Path()
                smile.move(to: CGPoint(x: 10, y: 16)); smile.addQuadCurve(to: CGPoint(x: 14, y: 16), control: CGPoint(x: 12, y: mood == .happy ? 19 : 17.8))
                if mood == .speaking {
                    clipped.fill(Path(ellipseIn: CGRect(x: 11, y: 15.4, width: 2, height: 1.4 + abs(sin(time * 5)))), with: .color(ink.opacity(0.8)))
                } else { clipped.stroke(smile, with: .color(ink.opacity(0.8)), style: StrokeStyle(lineWidth: 0.7, lineCap: .round)) }
            }
        }
    }
}
