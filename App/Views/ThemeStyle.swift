import SwiftUI

// MARK: - Themes

enum ThemeKind: String, CaseIterable, Identifiable, Hashable {
    case recovery, heart, breath, sleep, effort, performance, coach
    var id: String { rawValue }

    var title: String {
        switch self {
        case .recovery: return "Récupération"
        case .heart: return "Cœur"
        case .breath: return "Respiration"
        case .sleep: return "Sommeil"
        case .effort: return "Effort"
        case .performance: return "Performance"
        case .coach: return "Coach"
        }
    }
    var icon: String {
        switch self {
        case .recovery: return "bolt.heart"
        case .heart: return "heart"
        case .breath: return "lungs"
        case .sleep: return "moon.stars"
        case .effort: return "flame"
        case .performance: return "figure.jumprope"
        case .coach: return "sparkles"
        }
    }
    /// The six bodies of the orbit (Recovery is the core)
    static let orbit: [ThemeKind] = [.heart, .breath, .sleep, .effort, .performance, .coach]

    var palette: NebulaPalette {
        switch self {
        case .recovery: return NebulaPalette(deep: (60, 40, 15), mid: (200, 160, 90), hot: (255, 245, 220), alt: (210, 120, 70), glow: 1.0)
        case .heart: return NebulaPalette(deep: (70, 8, 22), mid: (170, 40, 60), hot: (255, 215, 205), alt: (200, 70, 120), glow: 1.0)
        case .breath: return NebulaPalette(deep: (5, 50, 60), mid: (40, 150, 160), hot: (215, 255, 245), alt: (50, 110, 190), glow: 1.0)
        case .sleep: return NebulaPalette(deep: (40, 20, 110), mid: (120, 90, 230), hot: (235, 225, 255), alt: (70, 120, 255), glow: 1.0)
        case .effort: return NebulaPalette(deep: (70, 25, 10), mid: (200, 100, 50), hot: (255, 228, 195), alt: (210, 60, 50), glow: 1.0)
        case .performance: return NebulaPalette(deep: (25, 30, 40), mid: (130, 145, 165), hot: (240, 245, 255), alt: (90, 120, 170), glow: 1.0)
        case .coach: return NebulaPalette(deep: (35, 25, 10), mid: (170, 140, 80), hot: (255, 240, 210), alt: (120, 100, 70), glow: 0.8)
        }
    }

