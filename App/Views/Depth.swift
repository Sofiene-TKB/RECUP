import SwiftUI
import CoreMotion

/// Phone tilt, smoothed, shared by every depth layer (-1…1 on each axis)
final class TiltMotion: ObservableObject {
    static let shared = TiltMotion()
    @Published var x: Double = 0
    @Published var y: Double = 0
    private let manager = CMMotionManager()
    private var users = 0
    private var refX: Double?
    private var refY: Double?

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable, !UIAccessibility.isReduceMotionEnabled else { return }
        manager.deviceMotionUpdateInterval = 1 / 60
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let g = m?.gravity else { return }
            // the way the phone is held at rest becomes the centre; it slowly follows posture changes
            if self.refX == nil { self.refX = g.x; self.refY = g.y }
            self.refX! += (g.x - self.refX!) * 0.004
            self.refY! += (g.y - self.refY!) * 0.004
            let dx: Double = (g.x - self.refX!) * 2.4
            let dy: Double = (g.y - self.refY!) * 2.4
            let tx: Double = max(-1, min(1, dx))
            let ty: Double = max(-1, min(1, dy))
            // soft low-pass: calm, never jittery
            self.x += (tx - self.x) * 0.12
            self.y += (ty - self.y) * 0.12
        }
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 { manager.stopDeviceMotionUpdates() }
    }
}

/// Deep, calm background: five planes at different distances move with the tilt of the phone
/// (the far ones barely, the near ones more), a slow 10-second "breath" of light, and floating motes.
struct DepthBackground: View {
    @ObservedObject private var tilt = TiltMotion.shared
    @State private var visible = true

    var body: some View {
        GeometryReader { geo in
            let w: CGFloat = geo.size.width
            let h: CGFloat = geo.size.height
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !visible)) { ctx in
                let t: Double = ctx.date.timeIntervalSinceReferenceDate
                let tx: CGFloat = CGFloat(tilt.x)
                let ty: CGFloat = CGFloat(tilt.y)
                let breath: Double = 0.5 + 0.5 * sin(t * 2 * Double.pi / 10)      // 6 breaths per minute
                DepthLayers(w: w, h: h, t: t, tx: tx, ty: ty, breath: breath)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { visible = true; TiltMotion.shared.start() }
        .onDisappear { visible = false; TiltMotion.shared.stop() }
    }
}

/// The five planes, drawn for one instant
private struct DepthLayers: View {
    let w: CGFloat
    let h: CGFloat
    let t: Double
    let tx: CGFloat
    let ty: CGFloat
    let breath: Double

    var body: some View {
        ZStack {
            // 0 — the abyss: almost black, a hint of warmth far away
            LinearGradient(colors: [Color(red: 0.045, green: 0.043, blue: 0.046), Color(red: 0.012, green: 0.012, blue: 0.016)],
                           startPoint: .top, endPoint: .bottom)
            farGlow
            ForEach(0..<3, id: \.self) { i in veil(i) }
            well
            MotesLayer(t: t, tx: tx, ty: ty, breath: breath)
            // 5 — vignette: the edges fall into the dark, the eye rests in the middle
            RadialGradient(colors: [.clear, Color.black.opacity(0.75)], center: .center,
                           startRadius: min(w, h) * 0.35, endRadius: max(w, h) * 0.75)
        }
        .frame(width: w, height: h)
        .clipped()
    }

    // 1 — distant champagne glow (very far: moves 4 pt)
    private var farGlow: some View {
        let opacity: Double = 0.20 + 0.06 * breath
        let drift: CGFloat = CGFloat(20 * sin(t / 37))
        let x: CGFloat = tx * 4 + drift
        let y: CGFloat = -h * 0.38 + ty * 4
        return Ellipse()
            .fill(RadialGradient(colors: [Theme.gold.opacity(opacity), .clear], center: .center, startRadius: 0, endRadius: w * 0.8))
            .frame(width: w * 1.6, height: h * 0.7)
            .blur(radius: 60)
            .offset(x: x, y: y)
    }

