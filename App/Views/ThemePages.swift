import SwiftUI
import Charts

/// Entry point for each theme of the orbit
struct ThemePage: View {
    let kind: ThemeKind
    var body: some View {
        switch kind {
        case .recovery: NervesWorldPage()
        case .heart: HeartWorldPage()
        case .breath: BreathWorldPage()
        case .sleep: SleepWorldPage()
        case .effort: PhysiqueWorldPage()
        case .performance: PerformanceWorldPage()
        case .coach: CoachView().themed(.coach).navigationTitle("Grimoire")
        case .nutrition: NutritionWorldPage()
        }
    }
}

// MARK: - Shared pieces

/// Big number of a theme page, engraved title above, caption below
struct ThemeHeadline: View {
    let title: String
    let value: String
    var unit: String = ""
    var caption: String = ""
    @Environment(\.luxMetal) private var metal
    var body: some View {
        VStack(spacing: 6) {
            Text(title).luxLabel()
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value).font(Theme.numerals(64)).foregroundStyle(Theme.platinum)
                    .contentTransition(.numericText())
                if !unit.isEmpty { Text(unit).font(.system(size: 16, weight: .light)).foregroundStyle(metal.glowLight) }
            }
            if !caption.isEmpty {
                Text(caption).font(.system(size: 13, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.85))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Small engraved stat on smoked glass
struct StatPlate: View {
    let title: String
    let value: String
    var selected = false
    @Environment(\.luxMetal) private var metal
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 10, weight: .medium)).tracking(1.6).textCase(.uppercase)
                .foregroundStyle(selected ? metal.glowLight : Theme.chrome.opacity(0.8))
            Text(value).font(Theme.numerals(24, .light)).foregroundStyle(Theme.platinum)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(SmokedGlass(radius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .stroke(metal.glow.opacity(selected ? 0.8 : 0), lineWidth: 1).blur(radius: selected ? 0.8 : 0))
    }
}

/// A row leading to a detail screen
struct ThemeLinkRow<Dest: View>: View {
    let title: String
    let icon: String
    let destination: () -> Dest
    @Environment(\.luxMetal) private var metal
    var body: some View {
        NavigationLink { destination() } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 15, weight: .light)).foregroundStyle(metal.glowLight).frame(width: 24)
                Text(title).font(.system(size: 15, weight: .light)).foregroundStyle(Theme.platinum)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(Theme.chrome.opacity(0.6))
            }
            .padding(.vertical, 14).padding(.horizontal, 16)
            .background(SmokedGlass(radius: 16))
        }
        .buttonStyle(PressableStyle())
    }
}

/// Opens the detailed chart of a metric of the catalogue
struct MetricLinkRow: View {
    let id: String
    let title: String
    let icon: String
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    var body: some View {
        if let def = Metrics.catalog(engine: engine, tests: tests).first(where: { $0.id == id }) {
            ThemeLinkRow(title: title, icon: icon) { MetricDetailView(def: def) }
        }
    }
}

/// Period selector made of small metal keys
struct PeriodKeys: View {
    @Binding var days: Int
    let options: [(Int, String)] = [(7, "7 j"), (30, "1 mois"), (91, "3 mois"), (182, "6 mois"), (365, "1 an")]
    @Environment(\.luxMetal) private var metal
    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.0) { o in
                let on = days == o.0
                Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { days = o.0 } } label: {
                    Text(o.1).font(.system(size: 12, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? metal.ink : Theme.chrome)
                        .padding(.vertical, 8).frame(maxWidth: .infinity)
                        .background {
                            if on { BrushedMetal().clipShape(Capsule()) } else { RecessedWell(shape: Capsule()) }
                        }
                        .overlay(Capsule().stroke(metal.glow.opacity(on ? 0.7 : 0), lineWidth: 0.8))
                }
                .buttonStyle(PressableStyle())
            }
        }
        .sensoryFeedback(.selection, trigger: days)
    }
}

// MARK: - Récupération