    var metal: LuxMetal {
        switch self {
        case .recovery:
            return LuxMetal(base: rgb(0.80, 0.71, 0.55), dark: rgb(0.40, 0.33, 0.22), light: rgb(0.98, 0.93, 0.82),
                            glow: rgb(0.85, 0.72, 0.50), glowLight: rgb(0.97, 0.90, 0.75), glowDeep: rgb(0.52, 0.44, 0.32),
                            ink: rgb(0.16, 0.12, 0.06))
        case .heart:
            return LuxMetal(base: rgb(0.50, 0.10, 0.16), dark: rgb(0.20, 0.03, 0.06), light: rgb(0.95, 0.72, 0.74),
                            glow: rgb(0.92, 0.40, 0.45), glowLight: rgb(1.0, 0.80, 0.80), glowDeep: rgb(0.45, 0.08, 0.13),
                            ink: rgb(0.99, 0.92, 0.92))
        case .breath:
            return LuxMetal(base: rgb(0.22, 0.52, 0.55), dark: rgb(0.06, 0.20, 0.24), light: rgb(0.80, 0.96, 0.95),
                            glow: rgb(0.40, 0.85, 0.85), glowLight: rgb(0.80, 1.0, 0.98), glowDeep: rgb(0.08, 0.35, 0.40),
                            ink: rgb(0.03, 0.14, 0.16))
        case .sleep:
            return LuxMetal(base: rgb(0.33, 0.30, 0.62), dark: rgb(0.10, 0.08, 0.26), light: rgb(0.85, 0.84, 0.98),
                            glow: rgb(0.60, 0.55, 1.0), glowLight: rgb(0.88, 0.86, 1.0), glowDeep: rgb(0.22, 0.18, 0.55),
                            ink: rgb(0.96, 0.95, 1.0))
        case .effort:
            return LuxMetal(base: rgb(0.72, 0.40, 0.24), dark: rgb(0.32, 0.13, 0.06), light: rgb(0.98, 0.80, 0.66),
                            glow: rgb(0.95, 0.55, 0.30), glowLight: rgb(1.0, 0.85, 0.70), glowDeep: rgb(0.50, 0.20, 0.08),
                            ink: rgb(0.18, 0.07, 0.02))
        case .performance:
            return LuxMetal(base: rgb(0.55, 0.59, 0.65), dark: rgb(0.20, 0.22, 0.26), light: rgb(0.92, 0.94, 0.97),
                            glow: rgb(0.70, 0.80, 0.95), glowLight: rgb(0.90, 0.94, 1.0), glowDeep: rgb(0.30, 0.38, 0.52),
                            ink: rgb(0.08, 0.09, 0.11))
        case .coach:
            return LuxMetal(base: rgb(0.17, 0.16, 0.15), dark: rgb(0.04, 0.04, 0.04), light: rgb(0.55, 0.50, 0.42),
                            glow: rgb(0.85, 0.72, 0.50), glowLight: rgb(0.97, 0.90, 0.75), glowDeep: rgb(0.52, 0.44, 0.32),
                            ink: rgb(0.93, 0.87, 0.75))
        }
    }
}

private func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }

struct NebulaPalette {
    var deep: SIMD3<Float>
    var mid: SIMD3<Float>
    var hot: SIMD3<Float>
    var alt: SIMD3<Float>
    var glow: Float

    init(deep: (Float, Float, Float), mid: (Float, Float, Float), hot: (Float, Float, Float), alt: (Float, Float, Float), glow: Float) {
        self.deep = SIMD3(deep.0 / 255, deep.1 / 255, deep.2 / 255)
        self.mid = SIMD3(mid.0 / 255, mid.1 / 255, mid.2 / 255)
        self.hot = SIMD3(hot.0 / 255, hot.1 / 255, hot.2 / 255)
        self.alt = SIMD3(alt.0 / 255, alt.1 / 255, alt.2 / 255)
        self.glow = glow
    }
}

// MARK: - Metal of the controls (each theme has its own)

struct LuxMetal {
    var base: Color
    var dark: Color
    var light: Color
    var glow: Color          // luminous accents (scales, rings, the light in gauges)
    var glowLight: Color
    var glowDeep: Color
    var ink: Color           // text engraved on the metal

    /// App default: machined silver with champagne-gold light
    static let silver = LuxMetal(base: Theme.silver, dark: Theme.chromeDark, light: .white,
                                 glow: Theme.gold, glowLight: Theme.goldLight, glowDeep: Theme.goldDeep,
                                 ink: Theme.ink)

