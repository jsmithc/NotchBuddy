import SwiftUI

extension BuddyPetKind {
    var glyphName: String {
        switch self {
        case .moon: return "moon"
        case .orb: return "orb"
        case .cat: return "cat"
        case .pup: return "dog"
        case .spirit: return "ghost"
        case .bot: return "robot"
        case .drake: return "drake"
        case .owl: return "owl"
        }
    }
}

/// A clean minimal monochrome silhouette icon legible at 13–26pt notch sizes.
struct BuddyGlyph: View {
    let name: String
    var color: Color = .white
    var customStyle: CustomBuddyStyle? = nil
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 24, y: size.height / 24)
            let outline = customStyle.map { CustomIconGeometry.path(shape: $0.iconShape, feature: $0.iconFeature) } ?? BuddySilhouette.path(name)
            context.fill(outline, with: .color(color))

            // Minimal negative-space markings (e.g. zebra stripes or spots) — crisp, never cluttered
            if let style = customStyle, style.iconPattern != .none {
                switch style.iconPattern {
                case .stripes:
                    for y in [10.0, 14.2] {
                        var left = Path()
                        left.move(to: CGPoint(x: 4.5, y: y))
                        left.addLine(to: CGPoint(x: 8.6, y: y + 1.0))
                        left.addLine(to: CGPoint(x: 4.5, y: y + 2.0))
                        left.closeSubpath()
                        context.fill(left, with: .color(.black.opacity(0.88)))

                        var right = Path()
                        right.move(to: CGPoint(x: 19.5, y: y))
                        right.addLine(to: CGPoint(x: 15.4, y: y + 1.0))
                        right.addLine(to: CGPoint(x: 19.5, y: y + 2.0))
                        right.closeSubpath()
                        context.fill(right, with: .color(.black.opacity(0.88)))
                    }
                case .spots:
                    context.fill(Path(ellipseIn: CGRect(x: 6.2, y: 15.6, width: 2.6, height: 2.2)), with: .color(.black.opacity(0.82)))
                    context.fill(Path(ellipseIn: CGRect(x: 15.2, y: 15.2, width: 2.4, height: 2.2)), with: .color(.black.opacity(0.82)))
                case .none:
                    break
                }
            }

            let face = customStyle?.iconFace ?? .dots
            if customStyle == nil && name == "moon" {
                // Little shades across the face
                context.fill(Path(roundedRect: CGRect(x: 3.4, y: 8.6, width: 3.8, height: 3.2), cornerRadius: 1.4), with: .color(.black.opacity(0.92)))
                context.fill(Path(roundedRect: CGRect(x: 7.8, y: 8.6, width: 3.8, height: 3.2), cornerRadius: 1.4), with: .color(.black.opacity(0.92)))
            } else if customStyle == nil && name == "owl" {
                // Two round owl eyes
                for x in [7.4, 14.0] {
                    context.fill(Path(ellipseIn: CGRect(x: x, y: 10.6, width: 3.4, height: 3.4)), with: .color(.black.opacity(0.92)))
                }
            } else {
                switch face {
                case .visor:
                    context.fill(Path(roundedRect: CGRect(x: 7, y: 12, width: 10, height: 3), cornerRadius: 1.5), with: .color(.black.opacity(0.9)))
                case .dots:
                    for x in [8.2, 13.8] {
                        context.fill(Path(roundedRect: CGRect(x: x, y: 11.8, width: 2, height: 2.9), cornerRadius: 1), with: .color(.black.opacity(0.9)))
                    }
                case .snout:
                    for x in [8.4, 13.8] {
                        context.fill(Path(ellipseIn: CGRect(x: x, y: 10.6, width: 1.9, height: 2.4)), with: .color(.black.opacity(0.9)))
                    }
                    // Crisp snout nostrils at lower muzzle
                    context.fill(Path(ellipseIn: CGRect(x: 9.6, y: 16.4, width: 1.5, height: 1.8)), with: .color(.black.opacity(0.88)))
                    context.fill(Path(ellipseIn: CGRect(x: 12.9, y: 16.4, width: 1.5, height: 1.8)), with: .color(.black.opacity(0.88)))
                case .beak:
                    for x in [8.0, 14.0] {
                        context.fill(Path(ellipseIn: CGRect(x: x, y: 11.2, width: 2, height: 2.4)), with: .color(.black.opacity(0.9)))
                    }
                    var beak = Path()
                    beak.move(to: CGPoint(x: 10.2, y: 14.5))
                    beak.addLine(to: CGPoint(x: 13.8, y: 14.5))
                    beak.addLine(to: CGPoint(x: 12.0, y: 17.6))
                    beak.closeSubpath()
                    context.fill(beak, with: .color(.black.opacity(0.9)))
                case .none:
                    break
                }
            }
        }
        .accessibilityHidden(true)
    }
}

