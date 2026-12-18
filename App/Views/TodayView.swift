import SwiftUI

/// Selected tiles on the Today screen (editable, like "Edit focus")
enum TodayLayout {
    static let defaults = ["steps", "readiness", "sleep", "kcal", "azm", "hr", "hourly", "exercise", "hrv", "respNight", "stress", "mood"]

    static var tiles: [String] {
        get {
            let s = UserDefaults.standard.string(forKey: "todayTiles") ?? ""
            return s.isEmpty ? defaults : s.split(separator: ",").map(String.init)
        }
        set { UserDefaults.standard.set(newValue.joined(separator: ","), forKey: "todayTiles") }
    }
}

struct TopBar: View {
    @EnvironmentObject var polar: PolarService
    @Binding var showSettings: Bool
    @Binding var showBelt: Bool

    var body: some View {
        HStack {
            Button { showBelt = true } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "heart.text.square")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 42, height: 42)
                        .background(MachinedDisc().shadow(color: .black.opacity(0.6), radius: 5, y: 3))
                        .overlay(Circle().stroke(LinearGradient(colors: [.white, Theme.chromeDark], startPoint: .top, endPoint: .bottom), lineWidth: 0.6))
                    Circle().fill(polar.quality.color).frame(width: 11, height: 11)
                        .overlay(Circle().stroke(Theme.obsidian, lineWidth: 2))
                }
            }
            .buttonStyle(PressableStyle())
            Spacer()
            Text("RÉCUP").font(.system(size: 13, weight: .medium)).tracking(7).foregroundStyle(Theme.goldGradient)
            Spacer()
            Button { showSettings = true } label: {
                Image(systemName: "person.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 42, height: 42)
                    .background(MachinedDisc().shadow(color: .black.opacity(0.6), radius: 5, y: 3))
                    .overlay(Circle().stroke(LinearGradient(colors: [.white, Theme.chromeDark], startPoint: .top, endPoint: .bottom), lineWidth: 0.6))
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal)
    }
}

struct TodayView: View {
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    @EnvironmentObject var pedo: PedometerStore
    @EnvironmentObject var timeline: TimelineStore

    @AppStorage("todayExpanded") private var expanded = false
    @AppStorage("todayTiles") private var tilesRaw = ""
    @State private var showSettings = false
    @State private var showBelt = false
    @State private var showEdit = false
    @State private var showLog = false
    @State private var showStart = false
    @State private var showData = false