    var glowGradient: LinearGradient {
        LinearGradient(colors: [glowLight, glow, glowDeep.opacity(0.9), glow], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    var rim: LinearGradient {
        LinearGradient(colors: [light, dark], startPoint: .top, endPoint: .bottom)
    }
}

private struct LuxMetalKey: EnvironmentKey {
    static let defaultValue = LuxMetal.silver
}

extension EnvironmentValues {
    var luxMetal: LuxMetal {
        get { self[LuxMetalKey.self] }
        set { self[LuxMetalKey.self] = newValue }
    }
}

extension View {
    /// Dresses a whole screen in a theme: its metal for every control and its own nebula behind
    func themed(_ kind: ThemeKind, heart: Bool = false, breath: Bool = false) -> some View {
        self.environment(\.luxMetal, kind.metal)
            .tint(kind.metal.glow)
            .scrollContentBackground(.hidden)
            .background(NebulaBackground(palette: kind.palette, syncHeart: heart, syncBreath: breath))
    }
}

// MARK: - Nebula background

/// Deep nebula drifting toward you, computed live on the graphics chip at reduced resolution,
/// with a sharp star field on top. It follows the tilt of the phone; on the Heart and Breath
/// themes it throbs with each heartbeat and swells with each breath.
struct NebulaBackground: View {
    let palette: NebulaPalette
    var syncHeart = false
    var syncBreath = false
    @State private var visible = true

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                // paused while another screen covers this one: no work for what you can't see
                TimelineView(.animation(minimumInterval: 1 / 60, paused: !visible)) { ctx in
                    let date = ctx.date
                    let t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2000)
                    let pulse = syncHeart ? LiveBody.shared.pulse(at: date) : 0
                    let breath = syncBreath ? LiveBody.shared.breath(at: date) : 0
                    NebulaLayer(size: size, palette: palette, time: Float(t),
                                tiltX: Float(TiltMotion.shared.x), tiltY: Float(TiltMotion.shared.y),
                                pulse: Float(pulse), breath: Float(breath))
                }
                StarParallax(size: size)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { visible = true; TiltMotion.shared.start() }
        .onDisappear { visible = false; TiltMotion.shared.stop() }
    }
}

private struct NebulaLayer: View {
    let size: CGSize
    let palette: NebulaPalette
    let time: Float
    let tiltX: Float
    let tiltY: Float
    let pulse: Float
    let breath: Float

    var body: some View {
        // drawn at 40 % of the screen resolution: the nebula is soft, the saving is big
        let k: CGFloat = 2.5
        let w: CGFloat = max(1, size.width / k)
        let h: CGFloat = max(1, size.height / k)
        let p = palette
        let shader = ShaderLibrary.nebula(
            .float2(Float(w), Float(h)),
            .float(time),
            .float3(p.deep.x, p.deep.y, p.deep.z),
            .float3(p.mid.x, p.mid.y, p.mid.z),
            .float3(p.hot.x, p.hot.y, p.hot.z),
            .float3(p.alt.x, p.alt.y, p.alt.z),
            .float2(tiltX, tiltY),
            .float(pulse),
            .float(breath),
            .float(p.glow)
        )
        return Rectangle()
            .fill(Color.black)
            .frame(width: w, height: h)
            .colorEffect(shader)
            .drawingGroup()
            .scaleEffect(k, anchor: .topLeading)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// Sharp stars at three depths; only this small view follows the tilt every frame
private struct StarParallax: View {
    let size: CGSize
    @ObservedObject private var tilt = TiltMotion.shared

    var body: some View {
        let tx: CGFloat = CGFloat(tilt.x)
        let ty: CGFloat = CGFloat(tilt.y)
        ZStack {
            StarField(size: size, seed: 5, count: 90, maxR: 0.7, alpha: 0.55).offset(x: tx * 4, y: ty * 4)
            StarField(size: size, seed: 9, count: 45, maxR: 1.0, alpha: 0.75).offset(x: tx * 12, y: ty * 12)
            StarField(size: size, seed: 13, count: 16, maxR: 1.5, alpha: 0.9).offset(x: tx * 26, y: ty * 26)
        }
    }
}

private struct StarField: View, Equatable {
    let size: CGSize
    let seed: UInt64
    let count: Int
    let maxR: CGFloat
    let alpha: Double

    var body: some View {
        Canvas { g, s in
            var rng = SeededRandom(seed: seed)
            for _ in 0..<count {
                let x: CGFloat = rng.next() * (s.width + 60) - 30
                let y: CGFloat = rng.next() * (s.height + 60) - 30
                let r: CGFloat = 0.3 + rng.next() * maxR
                let a: Double = alpha * Double(0.4 + rng.next() * 0.6)
                g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(a)))
            }
        }
        .frame(width: size.width, height: size.height)
        .drawingGroup()
    }
}
