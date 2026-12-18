import SwiftUI

/// Sky gradient that follows the time of day ("Liquid Metal" look, idea from NOOP)
struct SkyBackground: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 300)) { ctx in
            let h = Double(Calendar.current.component(.hour, from: ctx.date)) + Double(Calendar.current.component(.minute, from: ctx.date)) / 60
            LinearGradient(colors: Self.colors(hour: h) + [Color(.systemBackground)], startPoint: .top, endPoint: .bottom)
                .animation(.easeInOut(duration: 2), value: h)
        }
        .ignoresSafeArea()
    }

    static func colors(hour h: Double) -> [Color] {
        switch h {
        case 5..<7: return [Color(red: 0.36, green: 0.30, blue: 0.62), Color(red: 0.93, green: 0.55, blue: 0.55)]   // dawn
        case 7..<11: return [Color(red: 0.30, green: 0.52, blue: 0.86), Color(red: 0.55, green: 0.72, blue: 0.92)]  // morning
        case 11..<17: return [Color(red: 0.22, green: 0.46, blue: 0.85), Color(red: 0.42, green: 0.62, blue: 0.90)] // day
        case 17..<20: return [Color(red: 0.40, green: 0.33, blue: 0.70), Color(red: 0.86, green: 0.50, blue: 0.45)] // dusk
        case 20..<22: return [Color(red: 0.20, green: 0.18, blue: 0.45), Color(red: 0.45, green: 0.30, blue: 0.55)] // evening
        default: return [Color(red: 0.05, green: 0.07, blue: 0.20), Color(red: 0.12, green: 0.12, blue: 0.30)]      // night
        }
    }
}

/// Animated wave
struct Wave: Shape {
    var phase: Double
    var level: Double          // 0…1
    var amplitude: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(phase, level) }
        set { phase = newValue.first; level = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let y0 = rect.height * (1 - level)
        p.move(to: CGPoint(x: 0, y: rect.height))
        p.addLine(to: CGPoint(x: 0, y: y0))
        let steps = 40
        for i in 0...steps {
            let x = rect.width * Double(i) / Double(steps)
            let y = y0 + amplitude * sin(Double(i) / Double(steps) * 2 * .pi * 1.3 + phase)
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.closeSubpath()
        return p
    }
}

/// Glass sphere filled with liquid up to the score (Charge / Effort / Rest)
struct LiquidOrb: View {
    let value: Double?           // 0…100
    let color: Color
    var size: CGFloat = 96
    @State private var shown: Double = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle().fill(Color.black.opacity(0.55))
                Wave(phase: t * 1.6 + 1.2, level: shown, amplitude: size * 0.035)
                    .fill(color.opacity(0.45))
                Wave(phase: t * 2.1, level: shown, amplitude: size * 0.045)
                    .fill(LinearGradient(colors: [color.opacity(0.95), color.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                // glass highlight
                Ellipse()
                    .fill(LinearGradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.55, height: size * 0.28)
                    .offset(y: -size * 0.28)
                Text(value.map { "\(Int($0.rounded()))" } ?? "--")
                    .font(.system(size: size * 0.32, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 3)
                    .contentTransition(.numericText())
            }
            .clipShape(Circle())
            .overlay(Circle().stroke(Theme.chromeGradient, lineWidth: size * 0.035))
            .overlay(Circle().stroke(Theme.goldGradient.opacity(0.7), lineWidth: 0.8).padding(-size * 0.03))
            .shadow(color: color.opacity(0.35), radius: size * 0.12)
        }
        .frame(width: size, height: size)
        .onAppear { withAnimation(.spring(duration: 1.4)) { shown = (value ?? 0) / 100 } }
        .onChange(of: value) { _, v in withAnimation(.spring(duration: 1.0)) { shown = (v ?? 0) / 100 } }
    }
}

/// The Charge / Effort / Rest card
struct OrbsCard: View {
    @EnvironmentObject var engine: AnalysisEngine

    var body: some View {
        let charge = engine.todayCharge
        let effort = engine.todayLoad?.effort
        let rest = engine.lastNight.flatMap { $0.key == DayKey.key(Date()) ? $0.sleepScore.map(Double.init) : nil }
        HStack(spacing: 10) {
            NavigationLink { ChargeDetailView() } label: {
                orb("CHARGE", charge?.score, charge?.color ?? .gray, charge?.confidence.rawValue ?? "Calibrage")
            }
            NavigationLink { EffortDetailView() } label: {
                orb("EFFORT", effort, Theme.speed, effort == nil ? "Pas de données" : "Aujourd'hui")
            }
            NavigationLink { NightView() } label: {
                orb("REPOS", rest, Color(red: 0.75, green: 0.80, blue: 0.88), rest.map { sleepScoreLabel(Int($0)) } ?? "Cette nuit")
            }
        }
        .buttonStyle(PressableStyle())
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.ultraThinMaterial))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.15), lineWidth: 1))
    }

    private func orb(_ title: String, _ value: Double?, _ color: Color, _ sub: String) -> some View {
        VStack(spacing: 8) {
            LiquidOrb(value: value, color: color, size: 92)
            HStack(spacing: 3) {
                Text(title).luxLabel()
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.7))
            }
            Text(sub).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(Color.white.opacity(0.12)))
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

/// "Lecture du jour": Primed / Balanced / Strained / Run down with its drivers
struct DayReadCard: View {
    @EnvironmentObject var engine: AnalysisEngine
    @State private var open = false

    var body: some View {
        let r = engine.dayRead
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Lecture du jour").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Text(r.confidence.rawValue).font(.caption2.bold())
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(r.confidence.color.opacity(0.2)))
                    .foregroundStyle(r.confidence.color)
            }
            Text(r.level).font(.title.bold()).foregroundStyle(r.color)
            Text(r.message).font(.subheadline)
            if !r.signals.isEmpty {
                Button { withAnimation(.snappy) { open.toggle() } } label: {
                    HStack {
                        Text(open ? "Masquer les raisons" : "Voir les \(r.signals.count) raisons").font(.footnote.bold())
                        Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption)
                    }
                }
                if open {
                    ForEach(r.signals) { s in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: s.flag.icon).foregroundStyle(s.flag.color)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.label).font(.subheadline.bold())
                                Text(s.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }
        }
        .tintCard(r.color)
    }
}

/// Small horizontal weight bar (used on the "how it's computed" page)
struct WeightBar: View {
    let label: String
    let weight: Double
    let z: Double?
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.subheadline)
                Spacer()
                if let z = z {
                    Text(String(format: "%@%.1f σ", z >= 0 ? "+" : "", z))
                        .font(.caption.monospacedDigit()).foregroundStyle(z >= 0 ? Theme.recovery : .orange)
                }
                Text("\(Int((weight * 100).rounded())) %").font(.caption.bold()).foregroundStyle(color)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.2))
                    Capsule().fill(color).frame(width: geo.size.width * CGFloat(weight))
                }
            }
            .frame(height: 6)
        }
    }
}
