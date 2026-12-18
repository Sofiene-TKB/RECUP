import SwiftUI
import Charts

/// Study of your breathing: today's curve, night vs day, regularity, and a guided session.
struct RespirationView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var polar: PolarService
    @State private var today: [MinuteRecord] = []

    private var values: [Double] { today.compactMap { $0.br } }

    var body: some View {
        let catalog = Metrics.catalog(engine: engine, tests: tests)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text(polar.lastMinute?.br.map { String(format: "%.1f", $0) } ?? "--")
                        .font(.system(size: 52, weight: .light, design: .default))
                        .contentTransition(.numericText())
                    Text("resp/min").foregroundStyle(.secondary)
                    Spacer()
                    Text("dernière minute\nau repos").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label("Aujourd'hui", systemImage: "wind").font(.system(size: 16, weight: .regular))
                    if values.count < 3 {
                        Text("La respiration se mesure quand tu es immobile (assis, allongé). Reste calme quelques minutes avec la ceinture.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Chart(today.filter { $0.br != nil }) { m in
                            PointMark(x: .value("Heure", m.date), y: .value("resp/min", m.br ?? 0))
                                .foregroundStyle(Theme.speed)
                                .symbolSize(16)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .frame(height: 170)
                    }
                }
                .tintCard(Theme.speed)

                study

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(["respNight", "respDay"], id: \.self) { id in
                        if let def = catalog.first(where: { $0.id == id }) {
                            NavigationLink { MetricDetailView(def: def) } label: { MetricTile(def: def) }
                                .buttonStyle(PressableStyle())
                        }
                    }
                }

                NavigationLink { BreathingSessionView() } label: {
                    HStack {
                        Image(systemName: "lungs.fill").font(.title2).foregroundStyle(Theme.recovery)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Séance de respiration guidée").font(.system(size: 16, weight: .regular))
                            Text("Respire au rythme du cercle et regarde ta VFC monter en direct.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                    .tintCard(Theme.recovery)
                }
                .buttonStyle(PressableStyle())

                Text("La respiration est mesurée par les mouvements de ta poitrine (ceinture) quand tu es immobile, et la nuit aussi par les variations de ton rythme cardiaque. Suivi sportif, pas un examen médical.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Respiration")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
    }

    private var study: some View {
        let v = values
        let mean = v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
        let sd: Double? = mean.map { m in (v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(max(v.count, 1))).squareRoot() }
        let night = engine.lastNight?.resp
        let normal = engine.loads.suffix(30).compactMap { $0.respRest }
        let normalMean = normal.isEmpty ? nil : normal.reduce(0, +) / Double(normal.count)
        let slow = v.isEmpty ? nil : Double(v.filter { $0 < 10 }.count) / Double(v.count) * 100
        return VStack(alignment: .leading, spacing: 8) {
            Label("Étude", systemImage: "magnifyingglass").font(.system(size: 16, weight: .regular))
            StatRow(label: "Moyenne au repos aujourd'hui", value: mean.map { String(format: "%.1f resp/min", $0) } ?? "--")
            StatRow(label: "Ta normale (30 jours)", value: normalMean.map { String(format: "%.1f resp/min", $0) } ?? "--")
            StatRow(label: "Pendant le sommeil", value: night.map { String(format: "%.1f resp/min", $0) } ?? "--")
            StatRow(label: "Régularité", value: regularity(mean: mean, sd: sd))
            StatRow(label: "Moments en respiration lente (< 10/min)", value: slow.map { String(format: "%.0f %%", $0) } ?? "--")
            if let m = mean, let nm = normalMean, abs(m - nm) >= 2 {
                Text(m > nm ? "Tu respires plus vite que d'habitude aujourd'hui : fatigue, stress ou effort récent ?"
                            : "Tu respires plus lentement que d'habitude : signe de calme et de bonne récupération.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .tintCard(Theme.speed)
    }

    private func regularity(mean: Double?, sd: Double?) -> String {
        guard let m = mean, let s = sd, m > 0 else { return "--" }
        let cv = s / m
        if cv < 0.1 { return "Très régulière" }
        if cv < 0.2 { return "Régulière" }
        return "Variable"
    }

    private func load() {
        let start = Calendar.current.startOfDay(for: Date())
        DataStore.shared.flush()
        DispatchQueue.global(qos: .userInitiated).async {
            let m = DataStore.shared.minutes(from: start, to: Date())
            DispatchQueue.main.async { today = m }
        }
    }
}

/// Paced breathing (cardiac coherence): breathe with the circle, watch heart rate and HRV live.
struct BreathingSessionView: View {
    @EnvironmentObject var polar: PolarService

    @State private var rate: Double = 6          // breaths per minute
    @State private var duration: Double = 5      // minutes
    @State private var running = false
    @State private var start = Date()
    @State private var now = Date()
    @State private var firstRMSSD: Double?
    @State private var samples: [Double] = []
    @State private var finished = false
    private let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private var elapsed: Double { now.timeIntervalSince(start) }
    private var cycle: Double { 60 / rate }
    private var phase: Double { (elapsed.truncatingRemainder(dividingBy: cycle)) / cycle }   // 0…1
    private var inhaling: Bool { phase < 0.5 }
    private var scale: Double {
        let p = inhaling ? phase * 2 : (1 - phase) * 2
        return 0.45 + 0.55 * (0.5 - 0.5 * cos(p * .pi))
    }

    var body: some View {
        VStack(spacing: 22) {
            HStack(spacing: 24) {
                live("FC", polar.currentHR.map { "\($0)" } ?? "--", "bpm", Theme.heart)
                live("VFC (30 s)", polar.liveRMSSD.map { "\(Int($0))" } ?? "--", "ms", Theme.recovery)
            }

            ZStack {
                Circle().fill(Theme.recovery.opacity(0.12)).frame(width: 260, height: 260)
                Circle()
                    .fill(RadialGradient(colors: [Theme.recovery.opacity(0.9), Theme.speed.opacity(0.6)],
                                         center: .center, startRadius: 10, endRadius: 140))
                    .frame(width: 260, height: 260)
                    .scaleEffect(running ? scale : 0.45)
                Text(running ? (inhaling ? "Inspire" : "Expire") : (finished ? "Terminé" : "Prêt"))
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(.white)
            }
            .sensoryFeedback(.impact(weight: .light), trigger: running ? inhaling : false)

            if running {
                Text(String(format: "%d:%02d restantes", Int(max(0, duration * 60 - elapsed)) / 60, Int(max(0, duration * 60 - elapsed)) % 60))
                    .monospacedDigit().foregroundStyle(.secondary)
                Button("Arrêter") { stop() }.buttonStyle(ChromeButtonStyle())
            } else if finished {
                resultView
                Button("Recommencer") { finished = false }.buttonStyle(ChromeButtonStyle())
            } else {
                LuxSlider(value: $rate, range: 4...10, step: 0.5, label: "Rythme", unit: "resp/min", digits: 1)
                LuxSlider(value: $duration, range: 1...20, step: 1, label: "Durée", unit: "min")
                Button {
                    start = Date(); now = start
                    firstRMSSD = polar.liveRMSSD
                    samples = []
                    running = true
                } label: {
                    Label("Commencer", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(GoldButtonStyle())
                .controlSize(.large)
                .disabled(polar.currentHR == nil)
                if polar.currentHR == nil {
                    Text("Mets la ceinture pour voir ton cœur réagir.").font(.caption).foregroundStyle(.secondary)
                }
                Text("6 respirations par minute (5 s pour inspirer, 5 s pour expirer) est le rythme classique de la cohérence cardiaque.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding()
        .luxScreen()
        .navigationTitle("Respiration guidée")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(timer) { t in
            guard running else { return }
            now = t
            if let r = polar.liveRMSSD, Int(elapsed * 20) % 20 == 0 { samples.append(r) }
            if elapsed >= duration * 60 { stop() }
        }
        .onDisappear { running = false }
    }

    private var resultView: some View {
        let last = samples.suffix(max(1, samples.count / 4))
        let end = last.isEmpty ? nil : last.reduce(0, +) / Double(last.count)
        return VStack(spacing: 6) {
            if let a = firstRMSSD, let b = end {
                Text(String(format: "VFC : %.0f → %.0f ms", a, b)).font(.title3.weight(.medium))
                Text(b > a ? "Ton système parasympathique s'est activé : bien joué." : "Pas de hausse cette fois : réessaie plus détendu, épaules relâchées.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            } else {
                Text("Séance terminée.").font(.title3.weight(.medium))
            }
        }
    }

    private func stop() {
        running = false
        finished = true
        let minutes = (elapsed / 60).rounded()
        if minutes >= 1 {
            LogStore.shared.add(LogEntry(type: .mindful, date: start, values: ["min": minutes], note: "Respiration guidée"))
            TimelineStore.shared.add(TimelineEvent(kind: .session, date: start, title: "Respiration guidée",
                                                   detail: "\(Int(minutes)) min à \(Fmt.num(rate)) resp/min"))
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func live(_ title: String, _ value: String, _ unit: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 34, weight: .light, design: .default)).foregroundStyle(color)
                    .contentTransition(.numericText())
                Text(unit).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
