import SwiftUI

enum Theme {
    // Materials: obsidian, champagne gold, chrome, smoked glass
    static let obsidian = Color(red: 0.027, green: 0.031, blue: 0.040)
    static let gold = Color(red: 0.86, green: 0.74, blue: 0.53)
    static let goldLight = Color(red: 0.97, green: 0.90, blue: 0.74)
    static let goldDeep = Color(red: 0.58, green: 0.46, blue: 0.29)
    static let chrome = Color(red: 0.82, green: 0.84, blue: 0.87)
    static let chromeDark = Color(red: 0.38, green: 0.41, blue: 0.45)

    // Muted jewel tones for the metrics
    static let recovery = Color(red: 0.42, green: 0.80, blue: 0.66)    // emerald
    static let sleep = Color(red: 0.64, green: 0.60, blue: 0.92)       // amethyst
    static let heart = Color(red: 0.90, green: 0.42, blue: 0.45)       // ruby
    static let activity = Color(red: 0.93, green: 0.68, blue: 0.40)    // amber
    static let jump = Color(red: 0.92, green: 0.80, blue: 0.55)        // champagne
    static let power = Color(red: 0.90, green: 0.64, blue: 0.62)       // rose gold
    static let speed = Color(red: 0.52, green: 0.70, blue: 0.94)       // sapphire
    static let decel = Color(red: 0.74, green: 0.72, blue: 0.92)       // platinum lilac
    static let card = Color.white.opacity(0.055)

    static var goldGradient: LinearGradient {
        LinearGradient(colors: [goldLight, gold, goldDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var chromeGradient: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.95), chrome, chromeDark, chrome], startPoint: .top, endPoint: .bottom)
    }
    static var hairline: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.28), gold.opacity(0.22), Color.white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func gradient(_ c: Color) -> LinearGradient {
        LinearGradient(colors: [c.opacity(0.16), c.opacity(0.02)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Floating smoked-glass panel with a fine luminous edge and soft depth
struct TintCard: ViewModifier {
    var color: Color = .gray
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.black.opacity(0.38)))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.gradient(color)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Theme.hairline, lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(0.55), radius: 18, x: 0, y: 10)
    }
}

extension View {
    func tintCard(_ color: Color = .gray) -> some View { modifier(TintCard(color: color)) }

    /// Obsidian background for a whole screen (lists and forms included)
    func luxScreen() -> some View {
        self.scrollContentBackground(.hidden)
            .background(ObsidianBackground())
    }

    /// Small engraved label: uppercase, wide tracking, champagne gold
    func luxLabel() -> some View {
        self.font(.caption2.weight(.semibold)).tracking(2.2).textCase(.uppercase).foregroundStyle(Theme.goldGradient)
    }
}

/// Deep obsidian with a slow, barely visible golden glow
struct ObsidianBackground: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1 / 20)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate / 18
            ZStack {
                Theme.obsidian
                RadialGradient(colors: [Theme.gold.opacity(0.16), .clear], center: UnitPoint(x: 0.5 + 0.25 * sin(t), y: 0.0),
                               startRadius: 10, endRadius: 420)
                RadialGradient(colors: [Theme.chrome.opacity(0.07), .clear], center: UnitPoint(x: 0.5 - 0.3 * cos(t * 0.7), y: 1.0),
                               startRadius: 10, endRadius: 380)
            }
        }
        .ignoresSafeArea()
    }
}

/// Button style that shrinks slightly when pressed (satisfying feedback)
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 0.68), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: configuration.isPressed) { _, new in new }
    }
}

/// Polished champagne-gold button that sinks when pressed
struct GoldButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.black.opacity(0.85))
            .padding(.horizontal, 20).padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(
                Capsule().fill(Theme.goldGradient)
                    .overlay(Capsule().fill(LinearGradient(colors: [Color.white.opacity(configuration.isPressed ? 0.05 : 0.45), .clear],
                                                           startPoint: .top, endPoint: .center)))
                    .overlay(Capsule().stroke(Theme.goldLight.opacity(0.8), lineWidth: 0.8))
            )
            .shadow(color: Theme.gold.opacity(configuration.isPressed ? 0.15 : 0.35), radius: configuration.isPressed ? 4 : 14, y: configuration.isPressed ? 1 : 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .offset(y: configuration.isPressed ? 1.5 : 0)
            .opacity(enabled ? 1 : 0.45)
            .animation(.spring(response: 0.2, dampingFraction: 0.65), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .medium), trigger: configuration.isPressed) { _, new in new }
    }
}

/// Brushed chrome secondary button
struct ChromeButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.white.opacity(0.92))
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(
                Capsule().fill(LinearGradient(colors: [Color.white.opacity(0.16), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().stroke(Theme.chromeGradient.opacity(0.6), lineWidth: 0.8))
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(enabled ? 1 : 0.45)
            .animation(.spring(response: 0.2, dampingFraction: 0.65), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, new in new }
    }
}

/// Metal toggle: champagne knob sliding in a smoked track
struct LuxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn ? AnyShapeStyle(Theme.goldGradient.opacity(0.55)) : AnyShapeStyle(Color.white.opacity(0.08)))
                    .overlay(Capsule().stroke(Theme.hairline, lineWidth: 0.8))
                    .frame(width: 52, height: 30)
                Circle()
                    .fill(Theme.chromeGradient)
                    .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
                    .frame(width: 26, height: 26)
                    .padding(2)
            }
            .onTapGesture {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { configuration.isOn.toggle() }
            }
            .sensoryFeedback(.selection, trigger: configuration.isOn)
        }
    }
}

/// Big ring with animated fill
struct BigRing: View {
    let value: Double        // 0…1
    let color: Color
    let label: String
    var size: CGFloat = 150
    @State private var shown: Double = 0

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: size * 0.09)
            Circle()
                .trim(from: 0, to: shown)
                .stroke(AngularGradient(colors: [color.opacity(0.6), color], center: .center),
                        style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(label)
                .font(.system(size: size * 0.3, weight: .bold, design: .rounded))
                .contentTransition(.numericText())
        }
        .frame(width: size, height: size)
        .onAppear { withAnimation(.easeOut(duration: 1.0)) { shown = value } }
        .onChange(of: value) { _, v in withAnimation(.easeOut(duration: 0.8)) { shown = v } }
    }
}

/// Small heart that pulses while the belt sends data
struct BeatingHeart: View {
    let bpm: Int?

    var body: some View {
        Image(systemName: "heart.fill")
            .foregroundStyle(bpm == nil ? Color.gray : Theme.heart)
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
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
