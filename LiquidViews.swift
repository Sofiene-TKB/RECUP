import SwiftUI

/// Sky gradient that follows the time of day ("Liquid Metal" look, idea from NOOP)
struct SkyBackground: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 300)) { ctx in
            let h = Double(Calendar.current.component(.hour, from: ctx.date)) + Double(Calendar.current.component(.minute, from: ctx.date)) / 60
            LinearGradient(colors: Self.colors(hour: h) + [Theme.obsidian], startPoint: .top, endPoint: .bottom)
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

/// Score dial (Charge / Effort / Rest): lacquered dial, machined bezel, champagne arc
struct LiquidOrb: View {
    let value: Double?           // 0…100
    let color: Color
    var size: CGFloat = 96
    @State private var shown: Double = 0

    var body: some View {
        ZStack {
            WatchDial(size: size)
            Circle()
                .trim(from: 0, to: shown)
                .stroke(Theme.goldGradient, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                .shadow(color: Theme.gold.opacity(0.75), radius: 3)
                .rotationEffect(.degrees(-90))
                .padding(size * 0.15)
            // small champagne bead at the tip of the arc
            Circle().fill(Theme.goldLight).frame(width: 4, height: 4)
                .shadow(color: Theme.gold, radius: 3)
                .offset(y: -(size * 0.35))
                .rotationEffect(.degrees(shown * 360))
                .opacity(value == nil ? 0 : 1)
            Text(value.map { "\(Int($0.rounded()))" } ?? "—")
                .font(Theme.numerals(size * 0.28))
                .foregroundStyle(Theme.platinum)
                .contentTransition(.numericText())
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
        .background(SmokedGlass(radius: 28))
    }

    private func orb(_ title: String, _ value: Double?, _ color: Color, _ sub: String) -> some View {
        VStack(spacing: 8) {
            LiquidOrb(value: value, color: color, size: 92)
            HStack(spacing: 3) {
                Text(title).luxLabel()
                Image(systemName: "chevron.right").font(.system(size: 8, weight: .medium)).foregroundStyle(Theme.chrome.opacity(0.6))
            }
            Text(sub).font(.system(size: 10, weight: .regular)).foregroundStyle(Theme.chrome.opacity(0.8))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(RecessedWell(shape: Capsule()))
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
                Text(r.confidence.rawValue).font(.caption2.weight(.medium))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(r.confidence.color.opacity(0.2)))
                    .foregroundStyle(r.confidence.color)
            }
            Text(r.level).font(.system(size: 30, weight: .thin)).foregroundStyle(Theme.platinum)
            Text(r.message).font(.subheadline)
            if !r.signals.isEmpty {
                Button { withAnimation(.snappy) { open.toggle() } } label: {
                    HStack {
                        Text(open ? "Masquer les raisons" : "Voir les \(r.signals.count) raisons").font(.footnote.weight(.medium))
                        Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption)
                    }
                }
                if open {
                    ForEach(r.signals) { s in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: s.flag.icon).foregroundStyle(s.flag.color)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.label).font(.subheadline.weight(.medium))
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
                        .font(.caption.monospacedDigit()).foregroundStyle(z >= 0 ? Theme.recovery : Theme.caution)
                }
                Text("\(Int((weight * 100).rounded())) %").font(.caption.weight(.medium)).foregroundStyle(color)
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