struct RecoveryPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @ObservedObject private var recaps = RecapEngine.shared
    @State private var sleepHours: Double = Prefs.sleepTarget
    @State private var showBoard = false
    @State private var showData = false

    var body: some View {
        let charge = engine.todayCharge
        ScrollView {
            VStack(spacing: 22) {
                LabHeader(kind: .recovery).padding(.top, 4)
                Text(charge.map { "Fiabilité : \($0.confidence.rawValue)" } ?? "Calibrage en cours")
                    .font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.8))
                DayReadCard()
                LuxHeader(title: "Système nerveux")
                HRVMeasureCard()
                StressDayCard()
                OrthostaticCard()
                MetricLinkRow(id: "hrv", title: "Variabilité (VFC)", icon: "waveform")
                whatIf
                LuxHeader(title: "Bilan")
                VStack(spacing: 12) {
                    HoldToConfirm(label: "Maintenir pour le bilan du jour", icon: "text.alignleft") {
                        RecapEngine.shared.generate(.day, force: true)
                    }
                    if recaps.generating.contains(.day) {
                        ProgressView().tint(Theme.gold)
                    } else if let r = recaps.current(.day) {
                        Text(r.text).font(.system(size: 14, weight: .light)).foregroundStyle(Theme.platinum)
                            .frame(maxWidth: .infinity, alignment: .leading).tintCard()
                    }
                }
                ResilienceCard()
                DebtForecastRow()
                LuxHeader(title: "Aller plus loin")
                ThemeLinkRow(title: "Comment la charge est calculée", icon: "function") { ChargeDetailView() }
                ThemeLinkRow(title: "Analyses de tes habitudes", icon: "sparkle.magnifyingglass") { InsightsView() }
                ThemeLinkRow(title: "Journal du jour", icon: "book") { JournalView() }
                Button { showBoard = true } label: { Text("Tableau complet").frame(maxWidth: .infinity) }
                    .buttonStyle(ChromeButtonStyle())
                Button { showData = true } label: { Text("Toutes les données").frame(maxWidth: .infinity) }
                    .buttonStyle(ChromeButtonStyle())
            }
            .padding()
        }
        .themed(.recovery)
        .navigationTitle("Nerfs et récupération")
        .sheet(isPresented: $showBoard) { TodayView() }
        .sheet(isPresented: $showData) { HealthView() }
    }

    /// "And if I slept…": the forecast of tomorrow's charge moves with the planned sleep
    private var whatIf: some View {
        let need: Double = engine.sleepDebt.needTonightMin / 60
        let f = Intelligence.forecast(charges: engine.charges, loads: engine.loads, plannedSleepH: sleepHours, needH: need)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Et si je dormais…").luxLabel()
            LuxSlider(value: $sleepHours, range: 4...11, step: 0.25, label: "", unit: "h cette nuit", digits: 2)
            HStack(alignment: .firstTextBaseline) {
                Text("Charge prévue demain").font(.system(size: 14, weight: .light)).foregroundStyle(Theme.chrome)
                Spacer()
                Text(f.map { "\(Int($0.value.rounded())) ± \(Int($0.band.rounded()))" } ?? "il faut 5 jours de données")
                    .font(Theme.numerals(22, .light)).foregroundStyle(Theme.platinum)
                    .contentTransition(.numericText())
            }
            Text("Besoin estimé cette nuit : \(Fmt.hours(need))")
                .font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.75))
        }
        .tintCard()
    }
}

// MARK: - Cœur

