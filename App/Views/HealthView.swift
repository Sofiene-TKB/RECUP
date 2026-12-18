import SwiftUI

/// "Santé" tab: health status (vitals), key metrics, focus areas, detection, personal info
struct HealthView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    @EnvironmentObject var pedo: PedometerStore
    @AppStorage("keyMetrics") private var keyRaw = "weight,kcal,kcalIn,water,steps,exercise,protein,mindful"
    @State private var showSettings = false
    @State private var showBelt = false
    @State private var editKeys = false
    @State private var showLog = false

    var body: some View {
        let catalog = Metrics.catalog(engine: engine, tests: tests, logs: logs, pedo: pedo)
        let keys = keyRaw.split(separator: ",").map(String.init).compactMap { id in catalog.first { $0.id == id } }
        let vitals = engine.vitals
        let known = vitals.filter { $0.inRange != nil }
        let ok = known.filter { $0.inRange == true }.count
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    TopBar(showSettings: $showSettings, showBelt: $showBelt)

                    Text("État de santé").font(.system(size: 22, weight: .light)).padding(.horizontal)
                    NavigationLink { VitalsView() } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Signes vitaux").font(.subheadline).foregroundStyle(.secondary)
                            Text(known.isEmpty ? "Calibrage" : "\(ok) sur \(known.count)")
                                .font(.system(size: 34, weight: .light, design: .default))
                            Text(known.isEmpty ? "Il faut environ 5 nuits pour connaître ta normale."
                                 : (ok == known.count ? "Tout est dans ta normale cette nuit." : "\(known.count - ok) valeur(s) hors de ta normale."))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .tintCard(known.isEmpty ? .gray : (ok == known.count ? Theme.recovery : Theme.caution))
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.horizontal)

                    HStack {
                        Text("Métriques clés").font(.system(size: 22, weight: .light))
                        Spacer()
                        Button { editKeys = true } label: {
                            Label("Modifier", systemImage: "pencil").font(.subheadline.weight(.medium))
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(RecessedWell(shape: Capsule()))
                        }
                    }
                    .padding(.horizontal)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(keys) { d in
                            NavigationLink { MetricDetailView(def: d) } label: { MetricTile(def: d, expanded: true) }
                                .buttonStyle(PressableStyle())
                        }
                    }
                    .padding(.horizontal)

                    Text("Domaines").font(.system(size: 22, weight: .light)).padding(.horizontal)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(FocusArea.allCases) { area in
                            let items = catalog.filter { $0.area == area }
                            let tracked = items.filter { $0.latest != nil }.count
                            NavigationLink { AreaView(area: area, catalog: items) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: area.icon).foregroundStyle(area.color)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(area.title).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                                        Text(tracked == 0 ? "Pas suivi" : "\(tracked) suivi\(tracked > 1 ? "s" : "")")
                                            .font(.caption).foregroundStyle(tracked == 0 ? Color.secondary : area.color)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(14)
                                .background(SmokedGlass(radius: 18))
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                    .padding(.horizontal)

                    Text("Détection").font(.system(size: 22, weight: .light)).padding(.horizontal)
                    DetectionCard().padding(.horizontal)

                    Text("Infos personnelles").font(.system(size: 22, weight: .light)).padding(.horizontal)
                    HStack(spacing: 10) {
                        Button { showSettings = true } label: { infoTile("Profil", "person.text.rectangle", "Âge, poids, corps") }
                        Button { showSettings = true } label: { infoTile("Objectifs", "flag.fill", "Pas, zone active, sommeil") }
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .background(ObsidianBackground())
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .bottomTrailing) {
                Button { showLog = true } label: {
                    Label("Saisir", systemImage: "plus")
                        .font(.system(size: 16, weight: .regular))
                        .padding(.horizontal, 18).padding(.vertical, 14)
                        .background(Capsule().fill(Theme.goldGradient))
                        .foregroundStyle(.black)
                        .shadow(radius: 8)
                }
                .padding()
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showBelt) { NavigationStack { BeltSheet() }.presentationDetents([.medium, .large]) }
            .sheet(isPresented: $editKeys) { EditKeyMetrics(catalog: catalog) }
            .sheet(isPresented: $showLog) { LogPickerView() }
        }
    }

    private func infoTile(_ title: String, _ icon: String, _ sub: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(Theme.speed)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                Text(sub).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(SmokedGlass(radius: 18))
    }
}

