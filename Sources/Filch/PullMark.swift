import SwiftUI

/// The receipt mask as a character, for the pull to refresh. He wants back up behind the paper's top edge and the hand
/// drags him down by the hem: he tugs for the edge, gives way, gets longer the further he is pulled. Small, calm movements.
/// Let go and he shoots up, head first. Nothing here is a stretched picture: `PullRig` draws every part anew.
struct PullMark: View, Animatable {
    /// x: where the hand is, -1…1 from the middle. y: how far the paper is pulled, in points.
    var hand: CGPoint
    let held: Bool
    @State private var rig = Box()
    @State private var awake = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let margin: CGFloat = 16 // the paper above the title: his stage is this plus the pull

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(hand.x, hand.y) }
        set { hand = CGPoint(x: newValue.first, y: newValue.second) }
    }

    var body: some View {
        TimelineView(.animation(paused: !awake)) { context in
            Canvas { canvas, size in
                rig.advance(to: context.date, hand: hand, held: held, still: reduceMotion)
                rig.rig.draw(in: &canvas, width: size.width, color: Theme.brand)
            }
        }
        .frame(height: Self.margin + hand.y)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: held) { // his clock stops a moment after he's gone
            if held { awake = true } else if awake { try? await Task.sleep(for: .seconds(1)); if !Task.isCancelled { awake = false } }
        }
    }

    /// Lives as long as the view; the canvas moves it on, frame by frame.
    private final class Box {
        var rig = PullRig()
        private var last: Date?
        func advance(to now: Date, hand: CGPoint, held: Bool, still: Bool) {
            let gap = min(max(now.timeIntervalSince(last ?? now), 0), 0.05)
            last = now
            rig.step(gap, hand: hand, held: held, still: still)
        }
    }
}

/// His body and how it moves, in points; y = 0 is the edge he came from. No views and no clock of its own.
struct PullRig {
    struct Spring {
        var x: CGFloat = 0, v: CGFloat = 0
        mutating func pull(to target: CGFloat, stiffness: CGFloat, damping: CGFloat, _ dt: CGFloat) {
            v += ((target - x) * stiffness - v * damping) * dt
            x += v * dt
        }
    }

    static let width: CGFloat = 27, length: CGFloat = 34 // the logo's proportions
    private(set) var foot: CGFloat = -10 // his hem: in the hand's grip, or on its way up
    private var climb = Spring()         // the hem once it's let go
    private var head = Spring(x: -10 - PullRig.length)
    private var lunge = Spring()         // 0 hanging, 1 straining up
    private var swing = Spring()         // how far the hem is to the side
    private var swim: CGFloat = 0        // phase of the slow sway that runs down his body
    private var flutter: CGFloat = 0
    private var time: CGFloat = 0

    mutating func step(_ seconds: Double, hand: CGPoint, held: Bool, still: Bool = false) {
        let before = foot
        let paper = hand.y * 1.06 - 3 // the paper's end of him
        if still { foot = paper; head = Spring(x: paper - Self.length); return }
        let n = max(Int((seconds * 240).rounded()), 1), dt = CGFloat(seconds) / CGFloat(n)
        for _ in 0..<n {
            if held {
                time += dt
                foot = paper
                climb = Spring(x: paper)
                let out = min(max((foot - 12) / 22, 0), 1) // no lunging before there's something of him to see
                lunge.pull(to: Self.effort(time) * out, stiffness: 70, damping: 14, dt)
                let dragged = foot - Self.length // where his head would be if he didn't fight
                head.pull(to: min(dragged, dragged * 0.3) - 7 * lunge.x, stiffness: 230, damping: 24, dt)
            } else {
                time = 0
                climb.pull(to: -16, stiffness: 95, damping: 11, dt)
                foot = min(climb.x, paper)
                lunge.pull(to: foot > 0 ? 1 : 0, stiffness: 300, damping: 30, dt)
                head.pull(to: -60, stiffness: 340, damping: 26, dt) // head first, the hem trails
                if foot < -8 { head = Spring(x: foot - Self.length) }
            }
            swing.pull(to: held ? hand.x * 9 : 0, stiffness: 60, damping: 11, dt)
            swim += dt * 3.2
        }
        if seconds > 0 { flutter += (min(abs(foot - before) / CGFloat(seconds) / 120, 1) - flutter) * min(CGFloat(seconds) * 8, 1) }
    }