enum CustomIconGeometry {
    static func path(shape: CustomBodyShape, feature: CustomTopFeature) -> Path {
        var p = Path()
        let hasTop = feature != .none
        let frame = CGRect(x: 4, y: hasTop ? 7.5 : 4, width: 16, height: hasTop ? 14.5 : 17)
        switch shape {
        case .round, .oval:
            p.addEllipse(in: frame)
        case .long:
            p.addRoundedRect(in: CGRect(x: 5, y: hasTop ? 6.8 : 3.5, width: 14, height: hasTop ? 15.6 : 18), cornerSize: CGSize(width: 6.5, height: 6.5))
        case .pear:
            p.addEllipse(in: CGRect(x: 5.5, y: hasTop ? 7.2 : 4.5, width: 13, height: 10))
            p.addEllipse(in: CGRect(x: 3.5, y: 12.2, width: 17, height: 10))
        case .squircle:
            p.addRoundedRect(in: frame, cornerSize: CGSize(width: 5, height: 5))
        case .cloud:
            p.addRoundedRect(in: CGRect(x: 2, y: 12, width: 20, height: 10), cornerSize: CGSize(width: 5, height: 5))
            p.addEllipse(in: CGRect(x: 6, y: 7, width: 12, height: 14))
        case .diamond, .hex:
            let points: [CGPoint] = shape == .diamond
                ? [CGPoint(x: 12, y: 5), CGPoint(x: 22, y: 13), CGPoint(x: 12, y: 23), CGPoint(x: 2, y: 13)]
                : [CGPoint(x: 7, y: 6), CGPoint(x: 17, y: 6), CGPoint(x: 22, y: 13), CGPoint(x: 17, y: 22), CGPoint(x: 7, y: 22), CGPoint(x: 2, y: 13)]
            p.addLines(points); p.closeSubpath()
        }
        switch feature {
        case .catEars, .foxEars, .horns:
            for x in [4.0, 15.0] {
                var ear = Path()
                ear.move(to: CGPoint(x: x, y: 12))
                ear.addLine(to: CGPoint(x: x + (x < 10 ? 0 : 5), y: 2))
                ear.addLine(to: CGPoint(x: x + 5, y: 10))
                ear.closeSubpath()
                p.addPath(ear)
            }
        case .horseEars:
            for x in [5.0, 14.6] {
                var ear = Path()
                ear.move(to: CGPoint(x: x, y: 10))
                ear.addLine(to: CGPoint(x: x + (x < 10 ? 1.4 : 3.0), y: 1.5))
                ear.addLine(to: CGPoint(x: x + 4.4, y: 9.5))
                ear.closeSubpath()
                p.addPath(ear)
            }
        case .mane:
            // Tall equine ears + upright tufted zebra/horse mane crest
            for x in [4.8, 15.0] {
                var ear = Path()
                ear.move(to: CGPoint(x: x, y: 10))
                ear.addLine(to: CGPoint(x: x + (x < 10 ? 1.0 : 3.2), y: 2.2))
                ear.addLine(to: CGPoint(x: x + 4.2, y: 9.5))
                ear.closeSubpath()
                p.addPath(ear)
            }
            p.addRoundedRect(in: CGRect(x: 9.8, y: 2.0, width: 4.4, height: 6.5), cornerSize: CGSize(width: 2.0, height: 2.0))
        case .floppyEars:
            p.addRoundedRect(in: CGRect(x: 1.6, y: 9.2, width: 4.4, height: 10.2), cornerSize: CGSize(width: 2.2, height: 2.2))
            p.addRoundedRect(in: CGRect(x: 18.0, y: 9.2, width: 4.4, height: 10.2), cornerSize: CGSize(width: 2.2, height: 2.2))
        case .bunnyEars:
            for x in [5.2, 13.8] { p.addRoundedRect(in: CGRect(x: x, y: 1, width: 4.8, height: 11.5), cornerSize: CGSize(width: 2.4, height: 2.4)) }
        case .bearEars:
            for x in [3.2, 14.8] { p.addEllipse(in: CGRect(x: x, y: 4, width: 6, height: 6.8)) }
        case .antlers:
            for side in [-1.0, 1.0] {
                let cx = 12.0 + side * 4.5
                p.addRoundedRect(in: CGRect(x: cx - 1.0, y: 2.0, width: 2.0, height: 7.5), cornerSize: CGSize(width: 1, height: 1))
                p.addRoundedRect(in: CGRect(x: cx + (side > 0 ? 0.2 : -3.4), y: 3.2, width: 3.2, height: 1.8), cornerSize: CGSize(width: 0.9, height: 0.9))
            }
        case .unicornHorn:
            var horn = Path()
            horn.move(to: CGPoint(x: 9.8, y: 9))
            horn.addLine(to: CGPoint(x: 12, y: 1))
            horn.addLine(to: CGPoint(x: 14.2, y: 9))
            horn.closeSubpath()
            p.addPath(horn)
        case .antenna:
            p.addRoundedRect(in: CGRect(x: 11, y: 3, width: 2, height: 8), cornerSize: CGSize(width: 1, height: 1))
            p.addEllipse(in: CGRect(x: 9.5, y: 1, width: 5, height: 5))
        case .sprout:
            p.addRoundedRect(in: CGRect(x: 11, y: 4, width: 2, height: 7), cornerSize: CGSize(width: 1, height: 1))
            p.addEllipse(in: CGRect(x: 11, y: 1, width: 8, height: 5))
        case .flame:
            var top = Path()
            top.move(to: CGPoint(x: 8, y: 12))
            top.addQuadCurve(to: CGPoint(x: 14, y: 1), control: CGPoint(x: 7, y: 7))
            top.addQuadCurve(to: CGPoint(x: 18, y: 12), control: CGPoint(x: 19, y: 10))
            top.closeSubpath()
            p.addPath(top)
        case .crest:
            for (dx, h) in [(-2.6, 5.5), (0.0, 7.2), (2.6, 5.2)] {
                p.addRoundedRect(in: CGRect(x: 11 + dx, y: 9 - h, width: 2.2, height: h), cornerSize: CGSize(width: 1.1, height: 1.1))
            }
        case .crown:
            var c = Path()
            c.move(to: CGPoint(x: 6.5, y: 9))
            c.addLine(to: CGPoint(x: 6.5, y: 3.5))
            c.addLine(to: CGPoint(x: 9.5, y: 6.2))
            c.addLine(to: CGPoint(x: 12, y: 2.5))
            c.addLine(to: CGPoint(x: 14.5, y: 6.2))
            c.addLine(to: CGPoint(x: 17.5, y: 3.5))
            c.addLine(to: CGPoint(x: 17.5, y: 9))
            c.closeSubpath()
            p.addPath(c)
        case .halo:
            p.addRoundedRect(in: CGRect(x: 6.5, y: 2.2, width: 11, height: 2.4), cornerSize: CGSize(width: 1.2, height: 1.2))
        case .none:
            break
        }
        return p
    }
}