    var body: some View {
        let catalog = Metrics.catalog(engine: engine, tests: tests, logs: logs, pedo: pedo)
        let ids = tilesRaw.isEmpty ? TodayLayout.defaults : tilesRaw.split(separator: ",").map(String.init)
        let defs = ids.compactMap { id in catalog.first { $0.id == id } }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TopBar(showSettings: $showSettings, showBelt: $showBelt)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Aujourd'hui").font(.system(size: 34, weight: .thin)).foregroundStyle(.white)
                        Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized)
                            .font(.subheadline).foregroundStyle(.white.opacity(0.8))
                    }
                    .padding(.horizontal)

                    OrbsCard().floating(1.3).padding(.horizontal)
                    AimCard().floating(0.8).padding(.horizontal)

                    if let exp = Provisioning.expiration, exp.timeIntervalSinceNow < 3 * 86400 {
                        ExpiryBanner(date: exp).padding(.horizontal)
                    }

                    DayReadCard().padding(.horizontal)
                    BeltPill().padding(.horizontal)
                    DebtForecastRow().padding(.horizontal)

                    HStack {
                        Text("Tes tuiles").font(.system(size: 22, weight: .light))
                        Spacer()
                        Button { showEdit = true } label: {
                            Label("Modifier", systemImage: "pencil").font(.subheadline.weight(.medium))
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(RecessedWell(shape: Capsule()))
                        }
                        .buttonStyle(PressableStyle())
                    }
                    .padding(.horizontal)

                    // Ring + first tiles
                    HStack(alignment: .top, spacing: 12) {
                        NavigationLink {
                            if let d = catalog.first(where: { $0.id == "load" }) { MetricDetailView(def: d) }
                        } label: { CardioRing() }
                        .buttonStyle(PressableStyle())
                        VStack(spacing: 10) {
                            ForEach(defs.prefix(3)) { d in tileLink(d, compact: true) }
                        }
                    }
                    .padding(.horizontal)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(defs.dropFirst(3)) { d in tileLink(d, compact: false) }
                    }
                    .padding(.horizontal)

                    HStack(spacing: 10) {
                        actionButton("Saisir", "plus") { showLog = true }
                        actionButton("Démarrer", "figure.run") { showStart = true }
                        actionButton("Données", "magnifyingglass") { showData = true }
                    }
                    .padding(.horizontal)

                    StressDayCard().padding(.horizontal)
                    CoachTeaser().padding(.horizontal)
                    ResilienceCard().padding(.horizontal)
                    MoreSection().padding(.horizontal)

                    TimelineSection(key: DayKey.key(Date())).padding(.horizontal)

                    Text("Indicateurs de bien-être et de sport, pas un outil médical.")
                        .font(.caption2).foregroundStyle(.secondary).padding(.horizontal)
                }
                .padding(.vertical)
            }
            .refreshable {
                engine.refresh()
                pedo.refresh()
            }
            .background(ObsidianBackground())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showBelt) { NavigationStack { BeltSheet() } .presentationDetents([.medium, .large]) }
            .sheet(isPresented: $showEdit) { EditTilesView(catalog: catalog) }
            .sheet(isPresented: $showLog) { LogPickerView() }
            .sheet(isPresented: $showStart) { StartSheet() }
            .sheet(isPresented: $showData) { DataSearchView(catalog: catalog) }
        }
    }

    private func tileLink(_ d: MetricDef, compact: Bool) -> some View {
        NavigationLink { MetricDetailView(def: d) } label: {
            MetricTile(def: d, expanded: expanded && !compact)
        }
        .buttonStyle(PressableStyle())
    }

    private func actionButton(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
        .buttonStyle(ChromeButtonStyle())
    }
}

/// Weekly cardio load ring (calibrating for the first 7 days)
struct CardioRing: View {
    @EnvironmentObject var engine: AnalysisEngine

    var body: some View {
        let wc = engine.weeklyCardio
        ZStack {
            BigRing(value: min(wc.pct, 1), color: Theme.activity, label: "\(Int((wc.pct * 100).rounded())) %", size: 160)
            CurvedLabel(text: "Cardio hebdo", radius: 64, startAngle: -150)
            if wc.calibrating {
                Text("Calibrage – \(wc.daysLeft) j")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .offset(y: 34)
            } else {
                Text("\(Int(wc.earned)) / \(Int(wc.target))")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .offset(y: 34)
            }
        }
        .frame(width: 170, height: 170)
        .background(RecessedWell(shape: Circle()))
    }
}

/// Text written along a circle (like "Weekly cardio" on Google Health)
struct CurvedLabel: View {
    let text: String
    let radius: CGFloat
    let startAngle: Double

    var body: some View {
        let chars = Array(text)
        ZStack {
            ForEach(Array(chars.enumerated()), id: \.offset) { i, c in
                Text(String(c))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .offset(y: -radius)
                    .rotationEffect(.degrees(startAngle + Double(i) * 7.5 + 90))
            }
        }
    }
}

struct ActionChip: View {
    let title: String
    let icon: String
    var body: some View {
        Label(title, systemImage: icon).font(.subheadline)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(RecessedWell(shape: Capsule()))
    }
}

struct ExpiryBanner: View {
    let date: Date
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.caution)
            Text("La signature expire le \(date.formatted(date: .abbreviated, time: .shortened)). Réinstalle Récup avec iloader.")
                .font(.footnote)
        }
        .tintCard(Theme.caution)
    }
}