struct HeartPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @State private var hour: Double = Double(Calendar.current.component(.hour, from: Date()))
    @State private var hourly: [Int: (avg: Double, min: Double, max: Double)] = [:]

    var body: some View {
        let n = engine.lastNight
        ScrollView {
            VStack(spacing: 22) {
                LabHeader(kind: .heart).padding(.top, 4)
                LiveHeartDial()
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    StatPlate(title: "Repos", value: n?.rhr.map { "\(Int($0.rounded()))" } ?? "—")
                    StatPlate(title: "VFC nuit", value: n?.rmssd.map { "\(Int($0.rounded())) ms" } ?? "—")
                    StatPlate(title: "Moy. jour", value: engine.todayLoad?.hrAvg.map { "\(Int($0.rounded()))" } ?? "—")
                }
                hourScrubber
                HeartAveragesSection()
                LuxHeader(title: "Récupération après l'effort")
                RecoveryGoalCard()
                OrthostaticCard()
                HRVMeasureCard()
                StressDayCard()
                LuxHeader(title: "Courbes")
                MetricLinkRow(id: "hr", title: "Fréquence cardiaque", icon: "waveform.path.ecg")
                MetricLinkRow(id: "rhr", title: "FC de repos", icon: "heart")
                MetricLinkRow(id: "hrv", title: "Variabilité (VFC)", icon: "waveform")
                ThemeLinkRow(title: "Signes vitaux de la nuit", icon: "cross.case") { VitalsView() }
            }
            .padding()
        }
        .themed(.heart, heart: true)
        .navigationTitle("Cœur")
        .task { loadHours() }
        .onAppear { BreathStore.shared.refresh(nights: engine.nights) }
    }

    /// Turn the knob to go back through today, hour by hour
    private var hourScrubber: some View {
        let h = Int(hour)
        let v = hourly[h]
        return VStack(spacing: 10) {
            Text("Ta journée heure par heure").luxLabel()
            HStack(spacing: 18) {
                RotaryKnob(value: $hour, range: 0...23, step: 1, label: "Heure", unit: "h", size: 104)
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(format: "%02d:00 – %02d:59", h, h)).font(.system(size: 13, weight: .light)).foregroundStyle(Theme.chrome)
                    if let v = v {
                        Text("\(Int(v.avg.rounded())) bpm").font(Theme.numerals(34)).foregroundStyle(Theme.platinum)
                        Text("de \(Int(v.min.rounded())) à \(Int(v.max.rounded()))").font(.system(size: 13, weight: .light))
                            .foregroundStyle(Theme.chrome.opacity(0.85))
                    } else {
                        Text("Pas de données").font(.system(size: 15, weight: .light)).foregroundStyle(Theme.chrome)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .tintCard()
    }

    private func loadHours() {
        let start = Calendar.current.startOfDay(for: Date())
        Task.detached(priority: .userInitiated) {
            let mins = DataStore.shared.minutes(from: start, to: start.addingTimeInterval(86400))
            var buckets: [Int: [Double]] = [:]
            for m in mins {
                guard let hr = m.hr, m.validFrac >= 0.5 else { continue }
                let hh = Calendar.current.component(.hour, from: Date(timeIntervalSince1970: m.t))
                buckets[hh, default: []].append(hr)
            }
            var out: [Int: (avg: Double, min: Double, max: Double)] = [:]
            for (k, v) in buckets where !v.isEmpty {
                out[k] = (v.reduce(0, +) / Double(v.count), v.min() ?? 0, v.max() ?? 0)
            }
            let result = out
            await MainActor.run { hourly = result }
        }
    }

}

/// Live heart-rate dial; hold it to feel your own heart beating in your hand
struct LiveHeartDial: View {
    @EnvironmentObject var polar: PolarService
    @State private var feeling = false

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                DialGauge(value: Double(polar.currentHR ?? 0), range: 30...max(Prefs.hrMax, 160), label: "FC", unit: "bpm", size: 230,
                          zones: heartZones)
                HeartbeatRing().frame(width: 260, height: 260).allowsHitTesting(false)
            }
            .scaleEffect(feeling ? 0.97 : 1)
            .animation(.spring(response: 0.3), value: feeling)
            .onLongPressGesture(minimumDuration: 0.35, maximumDistance: 40, perform: {}, onPressingChanged: { pressing in
                if pressing && polar.currentHR != nil {
                    feeling = true
                    BodyHaptics.shared.start(.heart)
                } else if !pressing {
                    feeling = false
                    BodyHaptics.shared.stop()
                }
            })
            Text(feeling ? "Tu sens ton cœur : une vibration à chaque battement"
                 : (polar.currentHR != nil ? "Maintiens le cadran pour sentir ton cœur battre" : "Mets la ceinture pour le direct"))
                .font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.8))
        }
        .onDisappear { BodyHaptics.shared.stop() }
    }

    private var heartZones: [(Double, Color)] {
        let r = max(Prefs.hrMax - Prefs.lastRHR, 40)
        let rhr = Prefs.lastRHR
        let m = ThemeKind.heart.metal
        return [(rhr + 0.5 * r, Theme.chromeDark), (rhr + 0.7 * r, m.glowDeep), (rhr + 0.85 * r, m.glow), (max(Prefs.hrMax, 160), m.glowLight)]
    }
}

