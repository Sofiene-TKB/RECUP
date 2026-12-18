import SwiftUI
import Charts

struct NightView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @State private var selectedKey: String = ""
    @State private var minutes: [MinuteRecord] = []

    private var selected: NightSummary? {
        engine.nights.first(where: { $0.key == selectedKey }) ?? engine.nights.last
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if engine.nights.isEmpty {
                        Card("Aucune nuit", icon: "moon") {
                            Text("Porte la ceinture la nuit avec l'accéléromètre activé : la nuit sera détectée automatiquement au réveil.")
                                .font(.subheadline).foregroundColor(.secondary)
                        }
                    } else if let n = selected {
                        Picker("Nuit", selection: $selectedKey) {
                            ForEach(engine.nights.reversed()) { night in
                                Text("Nuit du " + Fmt.day(night.date)).tag(night.key)
                            }
                        }
                        .pickerStyle(.menu)

                        Card("Sommeil", icon: "bed.double") {
                            StatRow(label: "Durée", value: Fmt.hours(n.sleepHours))
                            StatRow(label: "Coucher → lever", value: "\(Fmt.time(n.startDate)) → \(Fmt.time(n.endDate))")
                            StatRow(label: "Éveils (mouvements)", value: "\(n.awakeMin) min")
                            if n.missingMin > 0 {
                                StatRow(label: "Sans signal", value: "\(n.missingMin) min")
                            }
                            StatRow(label: "Qualité du signal", value: "\(Int(n.quality * 100)) %")
                        }

                        Card("Cœur et système nerveux", icon: "waveform.path.ecg") {
                            StatRow(label: "VFC nocturne (RMSSD)", value: n.rmssd.map { "\(Int($0)) ms" } ?? "--")
                            StatRow(label: "FC au repos", value: n.rhr.map { "\(Int($0.rounded())) bpm" } ?? "--")
                            StatRow(label: "FC moyenne en dormant", value: n.avgHr.map { "\(Int($0.rounded())) bpm" } ?? "--")
                        }

                        Card("Fréquence cardiaque pendant la nuit", icon: "heart") {
                            let points = minutes.filter { $0.hr != nil }
                            if points.isEmpty {
                                Text("Chargement…").font(.caption).foregroundColor(.secondary)
                            } else {
                                Chart {
                                    RectangleMark(xStart: .value("Début", n.startDate),
                                                  xEnd: .value("Fin", n.endDate))
                                        .foregroundStyle(Color.indigo.opacity(0.12))
                                    ForEach(points) { m in
                                        LineMark(x: .value("Heure", m.date), y: .value("FC", m.hr ?? 0))
                                            .foregroundStyle(Color.red)
                                            .interpolationMethod(.monotone)
                                    }
                                }
                                .chartYAxisLabel("bpm")
                                .frame(height: 200)
                            }
                        }

                        Card("Mouvements", icon: "figure.walk") {
                            let acts = minutes.filter { $0.act != nil }
                            if acts.isEmpty {
                                Text("Pas de données d'accéléromètre.").font(.caption).foregroundColor(.secondary)
                            } else {
                                Chart {
                                    ForEach(acts) { m in
                                        BarMark(x: .value("Heure", m.date), y: .value("Activité", min(m.act ?? 0, 200)))
                                            .foregroundStyle((m.act ?? 0) >= Analysis.sleepAct ? Color.orange : Color.indigo)
                                    }
                                }
                                .frame(height: 120)
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Nuit")
            .onAppear { loadSelected() }
            .onChange(of: selectedKey) { _ in loadSelected() }
            .onChange(of: engine.nights.count) { _ in loadSelected() }
        }
    }

    private func loadSelected() {
        guard let n = selected else { return }
        if selectedKey.isEmpty { selectedKey = n.key }
        let from = Date(timeIntervalSince1970: n.start - 3600)
        let to = Date(timeIntervalSince1970: n.end + 3600)
        DispatchQueue.global(qos: .userInitiated).async {
            let mins = DataStore.shared.minutes(from: from, to: to)
            DispatchQueue.main.async { self.minutes = mins }
        }
    }
}
