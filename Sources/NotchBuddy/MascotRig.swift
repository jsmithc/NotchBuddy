import SwiftUI

/// Small animation toolkit shared by every mascot: easing, springs, keyframe poses,
/// scheduled action clips, two-bone IK and follow-through chains.
/// Everything is a pure function of time, so scrubbing and snapshots are exact.
enum Rig {
    // MARK: Easing
    static func clamp01(_ x: Double) -> Double { min(max(x, 0), 1) }
    static func ease(_ x: Double) -> Double { let c = clamp01(x); return c * c * (3 - 2 * c) }
    /// Overshoots then settles: punchy "pop" into a pose.
    static func back(_ x: Double, _ s: Double = 1.70158) -> Double { let c = clamp01(x) - 1; return c * c * ((s + 1) * c + s) + 1 }
    /// Damped oscillation after an impulse at e = 0.
    static func spring(_ e: Double, decay: Double = 5, freq: Double = 14) -> Double { e <= 0 ? 0 : exp(-decay * e) * sin(freq * e) }
    /// 0 → 1 → 0 with soft shoulders; used to blend a clip in and out of the base pose.
    static func env(_ p: Double, _ a: Double = 0.2, _ b: Double = 0.2) -> Double { min(ease(p / a), ease((1 - p) / b)) }
    static func pulse(_ p: Double) -> Double { sin(clamp01(p) * .pi) }
    static func fract(_ x: Double) -> Double { x - floor(x) }
    /// Sharp attack, slow release (jelly contraction, hiccup, flick).
    static func kick(_ ph: Double, attack: Double = 0.18) -> Double {
        let f = fract(ph)
        return f < attack ? ease(f / attack) : 1 - ease((f - attack) / (1 - attack))
    }

    // MARK: Scheduling
    /// Which action clip (if any) is playing at cycle position `c`, and how far through it we are.
    static func slot(_ c: Double, _ slots: [(Double, Double)]) -> (index: Int, p: Double)? {
        for (i, s) in slots.enumerated() where c >= s.0 && c < s.0 + s.1 { return (i, (c - s.0) / s.1) }
        return nil
    }

    // MARK: Interpolation
    static func lerp(_ a: CGFloat, _ b: CGFloat, _ w: Double) -> CGFloat { a + (b - a) * CGFloat(w) }
    static func lerp(_ a: CGPoint, _ b: CGPoint, _ w: Double) -> CGPoint { CGPoint(x: lerp(a.x, b.x, w), y: lerp(a.y, b.y, w)) }
    static func mix(_ a: [CGFloat], _ b: [CGFloat], _ w: Double) -> [CGFloat] {
        var out = a
        for i in 0..<min(a.count, b.count) { out[i] = lerp(a[i], b[i], w) }
        return out
    }
    /// Cycles through keyframe poses, one key per equal slice of the cycle. `snap` overshoots for punchy motion.
    static func loop(_ keys: [[CGFloat]], _ phase: Double, snap: Bool = false) -> [CGFloat] {
        let n = keys.count
        let x = fract(phase) * Double(n)
        let i = min(Int(x), n - 1)
        let k = x - Double(i)
        return mix(keys[i], keys[(i + 1) % n], snap ? back(k) : ease(k))
    }

    // MARK: Limbs
    /// Two-bone IK. `bend` = +1 / -1 chooses which way the middle joint folds.
    static func ik(root: CGPoint, target: CGPoint, l1: CGFloat, l2: CGFloat, bend: CGFloat) -> (mid: CGPoint, end: CGPoint) {
        let dx = target.x - root.x, dy = target.y - root.y
        let raw = max(0.001, sqrt(dx * dx + dy * dy))
        let d = min(max(raw, abs(l1 - l2) + 0.05), l1 + l2 - 0.05)
        let ux = dx / raw, uy = dy / raw
        let a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
        let h = sqrt(max(0, l1 * l1 - a * a)) * bend
        let mid = CGPoint(x: root.x + ux * a - uy * h, y: root.y + uy * a + ux * h)
        return (mid, CGPoint(x: root.x + ux * d, y: root.y + uy * d))
    }
    /// Smooth noodle path that passes through the middle joint.
    static func noodle(_ a: CGPoint, _ m: CGPoint, _ b: CGPoint) -> Path {
        Path { p in
            p.move(to: a)
            p.addQuadCurve(to: b, control: CGPoint(x: 2 * m.x - 0.5 * (a.x + b.x), y: 2 * m.y - 0.5 * (a.y + b.y)))
        }
    }
    /// Follow-through chain (tails, tentacles, antennae): each segment turns a little more than the last.
    static func chain(from p0: CGPoint, angle: Double, lengths: [CGFloat], turn: (Int) -> Double) -> [CGPoint] {
        var pts = [p0]
        var a = angle
        var p = p0
        for (i, len) in lengths.enumerated() {
            a += turn(i)
            p = CGPoint(x: p.x + CGFloat(cos(a)) * len, y: p.y + CGFloat(sin(a)) * len)
            pts.append(p)
        }
        return pts
    }
    /// Smooth curve through points (Catmull-Rom → quads).
    static func smooth(_ pts: [CGPoint]) -> Path {
        Path { p in
            guard pts.count > 1 else { return }
            p.move(to: pts[0])
            if pts.count == 2 { p.addLine(to: pts[1]); return }
            for i in 1..<pts.count - 1 {
                let mid = CGPoint(x: (pts[i].x + pts[i + 1].x) / 2, y: (pts[i].y + pts[i + 1].y) / 2)
                p.addQuadCurve(to: i == pts.count - 2 ? pts[i + 1] : mid, control: pts[i])
            }
        }
    }
}
