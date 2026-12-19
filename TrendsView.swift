import SwiftUI
import Charts

/// Detail page of one metric, Google Health style: J / S / M / 3M / 6M / A, arrows to go back in time,
/// big average, goal line, interactive chart, breakdown list and explanation.
struct MetricDetailView: View {
    let def: MetricDef
    @State private var period: ChartPeriod = .week
    @State private var offset = 0
    @State private var selected: Date?
    @State private var intraday: [ValuePoint] = []
    @State private var showLog = false
    // computed once per period change, not at every image (the chart is redrawn while the finger moves)
    @State private var rawCache: [ValuePoint] = []
    @State private var chartCache: [ValuePoint] = []

    private var range: (start: Date, end: Date) { period.range(offset: offset) }
    private var raw: [ValuePoint] { rawCache }
    private var chartPoints: [ValuePoint] { chartCache }

    private func recompute() {
        let r = def.inRange(range)
        rawCache = r
        let pts: [ValuePoint] = (period == .day && def.intraday != nil) ? intraday : def.grouped(r, by: period.chartGroup)
        chartCache = ValuePoint.thinned(pts, max: 240)
    }
    private var useBars: Bool { def.style == .bar && !(period == .day && def.id != "steps") }

    private var selectedPoint: ValuePoint? {
        guard let s = selected, !chartPoints.isEmpty else { return nil }
        return chartPoints.min { abs($0.date.timeIntervalSince(s)) < abs($1.date.timeIntervalSince(s)) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Picker("Période", selection: $period) {
                    ForEach(ChartPeriod.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .sensoryFeedback(.selection, trigger: period)

                HStack {
                    Text(period.label(offset: offset)).font(.subheadline.weight(.medium))
                    Spacer()
                    navButton("chevron.left") { offset += 1 }
                    navButton("chevron.right") { offset = max(0, offset - 1) }.disabled(offset == 0)
                    navButton("arrow.uturn.backward") { offset = 0 }.disabled(offset == 0)
                }

                header

                chart
                    .frame(height: 240)
                    .padding(.vertical, 4)

                if def.id == "sleep" || def.id == "sleepScore" || def.id == "deep" || def.id == "rem" {
                    NavigationLink { NightView() } label: {
                        Label("Phases et détail de chaque nuit", systemImage: "moon.stars.fill")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .tintCard(Theme.sleep)
                    }
                    .buttonStyle(PressableStyle())
                }
                if def.area == .respiration {
                    NavigationLink { RespirationView() } label: {
                        Label("Étude de ta respiration", systemImage: "wind")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .tintCard(Theme.speed)
                    }
                    .buttonStyle(PressableStyle())
                }

                breakdown

                VStack(alignment: .leading, spacing: 6) {
                    Text("À propos : \(def.title.lowercased())").font(.system(size: 16, weight: .regular))
                    Text(def.explanation).font(.subheadline).foregroundStyle(.secondary)
                    if def.area == .sleep || def.area == .respiration || def.area == .vitals || def.area == .heart {
                        Label("Fonction de bien-être et de sport, pas destinée à diagnostiquer ou traiter une maladie.", systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.secondary).padding(.top, 4)
                    }
                }
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle(def.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if def.log != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showLog = true } label: { Image(systemName: "plus") }
                }
            }
        }
        .sheet(isPresented: $showLog) {
            if let t = def.log { LogFormView(type: t) }
        }
        .onAppear { recompute(); loadIntraday() }
        .onChange(of: period) { _, _ in offset = 0; selected = nil; recompute(); loadIntraday() }
        .onChange(of: offset) { _, _ in selected = nil; recompute(); loadIntraday() }
        .onChange(of: intraday) { _, _ in recompute() }
        .onChange(of: showLog) { _, open in if !open { recompute() } }
    }