/// Live belt status: heart, signal, battery, pause
struct BeltPill: View {
    @EnvironmentObject var polar: PolarService
    @AppStorage("pausedUntil") private var pausedUntil: Double = 0

    var body: some View {
        let q = polar.quality
        HStack(spacing: 12) {
            BeatingHeart(bpm: polar.currentHR).font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(polar.currentHR.map { "\($0)" } ?? "--")
                        .font(.system(size: 28, weight: .light, design: .default))
                        .contentTransition(.numericText())
                        .animation(.snappy, value: polar.currentHR)
                    Text("bpm").font(.caption).foregroundStyle(.secondary)
                    if let r = polar.lastMinute?.rmssd {
                        Text("· VFC \(Int(r)) ms").font(.caption).foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 6) {
                    Circle().fill(q.color).frame(width: 8, height: 8)
                    Text(q.text).font(.caption).foregroundStyle(.secondary)
                    if let b = polar.battery {
                        Text("· \(b) %").font(.caption).foregroundStyle(b > 20 ? Color.secondary : Theme.caution)
                    }
                }
            }
            Spacer()
            if Prefs.deviceId != nil {
                if pausedUntil > Date().timeIntervalSince1970 {
                    Button { SignalGuard.shared.resume() } label: {
                        Label("Reprendre", systemImage: "play.fill").font(.caption.weight(.medium))
                    }
                    .buttonStyle(ChromeButtonStyle())
                } else {
                    Menu {
                        Button("Pause 30 minutes") { SignalGuard.shared.pause(minutes: 30) }
                        Button("Pause 1 heure") { SignalGuard.shared.pause(minutes: 60) }
                        Button("Pause 2 heures") { SignalGuard.shared.pause(minutes: 120) }
                    } label: {
                        Image(systemName: "pause.circle.fill").font(.title2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .tintCard(q.color)
    }
}

/// Bottom sheet from the belt button
struct BeltSheet: View {
    @EnvironmentObject var polar: PolarService
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BeltPill()
                StatRow(label: "Ceinture", value: polar.deviceName.isEmpty ? "Aucune" : polar.deviceName)
                StatRow(label: "Connexion", value: polar.state.text)
                StatRow(label: "Accéléromètre", value: polar.accActive ? "Actif" : "Inactif")
                StatRow(label: "VFC (30 s)", value: polar.liveRMSSD.map { "\(Int($0)) ms" } ?? "--")
                StatRow(label: "Respiration (dernière min.)", value: polar.lastMinute?.br.map { String(format: "%.1f /min", $0) } ?? "--")
                Text("Pour connecter ou changer de ceinture : Réglages (ton avatar en haut à droite).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Ceinture")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct CoachTeaser: View {
    @EnvironmentObject var recaps: RecapEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "sparkles").foregroundStyle(Theme.speed)
                Text("Coach").font(.system(size: 16, weight: .regular))
                Spacer()
                if recaps.generating.contains(.day) { ProgressView() }
            }
            Text(recaps.latest(.day)?.text ?? "Ton récap du jour apparaîtra ici. Pose tes questions dans l'onglet Coach.")
                .font(.subheadline)
                .lineLimit(5)
        }
        .tintCard(Theme.speed)
    }
}

struct ResilienceCard: View {
    @EnvironmentObject var engine: AnalysisEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "shield.lefthalf.filled").foregroundStyle(Theme.decel)
                Text("Résilience").font(.system(size: 16, weight: .regular))
                Spacer()
                if let r = engine.resilience {
                    Text(r.label).font(.system(size: 16, weight: .regular)).foregroundStyle(resilienceColor(r.label))
                }
            }
            if let r = engine.resilience {
                row(r.reactivity, "Réactivité", "FC, VFC, réponses du corps")
                row(r.effort, "Équilibre d'effort", r.loadRatio.map { String(format: "7 j / 28 j : %.2f", $0) } ?? "charge récente vs habituelle")
                row(r.sleep, "Sommeil", "nuit et semaine")
            } else {
                Text("Disponible après une nuit mesurée.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .tintCard(Theme.decel)
    }

    private func row(_ v: Int, _ title: String, _ detail: String) -> some View {
        HStack {
            TrendSymbol(value: v)
            Text(title).font(.subheadline.weight(.medium))
            Spacer()
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Feed of the day: nights, workouts, tests, entries, alerts
struct TimelineSection: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    @EnvironmentObject var timeline: TimelineStore
    let key: String

    var body: some View {
        let events = TimelineStore.day(key, engine: engine, tests: tests, logs: logs)
        VStack(alignment: .leading, spacing: 10) {
            Text("Fil du jour").font(.title3.weight(.medium))
            if events.isEmpty {
                Text("Ta nuit, tes séances détectées, tes tests et tes saisies apparaîtront ici.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(events) { e in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: e.icon)
                        .foregroundStyle(e.color)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(e.color.opacity(0.15)))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(Fmt.time(e.date)).font(.caption).foregroundStyle(.secondary)
                        Text(e.title).font(.subheadline.weight(.medium))
                        Text(e.detail).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(SmokedGlass(radius: 18))
            }
        }
    }
}

/// "Edit focus": choose and order the tiles, standard or expanded view
struct EditTilesView: View {
    let catalog: [MetricDef]
    @Environment(\.dismiss) private var dismiss
    @AppStorage("todayExpanded") private var expanded = false
    @State private var selected: [String] = TodayLayout.tiles

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Affichage", selection: $expanded) {
                        Text("Vue standard").tag(false)
                        Text("Vue étendue").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                Section("Affichées (les 3 premières à côté de l'anneau)") {
                    ForEach(selected, id: \.self) { id in
                        if let d = catalog.first(where: { $0.id == id }) {
                            HStack {
                                Image(systemName: d.icon).foregroundStyle(d.color).frame(width: 26)
                                Text(d.title)
                                Spacer()
                                Button { withAnimation { selected.removeAll { $0 == id } } } label: {
                                    Image(systemName: "minus.circle.fill").foregroundStyle(Theme.alert)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .onMove { selected.move(fromOffsets: $0, toOffset: $1) }
                }
                ForEach(FocusArea.allCases) { area in
                    let available = catalog.filter { $0.area == area && !selected.contains($0.id) }
                    if !available.isEmpty {
                        Section(area.title) {
                            ForEach(available) { d in
                                HStack {
                                    Image(systemName: d.icon).foregroundStyle(d.color).frame(width: 26)
                                    Text(d.title)
                                    Spacer()
                                    Button { withAnimation { selected.append(d.id) } } label: {
                                        Image(systemName: "plus.circle.fill").foregroundStyle(Theme.good)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .luxScreen()
            .navigationTitle("Modifier l'accueil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") {
                        TodayLayout.tiles = selected
                        dismiss()
                    }
                    .bold()
                }
            }
        }
    }
}

/// "Data": search every metric
struct DataSearchView: View {
    let catalog: [MetricDef]
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(FocusArea.allCases) { area in
                    let items = catalog.filter { $0.area == area && (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)) }
                    if !items.isEmpty {
                        Section(area.title) {
                            ForEach(items) { d in
                                NavigationLink { MetricDetailView(def: d) } label: {
                                    HStack {
                                        Image(systemName: d.icon).foregroundStyle(d.color).frame(width: 26)
                                        Text(d.title)
                                        Spacer()
                                        Text(d.latest.map { d.format($0.value) + " " + d.unit } ?? "—")
                                            .font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Rechercher une donnée")
            .luxScreen()
            .navigationTitle("Données")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }
}
