import SwiftUI

/// The armillary sphere: travel through time. Choose the scale (day, week, month, year),
/// turn the ring to go back step by step; the nectar of that period floats in the centre
/// and each nectar shows its average.
struct ObservatoryView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore

    enum Scale: Int, CaseIterable, Identifiable {
        case day = 1, week = 7, month = 30, year = 365
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .day: return "Jour"
            case .week: return "Semaine"
            case .month: return "Mois"
            case .year: return "Année"
            }
        }
    }

    @State private var scale: Scale = .week
    @State private var back: Double = 0
    @State private var series: [ThemeKind: [String: Double]] = [:]

    private let nectars: [ThemeKind] = [.sleep, .heart, .breath, .effort, .performance, .nutrition]

    private var range: (start: Date, end: Date) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let n = scale.rawValue
        let end = cal.date(byAdding: .day, value: -Int(back) * n + 1, to: today) ?? today
        let start = cal.date(byAdding: .day, value: -n, to: end) ?? end
        return (start, end)
    }

    private func mean(_ k: ThemeKind) -> Double? {
        guard let s = series[k] else { return nil }
        let a = DayKey.key(range.start), b = DayKey.key(range.end)
        var sum = 0.0, n = 0
        for (key, v) in s where key >= a && key < b { sum += v; n += 1 }
        if k == .performance { return s.filter { $0.key >= a && $0.key < b }.map(\.value).max() }
        return n == 0 ? nil : sum / Double(n)
    }

    var body: some View {
        let elixir = mean(.recovery)
        ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 6) {
                    ForEach(Scale.allCases) { s in
                        Button { withAnimation(.spring(response: 0.35)) { scale = s; back = 0 } } label: {
                            Text(s.title).font(.system(size: 13, weight: scale == s ? .semibold : .regular))
                                .foregroundStyle(scale == s ? Theme.ink : Theme.chrome)
                                .padding(.vertical, 8).frame(maxWidth: .infinity)
                                .background { if scale == s { BrushedMetal().clipShape(Capsule()) } else { RecessedWell(shape: Capsule()) } }
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .sensoryFeedback(.selection, trigger: scale)
                ArmillarySphere(level: (elixir ?? 0) / 100, angle: back * 18)
                    .frame(height: 260)
                Text(periodTitle).font(.system(size: 15, weight: .light)).foregroundStyle(Theme.chrome)
                Text(elixir.map { "Nectar moyen : \(Int($0.rounded())) · \(NectarGrade.names[NectarGrade.grade($0 / 100)])" } ?? "Pas de nectar mesuré sur cette période")
                    .font(.system(size: 20, weight: .thin)).foregroundStyle(Theme.platinum)
                RotaryKnob(value: $back, range: 0...52, step: 1, label: "Remonter le temps", unit: scale.title.lowercased(), size: 104)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(nectars) { k in
                        StatPlate(title: k.nectar, value: mean(k).map { format(k, $0) } ?? "—")
                    }
                }
            }
            .padding()
        }
        .themed(.recovery)
        .navigationTitle("Observatoire du temps")
        .onAppear(perform: load)
    }

    private var periodTitle: String {
        let r = range
        if scale == .day { return r.start.formatted(.dateTime.weekday(.wide).day().month(.wide).year()) }
        let last = r.end.addingTimeInterval(-86400)
        return "Du \(r.start.formatted(.dateTime.day().month())) au \(last.formatted(.dateTime.day().month().year()))"
    }

    private func format(_ k: ThemeKind, _ v: Double) -> String {
        switch k {
        case .sleep: return Fmt.hours(v)
        case .heart: return "\(Int(v.rounded())) bpm"
        case .breath: return String(format: "%.1f /min", v)
        case .effort: return "\(Int(v.rounded())) / 100"
        case .performance: return String(format: "%.1f cm", v)
        case .nutrition: return "\(Int(v.rounded())) g prot."
        default: return String(format: "%.0f", v)
        }
    }

    private func load() {
        var s: [ThemeKind: [String: Double]] = [:]
        for k in nectars + [.recovery] { s[k] = NectarSeries.daily(k, engine: engine, tests: tests, logs: logs) }
        series = s
    }
}

/// Brass rings around a floating globe of nectar; the rings turn as you travel in time
struct ArmillarySphere: View {
    let level: Double
    let angle: Double

    var body: some View {
        ZStack {
            // the nectar globe
            let mid = CelestialArt.color(ThemeKind.recovery.palette.mid)
            let hot = CelestialArt.color(ThemeKind.recovery.palette.hot)
            Circle()
                .fill(RadialGradient(colors: [hot.opacity(0.4 + 0.6 * level), mid.opacity(0.5 + 0.5 * level), Color.black.opacity(0.8)],
                                     center: UnitPoint(x: 0.38, y: 0.32), startRadius: 2, endRadius: 70))
                .frame(width: 110, height: 110)
                .shadow(color: mid.opacity(0.4 + 0.5 * level), radius: 24)
            ring(width: 230, height: 230, tilt: 0, spin: angle)
            ring(width: 230, height: 70, tilt: -20, spin: angle * 0.6)
            ring(width: 70, height: 230, tilt: 15, spin: -angle * 0.8)
            ring(width: 200, height: 120, tilt: 35, spin: angle * 0.4)
            Capsule().fill(Theme.goldGradient).frame(width: 3, height: 250)
        }
        .animation(.spring(response: 0.6, dampingFraction: 0.75), value: angle)
        .animation(.easeInOut(duration: 0.5), value: level)
    }

    private func ring(width: CGFloat, height: CGFloat, tilt: Double, spin: Double) -> some View {
        Ellipse()
            .stroke(LinearGradient(colors: [Theme.goldLight, Theme.gold, Theme.goldDeep, Theme.gold], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 3)
            .overlay(Ellipse().stroke(Color.black.opacity(0.4), lineWidth: 0.6).padding(2))
            .frame(width: width, height: height)
            .rotationEffect(.degrees(tilt + spin))
            .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
    }
}
