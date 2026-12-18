import SwiftUI

enum Theme {
    static let recovery = Color(red: 0.20, green: 0.84, blue: 0.60)
    static let sleep = Color(red: 0.49, green: 0.42, blue: 0.98)
    static let heart = Color(red: 1.00, green: 0.33, blue: 0.42)
    static let activity = Color(red: 1.00, green: 0.58, blue: 0.20)
    static let jump = Color(red: 1.00, green: 0.80, blue: 0.20)
    static let power = Color(red: 0.98, green: 0.45, blue: 0.75)
    static let speed = Color(red: 0.25, green: 0.70, blue: 1.00)
    static let decel = Color(red: 0.62, green: 0.55, blue: 1.00)
    static let card = Color(.secondarySystemBackground)

    static func gradient(_ c: Color) -> LinearGradient {
        LinearGradient(colors: [c.opacity(0.35), c.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Rounded card with a soft tint of the topic colour
struct TintCard: ViewModifier {
    var color: Color = .gray
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Theme.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Theme.gradient(color))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(color.opacity(0.25), lineWidth: 1)
            )
    }
}

extension View {
    func tintCard(_ color: Color = .gray) -> some View { modifier(TintCard(color: color)) }
}

/// Button style that shrinks slightly when pressed (satisfying feedback)
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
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
