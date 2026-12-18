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
            let tx = max(-1, min(1, (g.x - self.refX!) * 2.4))
            let ty = max(-1, min(1, (g.y - self.refY!) * 2.4))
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

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                let breath = 0.5 + 0.5 * sin(t * 2 * .pi / 10)      // 6 breaths per minute
                ZStack {
                    // 0 — the abyss: almost black, a hint of warmth far away
                    LinearGradient(colors: [Color(red: 0.045, green: 0.043, blue: 0.046), Color(red: 0.012, green: 0.012, blue: 0.016)],
                                   startPoint: .top, endPoint: .bottom)

                    // 1 — distant champagne glow (very far: moves 4 pt)
                    Ellipse()
                        .fill(RadialGradient(colors: [Theme.gold.opacity(0.20 + 0.06 * breath), .clear], center: .center, startRadius: 0, endRadius: w * 0.8))
                        .frame(width: w * 1.6, height: h * 0.7)
                        .blur(radius: 60)
                        .offset(x: tilt.x * 4 + 20 * sin(t / 37), y: -h * 0.38 + tilt.y * 4)

                    // 2 — smoky silver veils (mid distance: 12 pt)
                    ForEach(0..<3, id: \.self) { i in
                        let phase = Double(i) * 2.1
                        Ellipse()
                            .fill(Theme.silver.opacity(0.045 + 0.02 * sin(t / 9 + phase)))
                            .frame(width: w * (0.9 + 0.2 * Double(i)), height: h * 0.22)
                            .rotationEffect(.degrees(-18 + Double(i) * 14 + 4 * sin(t / 23 + phase)))
                            .blur(radius: 40)
                            .offset(x: tilt.x * 12 + w * 0.15 * sin(t / 41 + phase),
                                    y: h * (0.05 + 0.22 * Double(i)) - h * 0.2 + tilt.y * 12)
                    }

                    // 3 — a deep well of light under the content, breathing slowly (20 pt)
                    Circle()
                        .fill(RadialGradient(colors: [Theme.goldLight.opacity(0.05 + 0.05 * breath), .clear], center: .center, startRadius: 0, endRadius: w * 0.55))
                        .frame(width: w * 1.1, height: w * 1.1)
                        .blur(radius: 30)
                        .offset(x: tilt.x * 20, y: h * 0.18 + tilt.y * 20)

                    // 4 — floating motes at several depths (near ones bigger, softer, faster, more parallax)
                    Canvas { g, size in
                        var rng = SeededRandom(seed: 21)
                        for _ in 0..<46 {
                            let depth = rng.next()                       // 0 far … 1 near
                            let bx = rng.next() * size.width, by = rng.next() * size.height
                            let speed = 3 + 10 * depth                    // pt per second, rising
                            let y = (by - CGFloat(t) * speed).truncatingRemainder(dividingBy: size.height + 40)
                            let yy = y < -20 ? y + size.height + 40 : y
                            let xx = bx + CGFloat(8 * sin(t / (7 + Double(depth) * 5) + Double(bx)))
                            let px = xx + CGFloat(tilt.x) * (8 + 40 * depth)
                            let py = yy + CGFloat(tilt.y) * (8 + 40 * depth)
                            let r = 0.6 + 2.6 * depth * depth
                            let a = Double((0.10 + 0.35 * (1 - depth)) * (0.6 + 0.4 * CGFloat(breath)))
                            let rect = CGRect(x: px - r * 2, y: py - r * 2, width: r * 4, height: r * 4)
                            g.fill(Path(ellipseIn: rect), with: .radialGradient(
                                Gradient(colors: [Theme.goldLight.opacity(a), .clear]),
                                center: CGPoint(x: px, y: py), startRadius: 0, endRadius: r * 2))
                        }
                    }

                    // 5 — vignette: the edges fall into the dark, the eye rests in the middle
                    RadialGradient(colors: [.clear, Color.black.opacity(0.75)], center: .center,
                                   startRadius: min(w, h) * 0.35, endRadius: max(w, h) * 0.75)
                }
                .frame(width: w, height: h)
                .clipped()
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { TiltMotion.shared.start() }
        .onDisappear { TiltMotion.shared.stop() }
    }
}

/// Lifts a panel above the background: its shadow and a faint sheen shift with the tilt,
/// as if a fixed light were above the phone.
struct Floating: ViewModifier {
    @ObservedObject private var tilt = TiltMotion.shared
    var depth: CGFloat = 1
    func body(content: Content) -> some View {
        content
            .offset(x: CGFloat(-tilt.x) * 2 * depth, y: CGFloat(-tilt.y) * 2 * depth)
            .shadow(color: .black.opacity(0.55), radius: 18 * depth,
                    x: CGFloat(tilt.x) * 10 * depth, y: 12 * depth + CGFloat(tilt.y) * 8 * depth)
    }
}

extension View {
    func floating(_ depth: CGFloat = 1) -> some View { modifier(Floating(depth: depth)) }
}
