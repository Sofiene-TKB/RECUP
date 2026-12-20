import SwiftUI

// MARK: - Palette
// Matte obsidian, smoked glass, machined silver, brushed champagne gold.
// No saturated colours: every metric uses a muted metal tone.

enum Theme {
    // Materials
    static let obsidian = Color(red: 0.035, green: 0.036, blue: 0.040)
    static let obsidianRaised = Color(red: 0.070, green: 0.071, blue: 0.078)
    static let gold = Color(red: 0.80, green: 0.71, blue: 0.55)          // brushed champagne, desaturated
    static let goldLight = Color(red: 0.93, green: 0.87, blue: 0.75)
    static let goldDeep = Color(red: 0.52, green: 0.44, blue: 0.32)
    static let silver = Color(red: 0.86, green: 0.87, blue: 0.89)        // cold machined silver
    static let chrome = Color(red: 0.74, green: 0.76, blue: 0.79)
    static let chromeDark = Color(red: 0.30, green: 0.31, blue: 0.34)
    static let platinum = Color(red: 0.90, green: 0.90, blue: 0.91)
    static let ink = Color(red: 0.10, green: 0.10, blue: 0.11)           // engraved text on metal

    // Muted metal tones for metrics (kept for the existing code)
    static let recovery = Color(red: 0.80, green: 0.74, blue: 0.60)      // champagne
    static let sleep = Color(red: 0.70, green: 0.72, blue: 0.80)         // platinum, cold
    static let heart = Color(red: 0.76, green: 0.55, blue: 0.48)         // rose copper
    static let activity = Color(red: 0.74, green: 0.60, blue: 0.43)      // bronze
    static let jump = Color(red: 0.91, green: 0.84, blue: 0.70)          // pale gold
    static let power = Color(red: 0.80, green: 0.62, blue: 0.56)         // rose gold
    static let speed = Color(red: 0.62, green: 0.68, blue: 0.75)         // steel
    static let decel = Color(red: 0.74, green: 0.74, blue: 0.80)         // platinum
    static let card = Color.white.opacity(0.04)

    // Semantic states, discreet
    static let good = Color(red: 0.84, green: 0.79, blue: 0.64)
    static let caution = Color(red: 0.78, green: 0.62, blue: 0.40)
    static let alert = Color(red: 0.72, green: 0.42, blue: 0.38)

    static var goldGradient: LinearGradient {
        LinearGradient(colors: [goldLight, gold, goldDeep.opacity(0.9), gold], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var chromeGradient: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.95), silver, chromeDark, chrome, silver], startPoint: .top, endPoint: .bottom)
    }
    /// Fine luminous edge: light from the top, fading out
    static var hairline: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.06), Color.white.opacity(0.02), Color.white.opacity(0.08)],
                       startPoint: .top, endPoint: .bottom)
    }
    static var goldHairline: LinearGradient {
        LinearGradient(colors: [goldLight.opacity(0.7), gold.opacity(0.25), gold.opacity(0.05), gold.opacity(0.3)], startPoint: .top, endPoint: .bottom)
    }
    /// Used by older code for a tinted wash: now neutral smoked glass
    static func gradient(_ c: Color) -> LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.06), Color.white.opacity(0.015)], startPoint: .top, endPoint: .bottom)
    }

    /// Thin elegant numerals (sans-serif, light)
    static func numerals(_ size: CGFloat, _ weight: Font.Weight = .thin) -> Font {
        .system(size: size, weight: weight, design: .default).monospacedDigit()
    }
}

// MARK: - Materials

/// Matte obsidian with a soft vignette and an almost invisible grain
struct ObsidianBackground: View {
    var body: some View { DepthBackdrop(theme: IrisThemes.nectar, focus: 160) }
}

struct SeededRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 | 1 }
    mutating func next() -> CGFloat {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return CGFloat(state % 10_000) / 10_000
    }
}

/// Brushed metal surface (straight brushing), for buttons and plates
struct BrushedMetal: View {
    var base: Color? = nil
    var dark: Color? = nil
    @Environment(\.luxMetal) private var metal
    var body: some View {
        let b = base ?? metal.base
        let d = dark ?? metal.dark
        let l = metal.light
        ZStack {
            LinearGradient(colors: [l.opacity(0.98), b, d.opacity(0.9), b, l.opacity(0.8)],
                           startPoint: .top, endPoint: .bottom)
            Image(uiImage: MetalTextures.brushed).resizable(resizingMode: .tile)
        }
    }
}