/// HRV measured for 2 minutes, still and breathing calmly
struct HRVMeasureCard: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @State private var measuring = false
    @State private var measureLeft = 0
    @State private var measureSamples: [Double] = []
    @State private var measureResult: Double?
    @State private var measureTask: Task<Void, Never>?

    var body: some View { hrvMeasure.onDisappear { measureTask?.cancel() } }

    private var hrvMeasure: some View {
        VStack(spacing: 12) {
            Text("Mesure de VFC").luxLabel()
            if measuring {
                Text("\(measureLeft) s").font(Theme.numerals(44)).foregroundStyle(Theme.platinum)
                    .contentTransition(.numericText())
                Text("Reste immobile, respire calmement").font(.system(size: 13, weight: .light)).foregroundStyle(Theme.chrome)
                Button("Arrêter") { measureTask?.cancel(); measuring = false }.buttonStyle(ChromeButtonStyle())
            } else {
                HoldToConfirm(label: "Maintenir pour mesurer 2 min", icon: "waveform") { startMeasure() }
                    .disabled(polar.currentHR == nil)
                if let r = measureResult {
                    Text("\(Int(r.rounded())) ms").font(Theme.numerals(40)).foregroundStyle(Theme.platinum)
                    if let night = engine.lastNight?.rmssd {
                        Text(r >= night ? "Au-dessus de ta nuit (\(Int(night)) ms) : système nerveux détendu"
                                        : "Sous ta nuit (\(Int(night)) ms) : un peu de tension en ce moment")
                            .font(.system(size: 13, weight: .light)).foregroundStyle(Theme.chrome).multilineTextAlignment(.center)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .tintCard()
    }

    private func startMeasure() {
        measuring = true
        measureLeft = 120
        measureSamples = []
        measureResult = nil
        measureTask = Task { @MainActor in
            while measureLeft > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                measureLeft -= 1
                if measureLeft < 90, let v = polar.liveRMSSD { measureSamples.append(v) }
            }
            guard !Task.isCancelled else { return }
            measuring = false
            if !measureSamples.isEmpty {
                measureResult = measureSamples.reduce(0, +) / Double(measureSamples.count)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
    }
}

/// A thin metal ring that throbs exactly with each heartbeat
struct HeartbeatRing: View {
    @Environment(\.luxMetal) private var metal
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60)) { ctx in
            let p: Double = LiveBody.shared.pulse(at: ctx.date)
            Circle()
                .stroke(metal.glowLight.opacity(0.15 + 0.6 * p), lineWidth: 1 + 2 * p)
                .shadow(color: metal.glow.opacity(p), radius: 10 * p)
                .scaleEffect(1 + 0.04 * p)
        }
    }
}

// MARK: - Respiration

struct BreathPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @ObservedObject private var store = BreathStore.shared
    @State private var days = 30
    @State private var situation: BreathSituation = .rest

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                LabHeader(kind: .breath).padding(.top, 4)
                BreathSphere().frame(height: 250)
                Text("Maintiens la sphère pour sentir ta respiration dans ta main")
                    .font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.8))
                PeriodKeys(days: $days)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(BreathSituation.allCases) { s in
                        Button { withAnimation(.spring(response: 0.35)) { situation = s } } label: {
                            StatPlate(title: s.title, value: store.average(s, days: days).map { String(format: "%.1f /min", $0) } ?? "—",
                                      selected: situation == s)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .sensoryFeedback(.selection, trigger: situation)
                chart
                TierLadder(scale: .resp(situation), value: store.average(situation, days: days))
                    .id(situation)
                Text("Repos : éveillé et immobile. Nuit : pendant le sommeil détecté. Activité : cœur au-dessus de 40 % de ta réserve ou en mouvement, seulement quand le rythme de la poitrine est net (moins fréquent). Global : toutes les minutes mesurées.")
                    .font(.system(size: 11, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.7))
                if store.computing { ProgressView().tint(ThemeKind.breath.metal.glow) }
                LuxHeader(title: "Pratiquer")
                ThemeLinkRow(title: "Respiration guidée", icon: "wind") { BreathingSessionView() }
                ThemeLinkRow(title: "Étude détaillée de la respiration", icon: "chart.xyaxis.line") { RespirationView() }
            }
            .padding()
        }
        .themed(.breath, breath: true)
        .navigationTitle("Respiration")
        .onAppear {
            store.refresh(nights: engine.nights)
            PolarService.shared.ensureAccelerometer()
        }
    }

    private var chart: some View {
        let pts = store.series(situation, days: days)
        let m = ThemeKind.breath.metal
        return VStack(alignment: .leading, spacing: 8) {
            Text(situation.title).luxLabel()
            if pts.count < 2 {
                Text("Pas encore assez de jours mesurés").font(.system(size: 14, weight: .light)).foregroundStyle(Theme.chrome)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart {
                    ForEach(Array(pts.enumerated()), id: \.offset) { _, p in
                        AreaMark(x: .value("Jour", p.date), y: .value("resp/min", p.value))
                            .foregroundStyle(LinearGradient(colors: [m.glow.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.catmullRom)
                        LineMark(x: .value("Jour", p.date), y: .value("resp/min", p.value))
                            .foregroundStyle(m.glowLight)
                            .interpolationMethod(.catmullRom)
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 170)
            }
        }
        .tintCard()
    }
}

/// A sphere of light that swells on the inhale and empties on the exhale, live from the strap
struct BreathSphere: View {
    @Environment(\.luxMetal) private var metal

    private var sourceLabel: String {
        switch LiveBody.shared.source {
        case .chest: return "en direct · mouvement de ta poitrine"
        case .heart: return "en direct · lu dans ton rythme cardiaque"
        case .none: return "en attente de ta respiration\nmets la ceinture"
        }
    }
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60)) { ctx in
            let b: Double = LiveBody.shared.breath(at: ctx.date)
            let live = LiveBody.shared.breathLive
            let s: CGFloat = 0.72 + 0.22 * CGFloat((b + 1) / 2)
            ZStack {
                Circle().fill(metal.glow.opacity(0.25)).blur(radius: 40).scaleEffect(s * 1.15)
                Circle()
                    .fill(RadialGradient(colors: [metal.glowLight.opacity(0.9), metal.glow.opacity(0.5), metal.glowDeep.opacity(0.2), .clear],
                                         center: UnitPoint(x: 0.4, y: 0.35), startRadius: 2, endRadius: 120))
                    .overlay(Circle().stroke(metal.rim, lineWidth: 1))
                    .scaleEffect(s)
                VStack(spacing: 4) {
                    if live {
                        Text(b >= 0 ? "Inspire" : "Expire").font(.system(size: 13, weight: .medium)).tracking(2).textCase(.uppercase)
                            .foregroundStyle(metal.ink)
                    }
                    Text(live ? (LiveBody.shared.breathRate.map { String(format: "%.0f /min", $0) } ?? "…") : "—")
                        .font(Theme.numerals(30, .light)).foregroundStyle(metal.ink)
                    Text(sourceLabel).font(.system(size: 10, weight: .light)).foregroundStyle(metal.ink.opacity(0.75))
                        .multilineTextAlignment(.center)
                }
                .frame(width: 160)
            }
            .frame(width: 230, height: 230)
            .frame(maxWidth: .infinity)
        }
        .contentShape(Circle())
        .onLongPressGesture(minimumDuration: 0.35, maximumDistance: 40, perform: {}, onPressingChanged: { pressing in
            if pressing { BodyHaptics.shared.start(.breath) } else { BodyHaptics.shared.stop() }
        })
        .onDisappear { BodyHaptics.shared.stop() }
    }
}