    // 2 — smoky silver veils (mid distance: 12 pt)
    private func veil(_ i: Int) -> some View {
        let k: Double = Double(i)
        let phase: Double = k * 2.1
        let opacity: Double = 0.045 + 0.02 * sin(t / 9 + phase)
        let angle: Double = -18 + k * 14 + 4 * sin(t / 23 + phase)
        let width: CGFloat = w * CGFloat(0.9 + 0.2 * k)
        let sway: CGFloat = w * 0.15 * CGFloat(sin(t / 41 + phase))
        let x: CGFloat = tx * 12 + sway
        let y: CGFloat = h * CGFloat(0.05 + 0.22 * k) - h * 0.2 + ty * 12
        return Ellipse()
            .fill(Theme.silver.opacity(opacity))
            .frame(width: width, height: h * 0.22)
            .rotationEffect(.degrees(angle))
            .blur(radius: 40)
            .offset(x: x, y: y)
    }

    // 3 — a deep well of light under the content, breathing slowly (20 pt)
    private var well: some View {
        let opacity: Double = 0.05 + 0.05 * breath
        let x: CGFloat = tx * 20
        let y: CGFloat = h * 0.18 + ty * 20
        return Circle()
            .fill(RadialGradient(colors: [Theme.goldLight.opacity(opacity), .clear], center: .center, startRadius: 0, endRadius: w * 0.55))
            .frame(width: w * 1.1, height: w * 1.1)
            .blur(radius: 30)
            .offset(x: x, y: y)
    }
}

/// 4 — floating motes at several depths (near ones bigger, softer, faster, more parallax)
private struct MotesLayer: View {
    let t: Double
    let tx: CGFloat
    let ty: CGFloat
    let breath: Double

    var body: some View {
        Canvas { g, size in
            var rng = SeededRandom(seed: 21)
            let time: CGFloat = CGFloat(t)
            let glow: CGFloat = 0.6 + 0.4 * CGFloat(breath)
            let loop: CGFloat = size.height + 40
            for _ in 0..<46 {
                let depth: CGFloat = rng.next()                       // 0 far … 1 near
                let bx: CGFloat = rng.next() * size.width
                let by: CGFloat = rng.next() * size.height
                let speed: CGFloat = 3 + 10 * depth                   // pt per second, rising
                let rise: CGFloat = time * speed
                var y: CGFloat = (by - rise).truncatingRemainder(dividingBy: loop)
                if y < -20 { y += loop }
                let period: Double = 7 + Double(depth) * 5
                let wobble: CGFloat = CGFloat(8 * sin(t / period + Double(bx)))
                let parallax: CGFloat = 8 + 40 * depth
                let px: CGFloat = bx + wobble + tx * parallax
                let py: CGFloat = y + ty * parallax
                let r: CGFloat = 0.6 + 2.6 * depth * depth
                let base: CGFloat = 0.10 + 0.35 * (1 - depth)
                let a: Double = Double(base * glow)
                let rect = CGRect(x: px - r * 2, y: py - r * 2, width: r * 4, height: r * 4)
                let grad = Gradient(colors: [Theme.goldLight.opacity(a), .clear])
                let center = CGPoint(x: px, y: py)
                g.fill(Path(ellipseIn: rect), with: .radialGradient(grad, center: center, startRadius: 0, endRadius: r * 2))
            }
        }
    }
}

/// Lifts a panel above the background: its shadow and a faint sheen shift with the tilt,
/// as if a fixed light were above the phone.
struct Floating: ViewModifier {
    @ObservedObject private var tilt = TiltMotion.shared
    var depth: CGFloat = 1
    func body(content: Content) -> some View {
        let tx: CGFloat = CGFloat(tilt.x)
        let ty: CGFloat = CGFloat(tilt.y)
        let ox: CGFloat = -tx * 2 * depth
        let oy: CGFloat = -ty * 2 * depth
        let sx: CGFloat = tx * 10 * depth
        let sy: CGFloat = 12 * depth + ty * 8 * depth
        return content
            .offset(x: ox, y: oy)
            .shadow(color: .black.opacity(0.55), radius: 18 * depth, x: sx, y: sy)
    }
}

extension View {
    func floating(_ depth: CGFloat = 1) -> some View { modifier(Floating(depth: depth)) }
}
