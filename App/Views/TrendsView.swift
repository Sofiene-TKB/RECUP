import SwiftUI
import Charts

/// Interactive chart of one metric with 7 d / 1 m / 3 m / 6 m / 1 y periods
struct MetricDetailView: View {
    let def: MetricDef
    @State private var period: ChartPeriod = .month
    @State private var selected: Date?

    private var pts: [ValuePoint] { def.series(period) }

    private var selectedPoint: ValuePoint? {
        guard let s = selected, !pts.isEmpty else { return nil }
        return pts.min { abs($0.date.timeIntervalSince(s)) < abs($1.date.timeIntervalSince(s)) }
    }

    private var useBars: Bool { def.aggregation == .sum && !def.sparse }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header

                Picker("Période", selection: $period) {
                    ForEach(ChartPeriod.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .sensoryFeedback(.selection, trigger: period)

                chart
                    .frame(height: 260)
                    .tintCard(def.color)

                stats

                VStack(alignment: .leading, spacing: 6) {
                    Label("Comprendre", systemImage: "info.circle").font(.headline)
                    Text(def.explanation).font(.subheadline).foregroundStyle(.secondary)
                }
                .tintCard(def.color)
            }
            .padding()
        }
        .navigationTitle(def.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: def.icon).foregroundStyle(def.color).font(.title2)
            if let p = selectedPoint {
                Text(def.format(p.value))
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                Text(def.unit).foregroundStyle(.secondary)
                Spacer()
                Text(Fmt.day(p.date)).font(.subheadline).foregroundStyle(.secondary)
            } else if let v = def.summary(period) {
                Text(def.format(v))
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                Text(def.unit).foregroundStyle(.secondary)
                Spacer()
                Text(summaryLabel).font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text("--").font(.system(size: 46, weight: .bold, design: .rounded))
                Spacer()
            }
        }
        .animation(.snappy, value: selectedPoint?.value)
        .animation(.snappy, value: period)
    }

    private var summaryLabel: String {
        switch def.aggregation {
        case .mean: return "moyenne"
        case .sum: return "total"
        case .max: return "meilleur"
        case .min: return "meilleur"
        }
    }

    @ViewBuilder
    private var chart: some View {
        if pts.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "chart.xyaxis.line").font(.largeTitle).foregroundStyle(def.color.opacity(0.6))
                Text("Pas encore de données sur cette période").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Chart {
                ForEach(pts) { p in
                    if useBars {
                        BarMark(x: .value("Date", p.date, unit: period.groupsByWeek ? .weekOfYear : .day),
                                y: .value(def.title, p.value))
                            .foregroundStyle(def.color.gradient)
                            .cornerRadius(4)
                    } else {
                        AreaMark(x: .value("Date", p.date), y: .value(def.title, p.value))
                            .foregroundStyle(LinearGradient(colors: [def.color.opacity(0.35), def.color.opacity(0.0)],
                                                            startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.catmullRom)
                        LineMark(x: .value("Date", p.date), y: .value(def.title, p.value))
                            .foregroundStyle(def.color)
                            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                            .interpolationMethod(.catmullRom)
                        if def.sparse || pts.count <= 31 {
                            PointMark(x: .value("Date", p.date), y: .value(def.title, p.value))
                                .foregroundStyle(def.color)
                                .symbolSize(30)
                        }
                    }
                }
                if let s = selectedPoint {
                    RuleMark(x: .value("Sélection", s.date))
                        .foregroundStyle(Color.primary.opacity(0.3))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    PointMark(x: .value("Date", s.date), y: .value(def.title, s.value))
                        .foregroundStyle(Color.white)
                        .symbolSize(90)
                }
            }
            .chartYScale(domain: .automatic(includesZero: useBars))
            .chartXSelection(value: $selected)
            .sensoryFeedback(.selection, trigger: selectedPoint?.date)
        }
    }

    private var stats: some View {
        let values = def.points().filter { $0.date >= period.start }.map { $0.value }
        let trend = Metrics.weeklyTrend(def.points().filter { $0.date >= period.start })
        return HStack(spacing: 10) {
            statBox("Moyenne", values.isEmpty ? "--" : def.format(Metrics.aggregate(values, .mean)))
            statBox("Min", values.min().map { def.format($0) } ?? "--")
            statBox("Max", values.max().map { def.format($0) } ?? "--")
            statBox("Tendance", trend.map { trendText($0) } ?? "--", color: trend.map { trendColor($0) })
        }
    }

    private func trendText(_ t: Double) -> String {
        (t >= 0 ? "↗︎ +" : "↘︎ ") + String(format: "%.\(def.digits == 0 ? 1 : def.digits)f", t) + "/sem"
    }

    private func trendColor(_ t: Double) -> Color {
        if abs(t) < 0.0001 { return .secondary }
        return (t > 0) == def.higherIsBetter ? .green : .orange
    }

    private func statBox(_ title: String, _ value: String, color: Color? = nil) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.footnote.bold()).foregroundStyle(color ?? .primary).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
    }
}

/// Tile with latest value and sparkline, used on Today and Trends screens
struct MetricTile: View {
    let def: MetricDef

    var body: some View {
        let recent = def.series(.month)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: def.icon).foregroundStyle(def.color)
                Text(def.title).font(.caption.bold()).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(def.latest.map { def.format($0.value) } ?? "--")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                Text(def.unit).font(.caption2).foregroundStyle(.secondary)
            }
            Sparkline(points: recent, color: def.color)
                .frame(height: 26)
                .opacity(recent.count >= 2 ? 1 : 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Theme.card)
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.gradient(def.color)))
        )
    }
}

struct TrendsView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore

    private let groups: [(String, [String])] = [
        ("Récupération", ["readiness", "hrv", "rhr"]),
        ("Sommeil & activité", ["sleep", "load", "active", "episodes"]),
        ("Cardio", ["vo2rest", "cooper", "ruffier"]),
        ("Détente & explosivité", ["cmj", "sj", "approach", "rsi", "pmax", "fvratio"]),
        ("Vitesse & décélération", ["t30", "vmax", "decel", "conversion"]),
    ]

    var body: some View {
        let catalog = Metrics.catalog(engine: engine, tests: tests)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ForEach(groups, id: \.0) { group in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(group.0).font(.title3.bold())
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                                ForEach(group.1, id: \.self) { id in
                                    if let def = catalog.first(where: { $0.id == id }) {
                                        NavigationLink { MetricDetailView(def: def) } label: { MetricTile(def: def) }
                                            .buttonStyle(PressableStyle())
                                    }
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Tendances")
        }
    }
}