    /// Strains upwards, gives way; a stronger try, then two weaker ones.
    private static func effort(_ time: CGFloat) -> CGFloat {
        let beat = time / 1.3, part = beat.truncatingRemainder(dividingBy: 1), strength = [1, 0.6, 0.8][Int(beat) % 3] as CGFloat
        return part > 0.15 && part < 0.6 ? strength : 0
    }

    func draw(in canvas: inout GraphicsContext, width stage: CGFloat, color: Color) {
        guard foot > -4 else { return }
        let top = min(max(head.x, foot - Self.length * 2.4), foot - Self.length * 0.78), long = foot - top
        let extra = max(long / Self.length - 1, 0), short = max(1 - long / Self.length, 0), strain = max(lunge.x, 0)

        // Everything sits on one bent middle line: the hand takes the hem aside, the sway runs from head to hem.
        let reach = max(foot, 12), sway = (0.7 + 0.5 * strain) * min(max(foot, 0) / Self.length, 1)
        func middle(_ y: CGFloat) -> CGFloat {
            let u = min(max((y - top) / long, 0), 1)
            return stage / 2 + swing.x * pow(max(y, 0) / reach, 1.5) * min(max(foot, 0) / Self.length, 1)
                + sway * sin(swim - 1.8 * u)
        }
        func slope(_ y: CGFloat) -> CGFloat { middle(y + 0.5) - middle(y - 0.5) }
        func at(_ v: CGFloat, _ y: CGFloat) -> CGPoint {
            let m = slope(y), n = (1 + m * m).squareRoot()
            return CGPoint(x: middle(y) + v / n, y: y - v * m / n)
        }
        func half(_ y: CGFloat) -> CGFloat { // drawn thin below the face, wide again at the hem; squashed: wider
            let u = min(max((y - top) / long, 0), 1), waist = min(extra * 0.42, 0.36)
            return Self.width / 2 * (1 - waist * pow(sin(.pi * pow(u, 1.25)), 1.5) + 0.7 * short)
        }

        var body = Path()
        let r: CGFloat = 3.4, bite = 2.8 + 1.6 * min(extra, 1), hem = foot - bite // the pull draws the teeth out too
        let rows = 24
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0...rows {
            let y = top + r + (hem - top - r) * CGFloat(i) / CGFloat(rows)
            left.append(at(-half(y), y)); right.append(at(half(y), y))
        }
        let w = half(top + r)
        body.move(to: left[rows])
        for p in left.reversed() { body.addLine(to: p) }
        for i in 1...6 { let a = CGFloat(i) / 6 * .pi / 2; body.addLine(to: at(-w + r * (1 - cos(a)), top + r * (1 - sin(a)))) }
        for i in (0...6).reversed() { let a = CGFloat(i) / 6 * .pi / 2; body.addLine(to: at(w - r * (1 - cos(a)), top + r * (1 - sin(a)))) }
        for p in right { body.addLine(to: p) }
        let f = half(foot) // the torn hem: each point a beat behind the one before
        for i in 0...8 {
            let v = f * (1 - CGFloat(i) / 4), wave = (0.25 + 0.7 * flutter) * sin(swim * 2 - CGFloat(i) * 0.9)
            body.addLine(to: at(v, i % 2 == 0 ? foot + wave : hem + wave * 0.6))
        }
        body.closeSubpath()

        canvas.drawLayer { layer in
            layer.fill(body, with: .color(color))
            layer.stroke(body, with: .color(color), style: StrokeStyle(lineWidth: 0.7, lineJoin: .round))
            layer.blendMode = .destinationOut
            func hole(_ v: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
                var g = layer
                let p = at(v, y)
                g.translateBy(x: p.x, y: p.y)
                g.rotate(by: .radians(-atan(slope(y))))
                g.fill(Path(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerRadius: min(r, h / 2, w / 2)), with: .color(.black))
            }
            // The logo's own face, in its own shapes. It rides up as he strains: he's looking where he wants to go.
            let up = 1.6 * lunge.x
            for side in [-1.0, 1.0] as [CGFloat] {
                hole(side * 5.3, top + 10.6 + 2.5 * extra - up, 9.8, 2.4, 1.2)
                hole(side * half(foot - 8), foot - 8, 2.5, 2.5, 2)
            }
            hole(0, top + 18 + 5 * extra - up, 9.8, 4.2, 1.6)
        }
    }
}
