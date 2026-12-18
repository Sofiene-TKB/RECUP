import SwiftUI

struct Card<Content: View>: View {
    let title: String
    let icon: String
    let content: Content

    init(_ title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.system(size: 16, weight: .regular))
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(SmokedGlass(radius: 16))
    }
}

struct ScoreRing: View {
    let score: Int
    let color: Color

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.2), lineWidth: 10)
            Circle()
                .trim(from: 0, to: CGFloat(score) / 100)
                .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(score)")
                .font(.system(size: 28, weight: .light, design: .default))
        }
        .frame(width: 84, height: 84)
    }
}

struct StatRow: View {
    let label: String
    let value: String
    var detail: String? = nil

    var body: some View {
        HStack {
            Text(label).foregroundColor(.secondary)
            Spacer()
            Text(value).fontWeight(.regular)
            if let d = detail {
                Text(d).font(.caption).foregroundColor(.secondary)
            }
        }
        .font(.subheadline)
    }
}

struct TrendSymbol: View {
    let value: Int   // -1, 0, +1

    var body: some View {
        switch value {
        case 1: Image(systemName: "arrow.up.circle.fill").foregroundColor(Theme.good)
        case -1: Image(systemName: "arrow.down.circle.fill").foregroundColor(Theme.caution)
        default: Image(systemName: "minus.circle.fill").foregroundColor(.gray)
        }
    }
}

enum Fmt {
    /// 1:05:09 or 05:09
    static func clock(_ seconds: Double) -> String {
        let t = max(0, Int(seconds))
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t % 3600 / 60, t % 60) : String(format: "%02d:%02d", t / 60, t % 60)
    }
    static func num(_ v: Double) -> String {
        abs(v - v.rounded()) < 0.05 ? String(Int(v.rounded())) : String(format: "%.1f", v)
    }
    static func thousands(_ v: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "fr_FR")
        return f.string(from: NSNumber(value: v)) ?? String(v)
    }
    static func hours(_ h: Double) -> String {
        let total = Int((h * 60).rounded())
        return "\(total / 60) h \(String(format: "%02d", total % 60))"
    }
    static func time(_ d: Date) -> String {
        d.formatted(date: .omitted, time: .shortened)
    }
    static func day(_ d: Date) -> String {
        d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
    static func signed(_ v: Double, unit: String, digits: Int = 0) -> String {
        let s = String(format: "%.\(digits)f", v)
        return (v >= 0 ? "+" : "") + s + unit
    }
}

func readinessColor(_ score: Int) -> Color {
    if score >= 65 { return Theme.good }
    if score >= 30 { return .blue }
    return Theme.caution
}

func resilienceColor(_ label: String) -> Color {
    switch label {
    case "Optimal": return Theme.good
    case "Faible": return Theme.caution
    default: return .blue
    }
}