/// Brushing textures, painted once for the whole app and reused by every control (no redraw while scrolling)
enum MetalTextures {
    @MainActor static let brushed: UIImage = CelestialArt.image("tex-brushed", size: CGSize(width: 256, height: 128)) {
        Canvas { ctx, size in
            var rng = SeededRandom(seed: 3)
            var y: CGFloat = 0
            while y < size.height {
                let a = 0.04 + rng.next() * 0.08
                let dark = rng.next() > 0.5
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.5)),
                         with: .color(dark ? Color.black.opacity(a) : Color.white.opacity(a)))
                y += 0.7 + rng.next() * 1.3
            }
        }
    }
    @MainActor static let concentric: UIImage = CelestialArt.image("tex-concentric", size: CGSize(width: 160, height: 160)) {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            var r: CGFloat = 1
            var rng = SeededRandom(seed: 11)
            while r < size.width / 2 {
                let a = 0.03 + rng.next() * 0.07
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                           with: .color(rng.next() > 0.5 ? Color.black.opacity(a) : Color.white.opacity(a)), lineWidth: 0.5)
                r += 0.8 + rng.next() * 0.9
            }
        }
    }
}

/// Machined disc: concentric brushing with a conic light, like a B&O knob or a watch crown
struct MachinedDisc: View {
    var base: Color? = nil
    var dark: Color? = nil
    var lightAngle: Double = 0
    @Environment(\.luxMetal) private var metal
    var body: some View {
        let b = base ?? metal.base
        let d = dark ?? metal.dark
        let l = metal.light
        ZStack {
            Circle().fill(AngularGradient(colors: [l, b, d, b, l.opacity(0.95), b, d, b, l],
                                          center: .center, angle: .degrees(lightAngle)))
            Image(uiImage: MetalTextures.concentric).resizable().clipShape(Circle())
        }
    }
}

// MARK: - Panels

/// Floating smoked-glass panel: bevel lit from above, soft inner shadow below, fine silver edge
struct TintCard: ViewModifier {
    var color: Color = .gray
    var radius: CGFloat = 22
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SmokedGlass(radius: radius))
    }
}