// MARK: - Sommeil

struct SleepPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @State private var back: Double = 0

    var body: some View {
        let found = engine.nights.filter { $0.found }.sorted { $0.key > $1.key }
        let idx = min(Int(back), max(found.count - 1, 0))
        let night: NightSummary? = found.isEmpty ? nil : found[idx]
        ScrollView {
            VStack(spacing: 22) {
                LabHeader(kind: .sleep).padding(.top, 4)
                NightArc()
                if let n = night {
                    VStack(spacing: 14) {
                        HStack(spacing: 16) {
                            RotaryKnob(value: $back, range: 0...Double(max(found.count - 1, 0)), step: 1, label: "Nuits avant", size: 92)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(DayKey.date(n.key).map { $0.formatted(.dateTime.weekday(.wide).day().month()) } ?? n.key)
                                    .font(.system(size: 13, weight: .light)).foregroundStyle(Theme.chrome)
                                Text(Fmt.hours(Double(n.asleepMin) / 60)).font(Theme.numerals(38)).foregroundStyle(Theme.platinum)
                                Text(n.sleepScore.map { "Score \($0) · \(sleepScoreLabel($0))" } ?? "Score indisponible")
                                    .font(.system(size: 13, weight: .light)).foregroundStyle(ThemeKind.sleep.metal.glowLight)
                            }
                            Spacer(minLength: 0)
                        }
                        HypnoScrubber(night: n)
                        HStack(spacing: 8) {
                            StatPlate(title: "Profond", value: n.deepMin.map { "\($0) min" } ?? "—")
                            StatPlate(title: "Paradoxal", value: n.remMin.map { "\($0) min" } ?? "—")
                            StatPlate(title: "Réveils", value: n.wakeBouts.map { "\($0)" } ?? "—")
                        }
                    }
                    .tintCard()
                } else {
                    Text("Ta première nuit apparaîtra ici après l'avoir portée.").font(.system(size: 14, weight: .light))
                        .foregroundStyle(Theme.chrome).tintCard()
                }
                LuxHeader(title: "Courbes")
                ThemeLinkRow(title: "Détail des nuits", icon: "bed.double") { NightView() }
                MetricLinkRow(id: "sleep", title: "Durée de sommeil", icon: "moon")
                MetricLinkRow(id: "sleepScore", title: "Score de sommeil", icon: "star")
                MetricLinkRow(id: "deep", title: "Sommeil profond", icon: "water.waves")
            }
            .padding()
        }
        .themed(.sleep)
        .navigationTitle("Sommeil")
    }
}

/// 24-hour dial: drag the moon (bedtime) and the sun (wake-up). The arc between them is your night.
struct NightArc: View {
    @State private var bed: Double = Prefs.bedtime
    @State private var wake: Double = Prefs.wakeTime
    @State private var lastTick = 0
    @Environment(\.luxMetal) private var metal
    private let size: CGFloat = 250

