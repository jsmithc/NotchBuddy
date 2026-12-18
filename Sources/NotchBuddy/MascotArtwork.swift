import SwiftUI

/// Original hand-built mascots for every NotchBuddy style except Pip:
/// Mochi (sakura-mochi cat), Biscuit (cookie pup), Bloop (plankton jelly),
/// Byte (microchip critter), Ember (pocket drake) and Nox (moon owl).
/// Each is drawn on a 100x100 canvas with its own skeleton, so moods read as behaviour, not recolours.
extension DefaultBuddyArtwork {

    // MARK: - Shared helpers

    /// Round eye with optional sclera/iris, gaze tracking and every PetExpression.
    func critterEye(
        _ ctx: inout GraphicsContext, x: CGFloat, y: CGFloat, r: CGFloat, index: Int,
        ink: Color, iris: Color? = nil, sclera: Color? = nil
    ) {
        let arcW = r * 0.95
        if expression == .sleep || expression == .yawn {
            ctx.stroke(Path { p in
                p.move(to: CGPoint(x: x - arcW, y: y))
                p.addQuadCurve(to: CGPoint(x: x + arcW, y: y), control: CGPoint(x: x, y: y + r * 0.8))
            }, with: .color(ink), style: StrokeStyle(lineWidth: max(1.6, r * 0.42), lineCap: .round))
            return
        }
        if expression == .wink && index == 1 {
            ctx.stroke(Path { p in
                p.move(to: CGPoint(x: x - arcW, y: y + 1))
                p.addQuadCurve(to: CGPoint(x: x + arcW, y: y + 1), control: CGPoint(x: x, y: y - r))
            }, with: .color(ink), style: StrokeStyle(lineWidth: max(1.8, r * 0.46), lineCap: .round))
            return
        }
        if expression == .dizzy {
            var spiral = Path()
            for k in 0...18 {
                let th = Double(k) / 18.0 * .pi * 3.0 + time * 9.0
                let rad = 0.8 + Double(k) * Double(r) * 0.05
                let pt = CGPoint(x: x + CGFloat(cos(th) * rad), y: y + CGFloat(sin(th) * rad))
                if k == 0 { spiral.move(to: pt) } else { spiral.addLine(to: pt) }
            }
            ctx.stroke(spiral, with: .color(ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            return
        }
        if mood == .happy {
            ctx.stroke(Path { p in
                p.move(to: CGPoint(x: x - arcW, y: y + r * 0.45))
                p.addQuadCurve(to: CGPoint(x: x + arcW, y: y + r * 0.45), control: CGPoint(x: x, y: y - r * 1.15))
            }, with: .color(ink), style: StrokeStyle(lineWidth: max(1.8, r * 0.5), lineCap: .round))
            return
        }
        if blinking {
            ctx.stroke(Path { p in
                p.move(to: CGPoint(x: x - arcW, y: y)); p.addLine(to: CGPoint(x: x + arcW, y: y))
            }, with: .color(ink), style: StrokeStyle(lineWidth: max(1.6, r * 0.38), lineCap: .round))
            return
        }
        let wide: CGFloat = (mood == .listening || expression == .surprised) ? 1.18 : 1.0
        let rr = r * wide
        let drift: CGFloat = mood == .searching ? CGFloat(sin(time * 4.5)) * rr * 0.45
            : (mood == .thinking ? CGFloat(sin(time * 1.6)) * rr * 0.25 : 0)
        let lx = gaze.dx * rr * 0.42 + drift
        let ly = (mood == .thinking ? -rr * 0.32 : -gaze.dy * rr * 0.36)
        if let sclera {
            ctx.fill(Path(ellipseIn: CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2)), with: .color(sclera))
        }
        if let iris {
            let ir = rr * (sclera == nil ? 1.0 : 0.72)
            ctx.fill(Path(ellipseIn: CGRect(x: x + lx * 0.7 - ir, y: y + ly * 0.7 - ir, width: ir * 2, height: ir * 2)), with: .color(iris))
            let pr = ir * 0.52
            ctx.fill(Path(ellipseIn: CGRect(x: x + lx - pr, y: y + ly - pr, width: pr * 2, height: pr * 2)), with: .color(ink))
        } else {
            ctx.fill(Path(ellipseIn: CGRect(x: x + lx - rr * 0.8, y: y + ly - rr, width: rr * 1.6, height: rr * 2)), with: .color(ink))
        }
        ctx.fill(Path(ellipseIn: CGRect(x: x + lx - rr * 0.1, y: y + ly - rr * 0.62, width: rr * 0.5, height: rr * 0.5)), with: .color(.white.opacity(0.92)))
    }

    var mascotMouthOpen: CGFloat {
        if expression == .yawn { return 1.0 }
        if mood == .speaking { return CGFloat(abs(sin(time * 8.5))) * 0.8 + 0.2 }
        if expression == .surprised { return 0.7 }
        return 0
    }
}