struct SmokedGlass: View {
    var radius: CGFloat = 22
    var body: some View {
        // the glass of the iris worlds: deep black, a rim lit from the top left, a faint nacre glow
        let shape = RoundedRectangle(cornerRadius: max(radius, 24), style: .continuous)
        shape.fill(LinearGradient(colors: [Color.white.opacity(0.07), Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom))
            .overlay(shape.fill(Color.black.opacity(0.35)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.5), Color(red: 0.84, green: 0.6, blue: 0.9).opacity(0.08), Color(red: 0.55, green: 0.8, blue: 1).opacity(0.35)],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
            .shadow(color: Color(red: 0.84, green: 0.6, blue: 0.9).opacity(0.18), radius: 16, x: 0, y: 6)
    }
}

/// Recessed well, as if milled into the surface (for tracks, inputs, button bays)
struct RecessedWell<S: Shape>: View {
    let shape: S
    var body: some View {
        shape.fill(LinearGradient(colors: [Color.black.opacity(0.85), Color.black.opacity(0.45)], startPoint: .top, endPoint: .bottom))
            .overlay(shape.stroke(LinearGradient(colors: [Color.black.opacity(0.9), Color.white.opacity(0.16)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
    }
}

extension View {
    func tintCard(_ color: Color = .gray) -> some View { modifier(TintCard(color: color)) }

    /// Obsidian background for a whole screen (lists and forms included)
    func luxScreen() -> some View {
        self.scrollContentBackground(.hidden)
            .background(ObsidianBackground())
            .toolbarBackground(.hidden, for: .navigationBar)
            .preferredColorScheme(.dark)
    }

    /// Engraved label: small capitals, wide tracking, cut into the metal
    func luxLabel() -> some View {
        self.font(.system(size: 10.5, weight: .medium)).tracking(2.6).textCase(.uppercase)
            .foregroundStyle(Theme.chrome.opacity(0.85))
            .shadow(color: .black.opacity(0.9), radius: 0, x: 0, y: -0.6)
            .shadow(color: .white.opacity(0.08), radius: 0, x: 0, y: 0.6)
    }

    /// Engraved gold label for accents
    func luxGoldLabel() -> some View {
        self.font(.system(size: 10.5, weight: .medium)).tracking(2.6).textCase(.uppercase)
            .foregroundStyle(Theme.gold)
            .shadow(color: .black.opacity(0.9), radius: 0, x: 0, y: -0.6)
    }
}

// MARK: - Buttons

/// Button style that sinks slightly when pressed
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .brightness(configuration.isPressed ? -0.05 : 0)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light, intensity: 0.55), trigger: configuration.isPressed) { _, new in new }
    }
}

/// Main button: machined silver plate, engraved text, a thin champagne ring. Sinks into its bay when pressed.
struct GoldButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.luxMetal) private var metal
    func makeBody(configuration: Configuration) -> some View {
        let p = configuration.isPressed
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .tracking(1.2)
            .textCase(.uppercase)
            .foregroundStyle(metal.ink)
            .shadow(color: .black.opacity(0.35), radius: 0, x: 0, y: -0.6)
            .padding(.horizontal, 22).padding(.vertical, 15)
            .frame(maxWidth: .infinity)
            .background(
                ZStack {
                    BrushedMetal().clipShape(Capsule())
                    Capsule().fill(Color.black.opacity(p ? 0.12 : 0))
                    Capsule().stroke(metal.rim, lineWidth: 0.8)
                    Capsule().stroke(metal.glow.opacity(0.6), lineWidth: 0.7).padding(3)
                }
            )
            .padding(3)
            .background(RecessedWell(shape: Capsule()))
            .shadow(color: .black.opacity(p ? 0.2 : 0.55), radius: p ? 2 : 10, y: p ? 1 : 6)
            .scaleEffect(p ? 0.985 : 1)
            .offset(y: p ? 1 : 0)
            .opacity(enabled ? 1 : 0.4)
            .animation(.spring(response: 0.18, dampingFraction: 0.62), value: p)
            .sensoryFeedback(.impact(weight: .medium, intensity: 0.8), trigger: p) { _, new in new }
    }
}

/// Secondary button: smoked bay with a machined silver edge
struct ChromeButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.luxMetal) private var metal
    func makeBody(configuration: Configuration) -> some View {
        let p = configuration.isPressed
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .tracking(0.6)
            .foregroundStyle(p ? metal.glowLight : Theme.platinum)
            .padding(.horizontal, 16).padding(.vertical, 11)
            .background(
                ZStack {
                    RecessedWell(shape: Capsule())
                    Capsule().stroke(LinearGradient(colors: [metal.light.opacity(0.8), metal.dark.opacity(0.6), metal.base.opacity(0.6)],
                                                    startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    if p { Capsule().stroke(metal.glow.opacity(0.8), lineWidth: 0.8).blur(radius: 1.5) }
                }
            )
            .scaleEffect(p ? 0.97 : 1)
            .opacity(enabled ? 1 : 0.4)
            .animation(.spring(response: 0.2, dampingFraction: 0.65), value: p)
            .sensoryFeedback(.impact(weight: .light), trigger: p) { _, new in new }
    }
}

/// Toggle: a machined silver knob sliding in a milled groove; a champagne light shows "on"
struct LuxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                RecessedWell(shape: Capsule()).frame(width: 54, height: 30)
                Capsule()
                    .stroke(Theme.gold.opacity(configuration.isOn ? 0.8 : 0), lineWidth: 1)
                    .blur(radius: configuration.isOn ? 0.8 : 0)
                    .frame(width: 54, height: 30)
                MachinedDisc(lightAngle: configuration.isOn ? 40 : -40)
                    .overlay(Circle().stroke(LinearGradient(colors: [.white, Theme.chromeDark], startPoint: .top, endPoint: .bottom), lineWidth: 0.6))
                    .overlay(Circle().fill(configuration.isOn ? Theme.goldLight : Color.black.opacity(0.4)).frame(width: 4, height: 4)
                        .shadow(color: configuration.isOn ? Theme.gold : .clear, radius: 3))
                    .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
                    .frame(width: 26, height: 26)
                    .padding(2)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.68)) { configuration.isOn.toggle() }
            }
            .sensoryFeedback(.impact(weight: .medium, intensity: 0.7), trigger: configuration.isOn)
        }
    }
}