    private var duration: Double {
        var m = wake - bed
        if m <= 0 { m += 1440 }
        return m
    }

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                WatchDial(size: size)
                // hour numerals
                ForEach([0, 6, 12, 18], id: \.self) { h in
                    let p = point(Double(h) * 60, radius: size * 0.33)
                    Text("\(h)").font(.system(size: 11, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.7))
                        .position(x: p.x, y: p.y)
                }
                // the night arc
                Circle()
                    .trim(from: 0, to: CGFloat(duration / 1440))
                    .stroke(metal.glowGradient, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .shadow(color: metal.glow.opacity(0.7), radius: 6)
                    .rotationEffect(.degrees(bed / 1440 * 360 - 90))
                    .frame(width: size * 0.78, height: size * 0.78)
                handle("moon.fill", minutes: bed) { bed = $0; Prefs.bedtime = $0 }
                handle("sun.max.fill", minutes: wake) { wake = $0; Prefs.wakeTime = $0 }
                VStack(spacing: 2) {
                    Text(Fmt.hours(duration / 60)).font(Theme.numerals(34)).foregroundStyle(Theme.platinum)
                    Text("\(AimMath.clock(bed)) → \(AimMath.clock(wake))").font(.system(size: 12, weight: .light))
                        .foregroundStyle(Theme.chrome)
                }
            }
            .frame(width: size, height: size)
            .coordinateSpace(name: "nightArc")
            Text("Fais glisser la lune et le soleil pour régler ton coucher et ton lever")
                .font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.8))
        }
        .sensoryFeedback(.selection, trigger: lastTick)
    }

    private func point(_ minutes: Double, radius: CGFloat) -> CGPoint {
        let a: Double = minutes / 1440 * 2 * Double.pi - Double.pi / 2
        return CGPoint(x: size / 2 + radius * CGFloat(cos(a)), y: size / 2 + radius * CGFloat(sin(a)))
    }

    private func handle(_ icon: String, minutes: Double, set: @escaping (Double) -> Void) -> some View {
        let p = point(minutes, radius: size * 0.39)
        return ZStack {
            MachinedDisc().frame(width: 34, height: 34)
                .overlay(Circle().stroke(metal.rim, lineWidth: 0.6))
                .shadow(color: .black.opacity(0.7), radius: 5, y: 3)
            Image(systemName: icon).font(.system(size: 13)).foregroundStyle(metal.ink)
        }
        .position(x: p.x, y: p.y)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("nightArc"))
                .onChanged { g in
                    let dx: Double = Double(g.location.x - size / 2)
                    let dy: Double = Double(g.location.y - size / 2)
                    var a: Double = atan2(dy, dx) + Double.pi / 2
                    if a < 0 { a += 2 * Double.pi }
                    let m: Double = (a / (2 * Double.pi) * 1440 / 5).rounded() * 5
                    let v: Double = m.truncatingRemainder(dividingBy: 1440)
                    set(v)
                    let tick = Int(v / 15)
                    if tick != lastTick { lastTick = tick }
                }
        )
    }
}

/// Run a finger along the night: a click each time the sleep stage changes
struct HypnoScrubber: View {
    let night: NightSummary
    @State private var pos: CGFloat?
    @State private var stage: Character = "-"
    @Environment(\.luxMetal) private var metal

    private func level(_ c: Character) -> CGFloat {
        switch c {
        case "W": return 0.05
        case "R": return 0.35
        case "L": return 0.62
        case "D": return 0.92
        default: return -1
        }
    }
    private func name(_ c: Character) -> String {
        switch c {
        case "W": return "Éveil"
        case "R": return "Paradoxal"
        case "L": return "Léger"
        case "D": return "Profond"
        default: return "—"
        }
    }