struct CoffeeWingIcon: View {
    var animate = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || !animate)) { timeline in
            Canvas { context, size in
                let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                let sx = size.width / 26, sy = size.height / 24
                context.scaleBy(x: sx, y: sy)
                var cup = Path()
                cup.move(to: CGPoint(x: 5, y: 12)); cup.addLine(to: CGPoint(x: 5.8, y: 19))
                cup.addQuadCurve(to: CGPoint(x: 15.2, y: 19), control: CGPoint(x: 10.5, y: 24))
                cup.addLine(to: CGPoint(x: 16, y: 12)); cup.closeSubpath()
                context.stroke(cup, with: .color(.orange), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                var handle = Path()
                handle.move(to: CGPoint(x: 16, y: 13)); handle.addCurve(to: CGPoint(x: 15.8, y: 18), control1: CGPoint(x: 23, y: 11), control2: CGPoint(x: 23, y: 20))
                context.stroke(handle, with: .color(.orange), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                for i in 0..<2 {
                    var steam = Path()
                    let x = 9.0 + Double(i) * 5
                    let drift = sin(t * 2 + Double(i)) * 1.4
                    steam.move(to: CGPoint(x: x, y: 9))
                    steam.addCurve(to: CGPoint(x: x + drift, y: 2), control1: CGPoint(x: x - 3 + drift, y: 7), control2: CGPoint(x: x + 3 + drift, y: 5))
                    context.stroke(steam, with: .color(.orange.opacity(0.5 + 0.2 * sin(t * 2 + Double(i)))), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                }
            }
        }
        .accessibilityLabel("Keep Awake is on")
    }
}

extension BuddyPetKind {
    /// Resolves a stored raw value, mapping retired style names onto their replacements.
    static func migrated(_ raw: String) -> BuddyPetKind {
        switch raw {
        case "Unit-02": return .drake
        case "Shinji": return .owl
        default: return BuddyPetKind(rawValue: raw) ?? .moon
        }
    }
}
