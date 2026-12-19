import SwiftUI
import Charts
import AudioToolbox

// MARK: - Charge detail ("Intelligence" page)

struct ChargeDetailView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore

    var body: some View {
        let c = engine.todayCharge
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 18) {
                    LiquidOrb(value: c?.score, color: c?.color ?? .gray, size: 120)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Charge").font(.subheadline).foregroundStyle(.secondary)
                        Text(c?.band ?? "Calibrage").font(.system(size: 28, weight: .light)).foregroundStyle(c?.color ?? .gray)
                        Text(c.map { "\($0.confidence.rawValue) · \($0.nightsInBaseline) nuits de référence" } ?? "Il faut 7 nuits avec VFC")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                if let f = engine.forecast {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Prévision pour demain matin", systemImage: "moon.stars").font(.system(size: 16, weight: .regular))
                        Text(String(format: "%.0f  ± %.0f", f.value, f.band)).font(.system(size: 34, weight: .light, design: .default))
                        Text(String(format: "Si tu dors environ %.1f h cette nuit (ton horaire de sommeil). Une estimation, pas une mesure.", engine.plannedSleepHours))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .tintCard(Theme.sleep)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Label("Comment c'est calculé", systemImage: "function").font(.system(size: 16, weight: .regular))
                    Text("La Charge compare ta nuit à ta normale personnelle (30 dernières nuits). Chaque facteur devient un écart-type (σ) : positif = mieux que d'habitude. La somme pondérée passe dans une courbe en S : 0 σ ≈ 58, +2 σ ≈ 95, −2 σ ≈ 15.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    let drivers = c?.drivers ?? []
                    if drivers.isEmpty {
                        WeightBar(label: "Variabilité cardiaque", weight: Intelligence.wHRV, z: nil, color: Theme.recovery)
                        WeightBar(label: "FC au repos", weight: Intelligence.wRHR, z: nil, color: Theme.heart)
                        WeightBar(label: "Qualité du sommeil", weight: Intelligence.wSleep, z: nil, color: Theme.sleep)
                        WeightBar(label: "Respiration", weight: Intelligence.wResp, z: nil, color: Theme.speed)
                        WeightBar(label: "Effort de la veille", weight: Intelligence.wBalance, z: nil, color: Theme.activity)
                    } else {
                        ForEach(drivers, id: \.name) { d in
                            WeightBar(label: d.name, weight: d.weight, z: d.z, color: Theme.recovery)
                        }
                    }
                    Text("Modèle inspiré de NOOP (application libre pour bracelets WHOOP), adapté à la H10. Approximation, pas un outil médical.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .tintCard(Theme.recovery)

                if let def = Metrics.catalog(engine: engine, tests: tests).first(where: { $0.id == "charge" }) {
                    NavigationLink { MetricDetailView(def: def) } label: {
                        Label("Historique de la Charge", systemImage: "chart.xyaxis.line").frame(maxWidth: .infinity, alignment: .leading).tintCard(Theme.recovery)
                    }
                    .buttonStyle(PressableStyle())
                }
                NavigationLink { CalendarHeatmapView() } label: {
                    Label("Calendrier de l'année", systemImage: "calendar").frame(maxWidth: .infinity, alignment: .leading).tintCard(Theme.recovery)
                }
                .buttonStyle(PressableStyle())
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Charge")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Effort detail

struct EffortDetailView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore

    var body: some View {
        let today = engine.todayLoad
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 18) {
                    LiquidOrb(value: today?.effort, color: Theme.speed, size: 120)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Effort du jour").font(.subheadline).foregroundStyle(.secondary)
                        Text(effortLabel(today?.effort)).font(.system(size: 28, weight: .light)).foregroundStyle(Theme.speed)
                        if let c = engine.todayCharge?.score {
                            Text("Effort conseillé avec ta Charge (\(Int(c))) : \(advisedEffort(c))").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if let z = today?.zoneMin {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Zones du jour").font(.system(size: 16, weight: .regular))
                        StatRow(label: "Brûle-graisses (40–59 %)", value: "\(z[0]) min")
                        StatRow(label: "Cardio (60–84 %)", value: "\(z[1]) min")
                        StatRow(label: "Pic (85 % et +)", value: "\(z[2]) min")
                    }
                    .tintCard(Theme.activity)
                }
                Text("L'Effort va de 0 à 100 sur une échelle logarithmique : chaque minute compte selon ta zone (50, 60, 70, 80, 90 % de ta réserve cardiaque, poids 1 à 5). Un 100 est extrêmement rare, comme un 21 de Strain WHOOP. Inspiré de NOOP.")
                    .font(.caption).foregroundStyle(.secondary)
                if let def = Metrics.catalog(engine: engine, tests: tests).first(where: { $0.id == "effort" }) {
                    NavigationLink { MetricDetailView(def: def) } label: {
                        Label("Historique de l'Effort", systemImage: "chart.bar").frame(maxWidth: .infinity, alignment: .leading).tintCard(Theme.speed)
                    }
                    .buttonStyle(PressableStyle())
                }
                NavigationLink { WorkoutsListView() } label: {
                    Label("Séances détectées", systemImage: "figure.run").frame(maxWidth: .infinity, alignment: .leading).tintCard(Theme.activity)
                }
                .buttonStyle(PressableStyle())
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Effort")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func effortLabel(_ e: Double?) -> String {
        guard let e = e else { return "--" }
        if e < 30 { return "Léger" }
        if e < 50 { return "Modéré" }
        if e < 70 { return "Élevé" }
        return "Très élevé"
    }

    private func advisedEffort(_ c: Double) -> String {
        if c >= 67 { return "élevé (55–75)" }
        if c >= 34 { return "modéré (35–55)" }
        return "léger (moins de 35)"
    }
}

// MARK: - Workouts

struct WorkoutsListView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var journal: JournalStore

    var body: some View {
        let all = engine.loads.flatMap { $0.workouts ?? [] }.sorted { $0.start > $1.start }
        List {
            if all.isEmpty {
                Text("Aucune séance détectée pour l'instant (au moins 10 min au-dessus de 40 % de ta réserve cardiaque).")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(all) { w in
                NavigationLink { WorkoutDetailView(workout: w) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text((journal.workoutTags[w.key] ?? "Séance") + " · " + w.startDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))
                            .font(.subheadline.weight(.medium))
                        Text("\(w.minutes) min · FC moy. \(Int(w.avgHr)) · \(Int(w.kcal)) kcal").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .luxScreen()
        .navigationTitle("Séances")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct WorkoutDetailView: View {
    let workout: Workout
    @EnvironmentObject var journal: JournalStore
    @State private var minutes: [MinuteRecord] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(workout.startDate.formatted(date: .complete, time: .shortened)).font(.subheadline).foregroundStyle(.secondary)
                Menu {
                    ForEach(JournalStore.sportTags, id: \.self) { s in
                        Button(s) { journal.tagWorkout(workout.key, sport: s) }
                    }
                    Button("Aucun", role: .destructive) { journal.tagWorkout(workout.key, sport: nil) }
                } label: {
                    Label(journal.workoutTags[workout.key] ?? "Choisir le type de séance", systemImage: "tag.fill")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Capsule().fill(Theme.activity.opacity(0.2)))
                }
                Chart(minutes.filter { $0.hr != nil }) { m in
                    LineMark(x: .value("Heure", m.date), y: .value("FC", m.hr ?? 0))
                        .foregroundStyle(Theme.heart)
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 200)
                .tintCard(Theme.heart)

                VStack(alignment: .leading, spacing: 8) {
                    StatRow(label: "Durée", value: "\(workout.minutes) min")
                    StatRow(label: "FC moyenne / max", value: "\(Int(workout.avgHr)) / \(Int(workout.maxHr)) bpm")
                    StatRow(label: "Énergie", value: "\(Int(workout.kcal)) kcal")
                    StatRow(label: "Minutes en zone active", value: "\(workout.azm)")
                    StatRow(label: "Effort de la séance", value: String(format: "%.0f / 100", Analysis.effort(fromTrimp: Double((workout.zones ?? []).enumerated().map { ($0.offset + 1) * $0.element }.reduce(0, +)))))
                }
                .tintCard(Theme.activity)

                if let z = workout.zones {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Temps par zone").font(.system(size: 16, weight: .regular))
                        ForEach(0..<5, id: \.self) { i in
                            HStack {
                                Text("Zone \(i + 1) (\(50 + i * 10) %)").font(.caption).frame(width: 110, alignment: .leading)
                                GeometryReader { geo in
                                    Capsule().fill(zoneColor(i))
                                        .frame(width: max(4, geo.size.width * CGFloat(z[i]) / CGFloat(max(z.max() ?? 1, 1))))
                                }
                                .frame(height: 10)
                                Text("\(z[i]) min").font(.caption.monospacedDigit()).frame(width: 50, alignment: .trailing)
                            }
                        }
                    }
                    .tintCard(Theme.activity)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Récupération cardiaque").font(.system(size: 16, weight: .regular))
                    StatRow(label: "Après 1 min", value: workout.hrr1.map { "−\(Int($0)) bpm" } ?? "--")
                    StatRow(label: "Après 2 min", value: workout.hrr2.map { "−\(Int($0)) bpm" } ?? "--")
                    StatRow(label: "Après 5 min", value: workout.hrr5.map { "−\(Int($0)) bpm" } ?? "--")
                    Text("Plus ton cœur redescend vite après l'effort, meilleure est ta forme cardio (plus de 20 bpm en 1 min = très bien).")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .tintCard(Theme.recovery)
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Séance")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            let from = Date(timeIntervalSince1970: workout.start - 300), to = Date(timeIntervalSince1970: workout.end + 600)
            DispatchQueue.global(qos: .userInitiated).async {
                let m = DataStore.shared.minutes(from: from, to: to)
                DispatchQueue.main.async { minutes = m }
            }
        }
    }

    private func zoneColor(_ i: Int) -> Color { [Color.gray, Theme.recovery, Theme.goldLight, Theme.caution, Theme.alert][i] }
}

// MARK: - Sleep debt + forecast cards, stress of the day

struct DebtForecastRow: View {
    @EnvironmentObject var engine: AnalysisEngine

    var body: some View {
        let debt = engine.sleepDebt
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Label("Dette de sommeil", systemImage: "bed.double").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Text(debt.debtMin < 1 ? "Aucune" : Fmt.hours(debt.debtMin / 60)).font(.title3.weight(.medium))
                Text("Besoin ce soir : \(Fmt.hours(debt.needTonightMin / 60))").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .tintCard(Theme.sleep)
            VStack(alignment: .leading, spacing: 4) {
                Label("Charge demain", systemImage: "sparkles").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                if let f = engine.forecast {
                    Text(String(format: "%.0f ± %.0f", f.value, f.band)).font(.title3.weight(.medium))
                    Text("si tu dors ~\(Fmt.hours(engine.plannedSleepHours))").font(.caption2).foregroundStyle(.secondary)
                } else {
                    Text("Calibrage").font(.title3.weight(.medium))
                    Text("5 nuits nécessaires").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .tintCard(Theme.recovery)
        }
    }
}

struct StressDayCard: View {
    @EnvironmentObject var engine: AnalysisEngine

    var body: some View {
        let d = engine.todayLoad
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Stress (indice de Baevsky)", systemImage: "waveform.path.ecg.rectangle").font(.system(size: 16, weight: .regular))
                Spacer()
                if let s = d?.stressDay {
                    Text(Stress.label(s)).font(.subheadline.weight(.medium)).foregroundStyle(Stress.color(s))
                }
            }
            if let h = d?.stressHourly, h.contains(where: { $0 >= 0 }) {
                Chart {
                    ForEach(0..<24, id: \.self) { i in
                        if h[i] >= 0 {
                            BarMark(x: .value("Heure", i), y: .value("Stress", min(h[i], 1000)))
                                .foregroundStyle(Stress.color(h[i]).gradient)
                                .cornerRadius(3)
                        }
                    }
                }
                .chartXScale(domain: 0...23)
                .chartXAxis { AxisMarks(values: [0, 6, 12, 18, 23]) { v in AxisValueLabel { Text("\(v.as(Int.self) ?? 0) h") } } }
                .frame(height: 110)
            } else {
                Text("Mesuré quand tu es immobile. Garde la ceinture la journée pour voir ta courbe de stress.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("Moins de 100 : calme · 100–300 : normal · 300–600 : tension · plus de 600 : stress élevé. Indicateur de bien-être, inspiré de NOOP.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .tintCard(Theme.decel)
    }
}

// MARK: - Journal (habits + mood)

struct JournalView: View {
    @EnvironmentObject var journal: JournalStore
    @State private var dayOffset = 0
    @State private var newTag = ""

    private var key: String { DayKey.key(Date().addingTimeInterval(Double(-dayOffset) * 86400)) }

    var body: some View {
        let day = journal.days[key] ?? JournalDay()
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Button { dayOffset += 1 } label: { Image(systemName: "chevron.left") }
                    Spacer()
                    Text(dayOffset == 0 ? "Aujourd'hui" : (dayOffset == 1 ? "Hier" : (DayKey.date(key).map { Fmt.day($0) } ?? key)))
                        .font(.system(size: 16, weight: .regular))
                    Spacer()
                    Button { dayOffset = max(0, dayOffset - 1) } label: { Image(systemName: "chevron.right") }.disabled(dayOffset == 0)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Humeur").font(.system(size: 16, weight: .regular))
                    HStack {
                        ForEach(1...5, id: \.self) { m in
                            Button {
                                journal.setMood(day.mood == m ? nil : m, day: key)
                            } label: {
                                Text(["😫", "🙁", "😐", "🙂", "🤩"][m - 1])
                                    .font(.system(size: 34))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(day.mood == m ? Theme.recovery.opacity(0.3) : Theme.card))
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                }

                tagSection("Habitudes", JournalStore.defaultTags + journal.customTags, day)
                tagSection("Séances", JournalStore.sportTags, day)

                HStack {
                    TextField("Nouvelle habitude à suivre…", text: $newTag)
                        .padding(10).background(SmokedGlass(radius: 12))
                    Button("Ajouter") { journal.addCustom(newTag); newTag = "" }.disabled(newTag.isEmpty)
                }

                Text("Coche ce que tu as fait chaque jour : après quelques semaines, l'onglet Analyses te dira ce qui fait vraiment monter ou baisser ta Charge, ta VFC et ton sommeil.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Journal")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tagSection(_ title: String, _ tags: [String], _ day: JournalDay) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 16, weight: .regular))
            FlowLayout(spacing: 8) {
                ForEach(tags, id: \.self) { t in
                    let on = day.tags.contains(t)
                    Button { journal.toggle(t, day: key) } label: {
                        Text(t).font(.subheadline)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Capsule().fill(on ? Theme.speed : Theme.card))
                            .foregroundStyle(on ? Color.white : Color.primary)
                    }
                    .buttonStyle(PressableStyle())
                    .sensoryFeedback(.selection, trigger: on)
                }
            }
        }
    }
}

/// Wrapping layout for chips
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > width && x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
        return CGSize(width: width, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX && x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}

// MARK: - Insights

struct InsightsView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var journal: JournalStore

    var body: some View {
        let effects = Intelligence.insights(journal: journal, charges: engine.charges, nights: engine.nights)
        let costs = Intelligence.activityCosts(journal: journal, charges: engine.charges)
        let moodPairs: [(Double, Double)] = journal.days.compactMap { k, d in
            guard let m = d.mood, let c = engine.charges[k]?.score else { return nil }
            return (Double(m), c)
        }
        let r = Intelligence.pearson(moodPairs)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Ce qui fait vraiment bouger ta récupération, calculé sur tes propres données (test de Welch : « significatif » = moins de 5 % de chances que ce soit le hasard, avec au moins 5 jours de chaque côté).")
                    .font(.subheadline).foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Tes habitudes").font(.title3.weight(.medium))
                    if effects.isEmpty {
                        Text("Remplis ton journal quelques semaines (onglet Journal) pour voir apparaître les effets.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(effects.prefix(12)) { e in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: e.delta >= 0 ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                                .foregroundStyle((e.delta >= 0) == (e.outcome != "FC au repos") ? Theme.recovery : Theme.caution)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(e.sentence).font(.subheadline)
                                Text(e.significant ? "Significatif" : (min(e.nWith, e.nWithout) < 5 ? "Pas encore assez de jours" : "Pas significatif"))
                                    .font(.caption.weight(.medium)).foregroundStyle(e.significant ? Theme.recovery : .secondary)
                            }
                        }
                        .padding(12)
                        .background(SmokedGlass(radius: 16))
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Coût de tes séances").font(.title3.weight(.medium))
                    if costs.isEmpty {
                        Text("Tague tes séances (Journal › Séances, ou sur chaque séance détectée). Après 3 séances d'un même type, tu verras combien elle coûte à ta Charge du lendemain.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(costs) { c in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.sport).font(.subheadline.weight(.medium))
                                Text("\(c.sessions) séances" + (c.daysToBaseline.map { " · retour à la normale en \($0) j" } ?? "")).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(String(format: "%@%.0f pts", c.cost > 0 ? "−" : "+", abs(c.cost)))
                                .font(.system(size: 16, weight: .regular)).foregroundStyle(c.cost > 0 ? Theme.caution : Theme.recovery)
                        }
                        .padding(12)
                        .background(SmokedGlass(radius: 16))
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Humeur et Charge").font(.title3.weight(.medium))
                    if let r = r {
                        Text(String(format: "Corrélation : %.2f", r)).font(.system(size: 16, weight: .regular))
                        Text(abs(r) < 0.2 ? "Pas de lien net entre ton humeur et ta Charge." : (r > 0 ? "Quand ta Charge est haute, ton humeur l'est souvent aussi." : "Lien inverse : à surveiller."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text("Note ton humeur au moins 5 jours dans le Journal.").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Text("Analyses inspirées de NOOP. Ce sont des corrélations sur tes données, pas des preuves de cause à effet.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Analyses")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Compare two metrics

struct CompareView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    @State private var a = "charge"
    @State private var b = "sleep"
    @State private var days = 90

    var body: some View {
        let catalog = Metrics.catalog(engine: engine, tests: tests)
        let da = catalog.first { $0.id == a }, db = catalog.first { $0.id == b }
        let start = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let pa = da?.points().filter { $0.date >= start } ?? []
        let pb = db?.points().filter { $0.date >= start } ?? []
        let cal = Calendar.current
        let pairs: [(Double, Double)] = pa.compactMap { p in pb.first { cal.isDate($0.date, inSameDayAs: p.date) }.map { (p.value, $0.value) } }
        let r = Intelligence.pearson(pairs)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    metricPicker($a, catalog, Theme.recovery)
                    Text("vs").foregroundStyle(.secondary)
                    metricPicker($b, catalog, Theme.power)
                }
                Picker("Période", selection: $days) {
                    Text("1 mois").tag(30); Text("3 mois").tag(90); Text("6 mois").tag(182); Text("1 an").tag(365)
                }
                .pickerStyle(.segmented)

                Chart {
                    ForEach(normalize(pa)) { p in
                        LineMark(x: .value("Date", p.date), y: .value("Valeur", p.value), series: .value("Métrique", da?.title ?? "A"))
                            .foregroundStyle(Theme.recovery)
                            .interpolationMethod(.monotone)
                    }
                    ForEach(normalize(pb)) { p in
                        LineMark(x: .value("Date", p.date), y: .value("Valeur", p.value), series: .value("Métrique", db?.title ?? "B"))
                            .foregroundStyle(Theme.power)
                            .interpolationMethod(.monotone)
                    }
                }
                .chartYAxis(.hidden)
                .frame(height: 240)
                .tintCard(.gray)

                if let r = r {
                    Text(String(format: "Corrélation : %.2f (%d jours en commun)", r, pairs.count)).font(.system(size: 16, weight: .regular))
                    Text(abs(r) < 0.2 ? "Pas de lien net." : (abs(r) < 0.5 ? "Lien modéré." : "Lien fort.") + (r > 0 ? " Elles montent et descendent ensemble." : " Quand l'une monte, l'autre baisse."))
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("Pas assez de jours en commun pour calculer un lien.").font(.subheadline).foregroundStyle(.secondary)
                }
                Text("Les deux courbes sont remises à la même échelle (0 = minimum, 1 = maximum de la période) pour comparer leurs variations.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Comparer")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func metricPicker(_ sel: Binding<String>, _ catalog: [MetricDef], _ color: Color) -> some View {
        Menu {
            ForEach(catalog) { d in Button(d.title) { sel.wrappedValue = d.id } }
        } label: {
            Text(catalog.first { $0.id == sel.wrappedValue }?.title ?? "Choisir")
                .font(.subheadline.weight(.medium)).lineLimit(1)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Capsule().fill(color.opacity(0.2)))
                .foregroundStyle(color)
        }
    }

    private func normalize(_ p: [ValuePoint]) -> [ValuePoint] {
        guard let lo = p.map({ $0.value }).min(), let hi = p.map({ $0.value }).max(), hi > lo else { return p.map { ValuePoint(date: $0.date, value: 0.5) } }
        return p.map { ValuePoint(date: $0.date, value: ($0.value - lo) / (hi - lo)) }
    }
}

// MARK: - Year calendar of Charge

struct CalendarHeatmapView: View {
    @EnvironmentObject var engine: AnalysisEngine

    var body: some View {
        let cal = Calendar(identifier: .iso8601)
        let today = cal.startOfDay(for: Date())
        let start = cal.dateInterval(of: .weekOfYear, for: today.addingTimeInterval(-364 * 86400))?.start ?? today
        let weeks = Int(ceil(today.timeIntervalSince(start) / (7 * 86400))) + 1
        let charges = engine.charges
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Ta Charge chaque jour sur un an : vert ≥ 67, jaune 34–66, rouge < 34.")
                    .font(.subheadline).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 3) {
                        ForEach(0..<weeks, id: \.self) { w in
                            VStack(spacing: 3) {
                                ForEach(0..<7, id: \.self) { d in
                                    let date = start.addingTimeInterval(Double(w * 7 + d) * 86400 + 3600)
                                    let c = charges[DayKey.key(date)]
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(date > Date() ? Color.clear : (c?.score == nil ? Theme.card : c!.color))
                                        .frame(width: 14, height: 14)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .defaultScrollAnchor(.trailing)
                let scored = charges.values.compactMap { $0.score }
                if !scored.isEmpty {
                    let green = scored.filter { $0 >= 67 }.count, red = scored.filter { $0 < 34 }.count
                    StatRow(label: "Jours verts", value: "\(green)")
                    StatRow(label: "Jours jaunes", value: "\(scored.count - green - red)")
                    StatRow(label: "Jours rouges", value: "\(red)")
                }
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Calendrier")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Interval timer (haptics + sound)

struct IntervalsView: View {
    @EnvironmentObject var polar: PolarService
    @State private var work = 20
    @State private var rest = 40
    @State private var rounds = 8
    @State private var running = false
    @State private var round = 1
    @State private var inWork = true
    @State private var phaseStart = Date()
    @State private var now = Date()
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    private var phaseLen: Double { Double(inWork ? work : rest) }
    private var remaining: Double { max(0, phaseLen - now.timeIntervalSince(phaseStart)) }

    var body: some View {
        VStack(spacing: 20) {
            if running {
                Text("Série \(round) / \(rounds)").font(.system(size: 16, weight: .regular)).foregroundStyle(.secondary)
                Text(inWork ? "EFFORT" : "RÉCUP").font(.system(size: 44, weight: .light, design: .default))
                    .foregroundStyle(inWork ? Theme.heart : Theme.recovery)
                Text("\(Int(ceil(remaining)))")
                    .font(.system(size: 120, weight: .light, design: .default))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                HStack { BeatingHeart(bpm: polar.currentHR); Text(polar.currentHR.map { "\($0) bpm" } ?? "--").font(.title3.weight(.medium)) }
                Button("Arrêter") { running = false }.buttonStyle(ChromeButtonStyle()).controlSize(.large)
            } else {
                HStack(spacing: 4) {
                    RotaryKnob(value: $work.asDouble, range: 5...300, step: 5, label: "Effort", unit: "s", size: 78)
                    RotaryKnob(value: $rest.asDouble, range: 5...600, step: 5, label: "Récup", unit: "s", size: 78)
                    RotaryKnob(value: $rounds.asDouble, range: 1...50, step: 1, label: "Séries", size: 78)
                }
                HStack {
                    preset("Pliométrie", 10, 50, 10)
                    preset("Sprints", 8, 112, 6)
                    preset("HIIT", 30, 30, 10)
                }
                Button {
                    round = 1; inWork = true; phaseStart = Date(); now = phaseStart; running = true
                    buzz(3)
                } label: {
                    Label("Démarrer", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(GoldButtonStyle()).controlSize(.large)
                Text("Le téléphone vibre et sonne à chaque changement : 3 vibrations pour l'effort, 1 pour la récup, décompte 3-2-1. Idée reprise de NOOP.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding()
        .luxScreen()
        .navigationTitle("Intervalles")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(timer) { t in
            guard running else { return }
            let before = Int(ceil(remaining))
            now = t
            let after = Int(ceil(remaining))
            if after != before && after <= 3 && after > 0 { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            if remaining <= 0 {
                if inWork {
                    if round >= rounds { running = false; UINotificationFeedbackGenerator().notificationOccurred(.success); return }
                    inWork = false; buzz(1)
                } else {
                    round += 1; inWork = true; buzz(3)
                }
                phaseStart = t
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func preset(_ name: String, _ w: Int, _ r: Int, _ n: Int) -> some View {
        Button(name) { work = w; rest = r; rounds = n }.buttonStyle(ChromeButtonStyle()).font(.caption)
    }

    private func buzz(_ n: Int) {
        for i in 0..<n {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.25) {
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                AudioFeedback.beep()
            }
        }
    }
}

enum AudioFeedback {
    static func beep() { AudioServicesPlaySystemSound(1057) }
}

// MARK: - "More" hub

struct MoreSection: View {
    @State private var showReport = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Explorer").font(.title3.weight(.medium))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                link("Journal", "book.fill", Theme.speed) { JournalView() }
                link("Analyses", "lightbulb.fill", Theme.jump) { InsightsView() }
                link("Comparer", "chart.line.uptrend.xyaxis", Theme.power) { CompareView() }
                link("Calendrier", "calendar", Theme.recovery) { CalendarHeatmapView() }
                link("Séances", "figure.run", Theme.activity) { WorkoutsListView() }
                link("Intervalles", "timer", Theme.heart) { IntervalsView() }
            }
            Button { showReport = true } label: {
                Label("Rapport PDF à partager", systemImage: "doc.richtext").font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity).padding(14)
                    .background(SmokedGlass(radius: 18))
            }
            .buttonStyle(PressableStyle())
        }
        .sheet(isPresented: $showReport) { ReportSheet() }
    }

    private func link<D: View>(_ title: String, _ icon: String, _ color: Color, @ViewBuilder _ dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(color)
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(SmokedGlass(radius: 18))
        }
        .buttonStyle(PressableStyle())
    }
}