/// Big ring: thin champagne arc on a dark dial, light numerals
struct BigRing: View {
    let value: Double        // 0…1
    let color: Color
    let label: String
    var size: CGFloat = 150
    @State private var shown: Double = 0

    var body: some View {
        ZStack {
            WatchDial(size: size)
            Circle()
                .trim(from: 0, to: shown)
                .stroke(Theme.goldGradient, style: StrokeStyle(lineWidth: size * 0.025, lineCap: .round))
                .shadow(color: Theme.gold.opacity(0.6), radius: 4)
                .rotationEffect(.degrees(-90))
                .padding(size * 0.1)
            Text(label)
                .font(Theme.numerals(size * 0.26))
                .foregroundStyle(Theme.platinum)
                .contentTransition(.numericText())
        }
        .frame(width: size, height: size)
        .onAppear { withAnimation(.spring(duration: 1.2)) { shown = value } }
        .onChange(of: value) { _, v in withAnimation(.spring(duration: 0.9)) { shown = v } }
    }
}

/// Black lacquer dial with a machined bezel and a minute track, like fine watchmaking
struct WatchDial: View {
    var size: CGFloat
    var body: some View {
        ZStack {
            MachinedDisc(base: Theme.chrome, dark: Theme.chromeDark, lightAngle: -30)
            Canvas { ctx, s in
                let c = CGPoint(x: s.width / 2, y: s.height / 2)
                let inner: CGFloat = s.width / 2 - size * 0.045
                let face = Path(ellipseIn: CGRect(x: c.x - inner, y: c.y - inner, width: 2 * inner, height: 2 * inner))
                ctx.fill(face, with: .radialGradient(Gradient(colors: [Color(white: 0.10), Color(white: 0.02)]),
                                                     center: CGPoint(x: s.width * 0.45, y: s.height * 0.35), startRadius: 1, endRadius: size * 0.5))
                ctx.stroke(face, with: .color(Color.black.opacity(0.8)), lineWidth: 1.5)
                for i in 0..<60 {
                    let a: Double = Double(i) * 6 * Double.pi / 180
                    let major = i % 5 == 0
                    let r1: CGFloat = inner - size * 0.03
                    let r2: CGFloat = r1 - (major ? size * 0.05 : size * 0.025)
                    var t = Path()
                    t.move(to: CGPoint(x: c.x + r1 * CGFloat(sin(a)), y: c.y - r1 * CGFloat(cos(a))))
                    t.addLine(to: CGPoint(x: c.x + r2 * CGFloat(sin(a)), y: c.y - r2 * CGFloat(cos(a))))
                    ctx.stroke(t, with: .color(Theme.silver.opacity(major ? 0.85 : 0.25)), lineWidth: major ? 1.4 : 0.6)
                }
            }
        }
        .frame(width: size, height: size)
        .compositingGroup()
        .shadow(color: .black.opacity(0.6), radius: size * 0.06, y: size * 0.04)
    }
}

/// Small heart that pulses while the belt sends data
struct BeatingHeart: View {
    let bpm: Int?

    var body: some View {
        Image(systemName: "heart.fill")
            .foregroundStyle(bpm == nil ? Theme.chromeDark : Theme.heart)
            .symbolEffect(.pulse, options: .repeating, isActive: bpm != nil)
    }
}

/// Mini sparkline for metric tiles
struct Sparkline: View {
    let points: [ValuePoint]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let vals = points.map { $0.value }
            if vals.count >= 2, let lo = vals.min(), let hi = vals.max() {
                let range = max(hi - lo, 0.0001)
                Path { p in
                    for (i, v) in vals.enumerated() {
                        let x = geo.size.width * CGFloat(i) / CGFloat(vals.count - 1)
                        let y = geo.size.height * (1 - CGFloat((v - lo) / range))
                        if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }
                .stroke(Theme.goldGradient, style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