struct EditKeyMetrics: View {
    let catalog: [MetricDef]
    @AppStorage("keyMetrics") private var keyRaw = "weight,kcal,kcalIn,water,steps,exercise,protein,mindful"
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let ids = keyRaw.split(separator: ",").map(String.init)
        NavigationStack {
            List {
                ForEach(FocusArea.allCases) { area in
                    Section(area.title) {
                        ForEach(catalog.filter { $0.area == area }) { d in
                            Button {
                                var list = ids
                                if let i = list.firstIndex(of: d.id) { list.remove(at: i) } else { list.append(d.id) }
                                keyRaw = list.joined(separator: ",")
                            } label: {
                                HStack {
                                    Image(systemName: d.icon).foregroundStyle(d.color).frame(width: 26)
                                    Text(d.title).foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: ids.contains(d.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(ids.contains(d.id) ? Theme.recovery : .secondary)
                                }
                            }
                        }
                    }
                }
            }
            .luxScreen()
            .navigationTitle("Métriques clés")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() }.bold() } }
        }
    }
}

struct AreaView: View {
    let area: FocusArea
    let catalog: [MetricDef]

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(catalog) { d in
                    NavigationLink { MetricDetailView(def: d) } label: { MetricTile(def: d, expanded: true) }
                        .buttonStyle(PressableStyle())
                }
                if area == .fitness {
                    Text("Tests physiques").font(.system(size: 16, weight: .regular)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                    ForEach(TestKind.allCases) { kind in
                        NavigationLink { TestDetailView(kind: kind) } label: { TestRow(kind: kind) }
                            .buttonStyle(PressableStyle())
                    }
                }
                if area == .sleep {
                    NavigationLink { NightView() } label: {
                        Label("Détail des nuits et phases", systemImage: "moon.stars.fill").frame(maxWidth: .infinity).tintCard(Theme.sleep)
                    }
                    .buttonStyle(PressableStyle())
                }
                if area == .respiration {
                    NavigationLink { RespirationView() } label: {
                        Label("Étude de ta respiration", systemImage: "wind").frame(maxWidth: .infinity).tintCard(Theme.speed)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle(area.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Last night's vitals vs your normal range
struct VitalsView: View {
    @EnvironmentObject var engine: AnalysisEngine

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Ta nuit comparée à ta normale personnelle (30 dernières nuits). Une valeur hors de ta normale peut venir d'un effort intense, d'alcool, de stress ou d'un début de maladie.")
                    .font(.subheadline).foregroundStyle(.secondary)
                ForEach(engine.vitals) { v in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(v.title).font(.system(size: 16, weight: .regular))
                            Spacer()
                            if let ok = v.inRange {
                                Label(ok ? "Normal" : "Hors normale", systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                    .font(.caption.weight(.medium)).foregroundStyle(ok ? Theme.recovery : Theme.caution)
                            } else {
                                Text("Calibrage").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                            }
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(v.value.map { String(format: "%.\(v.digits)f", $0) } ?? "--")
                                .font(.system(size: 32, weight: .light, design: .default))
                            Text(v.unit).foregroundStyle(.secondary)
                        }
                        if let lo = v.low, let hi = v.high {
                            RangeBar(value: v.value, low: lo, high: hi)
                            Text(String(format: "Ta normale : %.\(v.digits)f – %.\(v.digits)f %@", lo, hi, v.unit))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .tintCard((v.inRange ?? true) ? Theme.recovery : Theme.caution)
                }
                Text("SpO2 et température cutanée ne sont pas mesurées par la H10. Tu peux saisir ta température à la main.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Signes vitaux")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct RangeBar: View {
    let value: Double?
    let low: Double
    let high: Double

    var body: some View {
        GeometryReader { geo in
            let span = (high - low) * 2
            let minV = low - (high - low) / 2
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.2)).frame(height: 10)
                Capsule().fill(Theme.recovery.opacity(0.5))
                    .frame(width: w * CGFloat((high - low) / span), height: 10)
                    .offset(x: w * CGFloat((low - minV) / span))
                if let v = value {
                    Circle().fill(Color.white).frame(width: 16, height: 16)
                        .offset(x: max(0, min(w - 16, w * CGFloat((v - minV) / span) - 8)))
                }
            }
        }
        .frame(height: 16)
    }
}

/// High / low heart-rate notifications
struct DetectionCard: View {
    @AppStorage("highHRAlert") private var highOn = true
    @AppStorage("highHR") private var high = 120
    @AppStorage("lowHRAlert") private var lowOn = false
    @AppStorage("lowHR") private var low = 38

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $highOn) {
                Label("Fréquence cardiaque élevée", systemImage: "arrow.up.heart.fill")
            }
            if highOn {
                Stepper("Au-dessus de \(high) bpm au repos, 10 min", value: $high, in: 90...180, step: 5).font(.subheadline)
            }
            Divider()
            Toggle(isOn: $lowOn) {
                Label("Fréquence cardiaque basse", systemImage: "arrow.down.heart.fill")
            }
            if lowOn {
                Stepper("En dessous de \(low) bpm, 10 min", value: $low, in: 30...60).font(.subheadline)
            }
            Text("Tu reçois une notification si la ceinture mesure ces valeurs pendant 10 minutes.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .tint(Theme.heart)
        .tintCard(Theme.heart)
    }
}
