import SwiftUI

struct TodayView: View {
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var recaps: RecapEngine

    var body: some View {
        let catalog = Metrics.catalog(engine: engine, tests: tests)
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let exp = Provisioning.expiration, exp.timeIntervalSinceNow < 3 * 86400 {
                        ExpiryBanner(date: exp)
                    }
                    BeltPill()
                    HeroReadiness(catalog: catalog)
                    CoachTeaser()
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(["hrv", "rhr", "sleep", "load", "cmj", "vo2rest"], id: \.self) { id in
                            if let def = catalog.first(where: { $0.id == id }) {
                                NavigationLink { MetricDetailView(def: def) } label: { MetricTile(def: def) }
                                    .buttonStyle(PressableStyle())
                            }
                        }
                    }
                    if engine.lastNight != nil {
                        NavigationLink { NightView() } label: {
                            HStack {
                                Image(systemName: "moon.stars.fill").foregroundStyle(Theme.sleep)
                                Text("Détail de la nuit").font(.headline)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                            .tintCard(Theme.sleep)
                        }
                        .buttonStyle(PressableStyle())
                    }
                    ResilienceCard()
                    Text("Indicateurs de forme pour le sport, pas un outil médical.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized)
            .refreshable { engine.refresh() }
        }
    }
}

struct ExpiryBanner: View {
    let date: Date
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text("La signature expire le \(date.formatted(date: .abbreviated, time: .shortened)). Renouvelle-la dans SideStore.")
                .font(.footnote)
        }
        .tintCard(.orange)
    }
}

/// Compact belt status: live heart, signal, battery, pause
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
                        .font(.system(size: 28, weight: .bold, design: .rounded))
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
                        Text("· \(b) %").font(.caption).foregroundStyle(b > 20 ? Color.secondary : Color.orange)
                    }
                }
            }
            Spacer()
            if Prefs.deviceId != nil {
                if pausedUntil > Date().timeIntervalSince1970 {
                    Button { SignalGuard.shared.resume() } label: {
                        Label("Reprendre", systemImage: "play.fill").font(.caption.bold())
                    }
                    .buttonStyle(.bordered)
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

struct HeroReadiness: View {
    @EnvironmentObject var engine: AnalysisEngine
    let catalog: [MetricDef]

    var body: some View {
        let def = catalog.first(where: { $0.id == "readiness" })
        VStack(spacing: 14) {
            if let r = engine.readiness {
                HStack(spacing: 20) {
                    BigRing(value: Double(r.score) / 100, color: readinessColor(r.score), label: "\(r.score)", size: 130)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Forme du matin").font(.subheadline).foregroundStyle(.secondary)
                        Text(r.label).font(.title2.bold())
                        if r.calibrating {
                            Text("Calibrage \(r.nightsUsed)/7 nuits").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 10) {
                    miniStat("VFC", engine.lastNight?.rmssd.map { "\(Int($0)) ms" } ?? "--",
                             r.hrvDeltaPct.map { Fmt.signed($0, unit: " %") }, Theme.recovery)
                    miniStat("FC repos", engine.lastNight?.rhr.map { "\(Int($0.rounded()))" } ?? "--",
                             r.rhrDelta.map { Fmt.signed($0, unit: " bpm", digits: 1) }, Theme.heart)
                    miniStat("Sommeil", Fmt.hours(r.sleepHours), nil, Theme.sleep)
                }
            } else {
                HStack(spacing: 16) {
                    BigRing(value: 0, color: .gray, label: "--", size: 110)
                    Text(engine.lastNight?.key == DayKey.key(Date())
                         ? "Nuit détectée, mais pas assez de battements propres pour la VFC."
                         : "Porte la ceinture cette nuit : ton score s'affichera au réveil.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if let def = def {
                NavigationLink { MetricDetailView(def: def) } label: {
                    Label("Historique", systemImage: "chart.xyaxis.line").font(.footnote.bold())
                }
            }
        }
        .tintCard(engine.readiness.map { readinessColor($0.score) } ?? .gray)
    }

    private func miniStat(_ title: String, _ value: String, _ delta: String?, _ color: Color) -> some View {
        VStack(spacing: 3) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.subheadline.bold()).foregroundStyle(color)
            Text(delta ?? " ").font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(.tertiarySystemBackground).opacity(0.6)))
    }
}

struct CoachTeaser: View {
    @EnvironmentObject var recaps: RecapEngine

    var body: some View {
        NavigationLink { CoachView() } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "sparkles").foregroundStyle(Theme.speed)
                    Text("Coach").font(.headline)
                    Spacer()
                    if recaps.generating.contains(.day) { ProgressView() }
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
                Text(recaps.latest(.day)?.text ?? "Ton récap du jour apparaîtra ici.")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
            }
            .tintCard(Theme.speed)
        }
        .buttonStyle(PressableStyle())
    }
}

struct ResilienceCard: View {
    @EnvironmentObject var engine: AnalysisEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "shield.lefthalf.filled").foregroundStyle(Theme.decel)
                Text("Résilience").font(.headline)
                Spacer()
                if let r = engine.resilience {
                    Text(r.label).font(.headline).foregroundStyle(resilienceColor(r.label))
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
            Text(title).font(.subheadline.bold())
            Spacer()
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
    }
}