    private func navButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.subheadline.weight(.medium))
                .frame(width: 34, height: 34)
                .background(RecessedWell(shape: Circle()))
        }
        .buttonStyle(PressableStyle())
    }

    private func loadIntraday() {
        guard period == .day, let f = def.intraday else { intraday = []; return }
        let day = range.start
        DataStore.shared.flush()
        DispatchQueue.global(qos: .userInitiated).async {
            let pts = f(day)
            DispatchQueue.main.async { intraday = pts }
        }
    }

    // MARK: Header

    private var header: some View {
        let shownValue: Double? = selectedPoint?.value ?? (period == .day && def.intraday == nil ? raw.last?.value : def.summary(raw))
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(shownValue.map { def.format($0) } ?? "Aucune donnée")
                    .font(.system(size: shownValue == nil ? 34 : 50, weight: .light, design: .default))
                    .contentTransition(.numericText())
                if shownValue != nil {
                    Text(def.unit + (selectedPoint == nil && period != .day ? " (\(def.summaryLabel))" : ""))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .animation(.snappy, value: shownValue)
            Text(headerSentence).font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var headerSentence: String {
        if let s = selectedPoint {
            return period == .day ? Fmt.time(s.date) : Fmt.day(s.date)
        }
        if raw.isEmpty { return "Pas de mesure sur cette période." }
        if let g = def.goal, period != .day {
            let hit = raw.filter { def.higherIsBetter ? $0.value >= g : $0.value <= g }.count
            return "Objectif atteint \(hit) jour\(hit > 1 ? "s" : "") sur \(raw.count)."
        }
        if def.aggregation == .sum, period != .day {
            return "Total : \(def.format(raw.map { $0.value }.reduce(0, +))) \(def.unit)"
        }
        if let t = Metrics.weeklyTrend(raw), period != .day, raw.count >= 3 {
            let better = (t > 0) == def.higherIsBetter
            return (t >= 0 ? "En hausse : +" : "En baisse : ") + String(format: "%.\(max(def.digits, 1))f", t) + " \(def.unit) par semaine" + (abs(t) > 0.0001 ? (better ? " 👍" : "") : "")
        }
        return "\(raw.count) mesure\(raw.count > 1 ? "s" : "")"
    }

    // MARK: Chart

    @ViewBuilder
    private var chart: some View {
        let pts = chartPoints
        if pts.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: def.icon).font(.largeTitle).foregroundStyle(def.color.opacity(0.5))
                Text("Pas de données").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SmokedGlass(radius: 20))
        } else {
            Chart {
                if let g = def.goal, period != .day {
                    RuleMark(y: .value("Objectif", g))
                        .foregroundStyle(def.color.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .annotation(position: .top, alignment: .trailing) {
                            Text("objectif").font(.caption2).foregroundStyle(.secondary)
                        }
                }
                ForEach(pts) { p in
                    if useBars {
                        BarMark(x: .value("Date", p.date, unit: barUnit), y: .value(def.title, p.value))
                            .foregroundStyle(barColor(p).gradient)
                            .cornerRadius(5)
                    } else if def.style == .point || def.sparse {
                        LineMark(x: .value("Date", p.date), y: .value(def.title, p.value))
                            .foregroundStyle(def.color.opacity(0.5))
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Date", p.date), y: .value(def.title, p.value))
                            .foregroundStyle(def.color)
                            .symbolSize(50)
                    } else {
                        AreaMark(x: .value("Date", p.date), y: .value(def.title, p.value))
                            .foregroundStyle(LinearGradient(colors: [def.color.opacity(0.35), def.color.opacity(0.02)],
                                                            startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.monotone)
                        LineMark(x: .value("Date", p.date), y: .value(def.title, p.value))
                            .foregroundStyle(def.color)
                            .lineStyle(StrokeStyle(lineWidth: period == .day ? 1.5 : 3, lineCap: .round))
                            .interpolationMethod(.monotone)
                    }
                }
                if let s = selectedPoint {
                    RuleMark(x: .value("Sélection", s.date))
                        .foregroundStyle(Color.primary.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .chartYScale(domain: .automatic(includesZero: useBars))
            .chartXScale(domain: range.start...range.end)
            .chartXSelection(value: $selected)
            .sensoryFeedback(.selection, trigger: selectedPoint?.date)
        }
    }

    private var barUnit: Calendar.Component {
        if period == .day { return .hour }
        return period.chartGroup ?? .day
    }

    private func barColor(_ p: ValuePoint) -> Color {
        guard let g = def.goal, period != .day else { return def.color }
        let ok = def.higherIsBetter ? p.value >= g : p.value <= g
        return ok ? def.color : def.color.opacity(0.45)
    }

    // MARK: Breakdown list

    private var breakdown: some View {
        let cal = Calendar.current
        var groups: [Date: [Double]] = [:]
        for p in raw {
            let k = cal.dateInterval(of: period.listGroup, for: p.date)?.start ?? p.date
            groups[k, default: []].append(p.value)
        }
        let keys = groups.keys.sorted(by: >)
        return VStack(alignment: .leading, spacing: 8) {
            if !keys.isEmpty && period != .day {
                HStack {
                    Text(period.label(offset: offset)).font(.system(size: 16, weight: .regular))
                    Spacer()
                    Text(def.aggregation == .sum ? "Total" : (def.aggregation == .mean ? "Moyenne" : def.summaryLabel.capitalized))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(keys, id: \.self) { k in
                    let v = Metrics.aggregate(groups[k] ?? [], def.aggregation)
                    HStack {
                        Text(rowLabel(k)).font(.subheadline)
                        Spacer()
                        Text("\(def.format(v)) \(def.unit)").font(.subheadline.weight(.medium))
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(SmokedGlass(radius: 14))
                }
            }
        }
    }

    private func rowLabel(_ d: Date) -> String {
        let cal = Calendar.current
        switch period.listGroup {
        case .day:
            if cal.isDateInToday(d) { return "Aujourd'hui" }
            if cal.isDateInYesterday(d) { return "Hier" }
            return d.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
        case .month:
            return d.formatted(.dateTime.month(.wide).year())
        default:
            if let i = cal.dateInterval(of: .weekOfYear, for: d) {
                if i.contains(Date()) { return "Cette semaine" }
                return i.start.formatted(.dateTime.day().month(.abbreviated)) + " – " + i.end.addingTimeInterval(-1).formatted(.dateTime.day().month(.abbreviated))
            }
            return Fmt.day(d)
        }
    }
}

/// Compact tile (standard view) used on the Today screen
struct MetricTile: View {
    let def: MetricDef
    var expanded = false

    var body: some View {
        let last = def.latest
        let today = last.map { Calendar.current.isDateInToday($0.date) } ?? false
        let hasData = last != nil
        VStack(alignment: .leading, spacing: expanded ? 8 : 4) {
            HStack(spacing: 6) {
                Image(systemName: def.icon).font(.caption.weight(.medium)).foregroundStyle(hasData ? def.color : .secondary)
                Text(def.title).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
            }
            if let l = last {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(def.format(l.value))
                        .font(.system(size: expanded ? 30 : 22, weight: .light, design: .default))
                        .contentTransition(.numericText())
                    Text(def.unit).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                if !today {
                    Text(Fmt.day(l.date)).font(.caption2).foregroundStyle(.secondary)
                }
            } else {
                Text("Aucune donnée").font(.system(size: expanded ? 22 : 17, weight: .semibold, design: .default))
                    .foregroundStyle(.secondary)
            }
            if expanded {
                WeekBars(def: def).frame(height: 44)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: expanded ? 150 : 76, alignment: .topLeading)
        .background(SmokedGlass(radius: 20))
    }
}

/// Last 7 days, one bar or dot per day (like the expanded cards of Google Health)
struct WeekBars: View {
    let def: MetricDef

    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let days = (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
        let pts = def.points()
        let values: [Double?] = days.map { d in pts.last(where: { cal.isDate($0.date, inSameDayAs: d) })?.value }
        let maxV = max(values.compactMap { $0 }.max() ?? 1, def.goal ?? 0, 0.0001)
        VStack(spacing: 3) {
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<7, id: \.self) { i in
                    let v = values[i]
                    RoundedRectangle(cornerRadius: 3)
                        .fill(v == nil ? Color.secondary.opacity(0.18) : def.color)
                        .frame(height: v.map { max(3, CGFloat($0 / maxV) * 30) } ?? 3)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 30, alignment: .bottom)
            HStack(spacing: 5) {
                ForEach(0..<7, id: \.self) { i in
                    Text(days[i].formatted(.dateTime.weekday(.narrow)))
                        .font(.system(size: 9, weight: cal.isDateInToday(days[i]) ? .bold : .regular))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}