    var body: some View {
        let h = Array(night.hypno ?? "")
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Hypnogramme").luxLabel()
                Spacer()
                if let p = pos, !h.isEmpty {
                    let i = min(h.count - 1, max(0, Int(p * CGFloat(h.count))))
                    Text("\(AimMath.clock(minuteOfDay(night.start) + Double(i))) · \(name(h[i]))")
                        .font(.system(size: 12, weight: .light)).foregroundStyle(metal.glowLight)
                }
            }
            GeometryReader { g in
                let w = g.size.width
                let H = g.size.height
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, size in
                        guard h.count > 1 else { return }
                        var path = Path()
                        var started = false
                        for (i, c) in h.enumerated() {
                            let lv = level(c)
                            guard lv >= 0 else { started = false; continue }
                            let x: CGFloat = size.width * CGFloat(i) / CGFloat(h.count - 1)
                            let y: CGFloat = size.height * lv
                            if !started { path.move(to: CGPoint(x: x, y: y)); started = true } else { path.addLine(to: CGPoint(x: x, y: y)) }
                        }
                        ctx.stroke(path, with: .color(metal.glowLight.opacity(0.85)), lineWidth: 1.2)
                    }
                    if let p = pos {
                        Rectangle().fill(metal.glowLight).frame(width: 1, height: H)
                            .shadow(color: metal.glow, radius: 4)
                            .offset(x: p * w)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            let p = min(1, max(0, v.location.x / w))
                            pos = p
                            if !h.isEmpty {
                                let i = min(h.count - 1, max(0, Int(p * CGFloat(h.count))))
                                if h[i] != stage { stage = h[i] }
                            }
                        }
                        .onEnded { _ in withAnimation(.easeOut(duration: 0.4)) { pos = nil } }
                )
            }
            .frame(height: 90)
            HStack {
                ForEach(["Éveil", "Paradoxal", "Léger", "Profond"], id: \.self) { t in
                    Text(t).font(.system(size: 9, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.6))
                    if t != "Profond" { Spacer() }
                }
            }
        }
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.7), trigger: stage)
    }

    private func minuteOfDay(_ t: Double) -> Double {
        let d = Date(timeIntervalSince1970: t)
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
    }
}

// MARK: - Effort

struct EffortPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @ObservedObject private var aims = AimStore.shared
    @State private var target: Double = AimStore.shared.target(.effort) ?? 55
    @State private var zone: Double = 2
    @State private var startSport = false

    var body: some View {
        let now: Double = engine.todayLoad?.effort ?? 0
        let charge = engine.todayCharge?.score
        ScrollView {
            VStack(spacing: 22) {
                LabHeader(kind: .effort).padding(.top, 4)
                TargetGauge(title: "Viser un effort", unit: "/ 100", range: 0...100, current: now, target: $target,
                            condition: { AimMath.effort(target: $0, now: now, charge: charge) })
                    .padding(18)
                    .background(SmokedGlass(radius: 26))
                HoldToConfirm(label: "Maintenir pour fixer la cible", icon: "scope") { aims.set(.effort, target) }
                zonePicker
                VStack(spacing: 10) {
                    HoldToConfirm(label: "Maintenir pour démarrer une séance", icon: "play.fill") { startSport = true }
                }
                LuxHeader(title: "Historique")
                ThemeLinkRow(title: "Séances détectées", icon: "list.bullet") { WorkoutsListView() }
                ThemeLinkRow(title: "Séances sport (GPS, sauts)", icon: "figure.basketball") { SportHistoryView() }
                ThemeLinkRow(title: "Comment l'effort est calculé", icon: "function") { EffortDetailView() }
            }
            .padding()
        }
        .themed(.effort)
        .navigationTitle("Effort")
        .navigationDestination(isPresented: $startSport) { SportPickerView() }
    }

    /// Turn the knob to choose a heart-rate zone: its range and what it trains
    private var zonePicker: some View {
        let z = Int(zone)
        let lo: Double = [0.5, 0.6, 0.7, 0.8, 0.9][z - 1]
        let names = ["Récupération", "Endurance", "Tempo", "Seuil", "Maximum"]
        let effects = ["Récupérer activement, sans fatigue",
                       "Fond, endurance, brûler les graisses",
                       "Tenir un rythme soutenu plus longtemps",
                       "Repousser ton seuil, efforts de match",
                       "Vitesse et puissance maximales, très court"]
        return HStack(spacing: 18) {
            RotaryKnob(value: $zone, range: 1...5, step: 1, label: "Zone", size: 96, degreesPerStep: 30)
            VStack(alignment: .leading, spacing: 6) {
                Text(names[z - 1]).font(.system(size: 20, weight: .light)).foregroundStyle(Theme.platinum)
                Text("\(AimMath.bpm(lo)) – \(AimMath.bpm(lo + 0.1)) bpm").font(Theme.numerals(22, .light))
                    .foregroundStyle(ThemeKind.effort.metal.glowLight)
                Text(effects[z - 1]).font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome)
            }
            Spacer(minLength: 0)
        }
        .tintCard()
    }
}

// MARK: - Performance

struct PerformancePage: View {
    @EnvironmentObject var tests: TestStore
    @State private var pick: Double = 0
    @State private var launchTest = false
    @State private var showTests = false
    @State private var showAtelier = false

