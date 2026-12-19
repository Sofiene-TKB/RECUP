import SwiftUI
import Charts

enum SleepStage: String, CaseIterable {
    case wake = "Éveil", rem = "Paradoxal", light = "Léger", deep = "Profond"

    init?(code: Character) {
        switch code {
        case "W": self = .wake
        case "R": self = .rem
        case "L": self = .light
        case "D": self = .deep
        default: return nil
        }
    }

    var color: Color {
        switch self {
        case .wake: return Theme.activity
        case .rem: return Theme.decel
        case .light: return Theme.speed
        case .deep: return Theme.sleep
        }
    }
}

struct StageSegment: Identifiable {
    let id = UUID()
    let stage: SleepStage
    let start: Date
    let end: Date
}

struct NightView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @State private var selectedKey: String = ""
    @State private var minutes: [MinuteRecord] = []

    private var selected: NightSummary? {
        engine.nights.first(where: { $0.key == selectedKey }) ?? engine.nights.last
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if engine.nights.isEmpty {
                    Text("Porte la ceinture la nuit avec l'accéléromètre activé : la nuit sera détectée automatiquement au réveil.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .tintCard(Theme.sleep)
                } else if let n = selected {
                    Picker("Nuit", selection: $selectedKey) {
                        ForEach(engine.nights.reversed()) { night in
                            Text("Nuit du " + Fmt.day(night.date)).tag(night.key)
                        }
                    }
                    .pickerStyle(.menu)

                    scoreCard(n)
                    stagesCard(n)
                    heartCard(n)
                    hrChart(n)
                }
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Nuit")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { loadSelected() }
        .onChange(of: selectedKey) { _, _ in loadSelected() }
    }

    // MARK: Cards

    private func scoreCard(_ n: NightSummary) -> some View {
        HStack(spacing: 20) {
            BigRing(value: Double(n.sleepScore ?? 0) / 100, color: Theme.sleep,
                    label: n.sleepScore.map { "\($0)" } ?? "--", size: 120)
            VStack(alignment: .leading, spacing: 6) {
                Text("Score de sommeil").font(.subheadline).foregroundStyle(.secondary)
                Text(n.sleepScore.map { sleepScoreLabel($0) } ?? "--").font(.system(size: 22, weight: .light))
                Text(Fmt.hours(n.sleepHours) + " · " + Fmt.time(n.startDate) + " → " + Fmt.time(n.endDate))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .tintCard(Theme.sleep)
    }

    private func segments(_ n: NightSummary) -> [StageSegment] {
        guard let h = n.hypno, !h.isEmpty else { return [] }
        var out: [StageSegment] = []
        var runStart = 0
        let chars = Array(h)
        for i in 1...chars.count {
            if i == chars.count || chars[i] != chars[runStart] {
                if let st = SleepStage(code: chars[runStart]) {
                    out.append(StageSegment(stage: st,
                                            start: Date(timeIntervalSince1970: n.start + Double(runStart) * 60),
                                            end: Date(timeIntervalSince1970: n.start + Double(i) * 60)))
                }
                runStart = i
            }
        }
        return out
    }

    private func stagesCard(_ n: NightSummary) -> some View {
        let deep = n.deepMin ?? 0, rem = n.remMin ?? 0, light = n.lightMin ?? 0, wake = n.awakeMin
        let total = max(deep + rem + light + wake, 1)
        return VStack(alignment: .leading, spacing: 12) {
            Label("Phases de sommeil", systemImage: "chart.bar.xaxis").font(.system(size: 16, weight: .regular))
            let segs = segments(n)
            if segs.isEmpty {
                Text("Phases indisponibles pour cette nuit.").font(.caption).foregroundStyle(.secondary)
            } else {
                Chart(segs) { s in
                    RectangleMark(xStart: .value("Début", s.start), xEnd: .value("Fin", s.end),
                                  y: .value("Phase", s.stage.rawValue))
                        .foregroundStyle(s.stage.color)
                        .cornerRadius(3)
                }
                .chartYScale(domain: SleepStage.allCases.map { $0.rawValue })
                .chartXAxis { AxisMarks(values: .stride(by: .hour)) { _ in AxisGridLine(); AxisValueLabel(format: .dateTime.hour()) } }
                .frame(height: 170)
            }

            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach([(SleepStage.deep, deep), (.light, light), (.rem, rem), (.wake, wake)], id: \.0) { st, v in
                        RoundedRectangle(cornerRadius: 4)
                            .fill(st.color)
                            .frame(width: max(2, geo.size.width * CGFloat(v) / CGFloat(total)))
                    }
                }
            }
            .frame(height: 12)

            ForEach([(SleepStage.deep, deep), (.light, light), (.rem, rem), (.wake, wake)], id: \.0) { st, v in
                HStack {
                    Circle().fill(st.color).frame(width: 10, height: 10)
                    Text(st.rawValue).font(.subheadline)
                    Spacer()
                    Text("\(v / 60) h \(String(format: "%02d", v % 60))").font(.subheadline.weight(.medium))
                    Text("\(Int((Double(v) / Double(total) * 100).rounded())) %")
                        .font(.caption).foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
                }
            }
            Text("Phases estimées à partir de ton cœur et de tes mouvements, comme sur une montre : ce n'est pas un examen du sommeil en laboratoire.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .tintCard(Theme.sleep)
    }

    private func heartCard(_ n: NightSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Cœur, système nerveux, respiration", systemImage: "waveform.path.ecg").font(.system(size: 16, weight: .regular))
            StatRow(label: "VFC nocturne (RMSSD)", value: n.rmssd.map { "\(Int($0)) ms" } ?? "--")
            StatRow(label: "FC au repos", value: n.rhr.map { "\(Int($0.rounded())) bpm" } ?? "--")
            StatRow(label: "FC moyenne en dormant", value: n.avgHr.map { "\(Int($0.rounded())) bpm" } ?? "--")
            StatRow(label: "Respiration", value: n.resp.map { String(format: "%.1f resp/min", $0) } ?? "--")
            if let src = n.respSource {
                Text("Respiration mesurée par les \(src).").font(.caption2).foregroundStyle(.secondary)
            }
            StatRow(label: "Réveils", value: "\(n.wakeBouts ?? 0) (\(n.awakeMin) min)")
            if n.missingMin > 0 { StatRow(label: "Sans signal", value: "\(n.missingMin) min") }
            StatRow(label: "Qualité du signal", value: "\(Int(n.quality * 100)) %")
        }
        .tintCard(Theme.recovery)
    }

    private func hrChart(_ n: NightSummary) -> some View {
        let points = minutes.filter { $0.hr != nil && $0.t >= n.start && $0.t < n.end }
        let resp = minutes.filter { $0.br != nil && $0.t >= n.start && $0.t < n.end }
        return VStack(alignment: .leading, spacing: 8) {
            Label("Fréquence cardiaque", systemImage: "heart.fill").font(.system(size: 16, weight: .regular))
            if points.isEmpty {
                Text("Chargement…").font(.caption).foregroundStyle(.secondary)
            } else {
                Chart(points) { m in
                    LineMark(x: .value("Heure", m.date), y: .value("FC", m.hr ?? 0))
                        .foregroundStyle(Theme.heart)
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 150)
            }
            if !resp.isEmpty {
                Label("Respiration", systemImage: "wind").font(.system(size: 16, weight: .regular)).padding(.top, 6)
                Chart(resp) { m in
                    PointMark(x: .value("Heure", m.date), y: .value("resp/min", m.br ?? 0))
                        .foregroundStyle(Theme.speed)
                        .symbolSize(12)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 120)
            }
        }
        .tintCard(Theme.heart)
    }

    private func loadSelected() {
        guard let n = selected else { return }
        if selectedKey.isEmpty { selectedKey = n.key }
        let from = Date(timeIntervalSince1970: n.start - 600)
        let to = Date(timeIntervalSince1970: n.end + 600)
        DispatchQueue.global(qos: .userInitiated).async {
            let mins = DataStore.shared.minutes(from: from, to: to)
            DispatchQueue.main.async { self.minutes = mins }
        }
    }
}