    var body: some View {
        let cmj = tests.results.filter { $0.kind == .cmj && $0.values["h"] != nil }.sorted { $0.date > $1.date }
        let best = tests.best(.cmj, key: "h")
        ScrollView {
            VStack(spacing: 22) {
                LabHeader(kind: .performance).padding(.top, 4)
                Text(best.map { String(format: "Record CMJ : %.1f cm · ton objectif principal, la détente", $0) } ?? "Fais un premier test CMJ")
                    .font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.8))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    StatPlate(title: "Puissance max", value: tests.best(.fvJump, key: "Pmax").map { String(format: "%.1f W/kg", $0) } ?? "—")
                    StatPlate(title: "Vitesse max", value: tests.best(.sprint, key: "vmax").map { String(format: "%.2f m/s", $0) } ?? "—")
                    StatPlate(title: "RSI", value: tests.best(.dropJump, key: "rsi").map { String(format: "%.2f", $0) } ?? "—")
                    StatPlate(title: "VO2max", value: tests.best(.cooper, key: "vo2").map { String(format: "%.0f", $0) } ?? "—")
                }
                JumpForecastCard { launchTest = true }
                JumpLever { launchTest = true }
                if !cmj.isEmpty {
                    let i = min(Int(pick), cmj.count - 1)
                    let r = cmj[i]
                    HStack(spacing: 18) {
                        RotaryKnob(value: $pick, range: 0...Double(max(cmj.count - 1, 0)), step: 1, label: "Essais avant", size: 92)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(r.date.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 12, weight: .light))
                                .foregroundStyle(Theme.chrome)
                            Text(String(format: "%.1f cm", r.values["h"] ?? 0)).font(Theme.numerals(36)).foregroundStyle(Theme.platinum)
                            if let b = best {
                                Text(String(format: "%.1f cm du record", (r.values["h"] ?? 0) - b))
                                    .font(.system(size: 12, weight: .light)).foregroundStyle(ThemeKind.performance.metal.glowLight)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .tintCard()
                }
                LuxHeader(title: "Outils")
                Button { showTests = true } label: { Text("Tous les tests").frame(maxWidth: .infinity) }.buttonStyle(ChromeButtonStyle())
                Button { showAtelier = true } label: { Text("Atelier : calculs et chronos").frame(maxWidth: .infinity) }.buttonStyle(ChromeButtonStyle())
                ThemeLinkRow(title: "Comparer deux périodes", icon: "arrow.left.arrow.right") { CompareView() }
                ThemeLinkRow(title: "Séances sport", icon: "figure.basketball") { SportHistoryView() }
                MetricLinkRow(id: "cmj", title: "Courbe du CMJ", icon: "chart.line.uptrend.xyaxis")
            }
            .padding()
        }
        .themed(.performance)
        .navigationTitle("Performance")
        .navigationDestination(isPresented: $launchTest) { TestDetailView(kind: .cmj) }
        .sheet(isPresented: $showTests) { TestsView() }
        .sheet(isPresented: $showAtelier) { AtelierView() }
    }
}

/// Pull the lever all the way down to launch a jump test
struct JumpLever: View {
    let action: () -> Void
    @State private var pull: CGFloat = 0
    @State private var notch = 0
    @Environment(\.luxMetal) private var metal
    private let travel: CGFloat = 120

    var body: some View {
        HStack(spacing: 20) {
            ZStack(alignment: .top) {
                RecessedWell(shape: Capsule()).frame(width: 18, height: travel + 50)
                Capsule().fill(metal.glowGradient).frame(width: 4, height: max(0, pull))
                    .shadow(color: metal.glow, radius: 4).offset(y: 25)
                ZStack {
                    BrushedMetal().clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(metal.rim, lineWidth: 0.7)
                    Capsule().fill(metal.ink.opacity(0.6)).frame(width: 24, height: 1.5)
                }
                .frame(width: 56, height: 40)
                .shadow(color: .black.opacity(0.7), radius: 6, y: 4)
                .offset(y: pull)
                .gesture(
                    DragGesture()
                        .onChanged { g in
                            pull = min(travel, max(0, g.translation.height))
                            let n = Int(pull / (travel / 6))
                            if n != notch { notch = n }
                        }
                        .onEnded { _ in
                            if pull >= travel - 2 {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                action()
                            }
                            withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) { pull = 0 }
                            notch = 0
                        }
                )
            }
            .frame(width: 60, height: travel + 50)
            VStack(alignment: .leading, spacing: 6) {
                Text("Test de saut").luxLabel()
                Text(pull >= travel - 2 ? "Lâche pour lancer" : "Tire le levier jusqu'en bas")
                    .font(.system(size: 18, weight: .light)).foregroundStyle(Theme.platinum)
                Text("Mesure par la ceinture à 200 Hz, ou en vidéo au ralenti")
                    .font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.8))
            }
            Spacer(minLength: 0)
        }
        .tintCard()
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.7), trigger: notch)
    }
}
