import SwiftUI
import Charts

struct TestsView: View {
    @EnvironmentObject var tests: TestStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    goalCard
                    ForEach(TestGroup.allCases) { group in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(group.title).font(.title3.weight(.medium))
                            ForEach(TestKind.allCases.filter { $0.group == group }) { kind in
                                NavigationLink { TestDetailView(kind: kind) } label: { TestRow(kind: kind) }
                                    .buttonStyle(PressableStyle())
                            }
                        }
                    }
                }
                .padding()
            }
            .luxScreen()
            .navigationTitle("Tests")
        }
    }

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "target").foregroundStyle(Theme.jump)
                Text("Objectif détente").font(.system(size: 16, weight: .regular))
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(tests.best(.cmj, key: "h").map { String(format: "%.1f", $0) } ?? "--")
                    .font(.system(size: 40, weight: .light, design: .default))
                Text("cm record CMJ").foregroundStyle(.secondary)
                Spacer()
                if let a = tests.best(.approach, key: "h") {
                    VStack(alignment: .trailing) {
                        Text(String(format: "%.1f cm", a)).font(.system(size: 16, weight: .regular))
                        Text("avec élan").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if let fv = tests.latest(.fvJump), let ratio = fv.values["ratio"] {
                Text(String(format: "Profil F-V : %.0f %% de l'optimal · ", ratio) + (ratio < 90 ? "travaille la force" : ratio > 110 ? "travaille la vitesse" : "équilibré"))
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Fais le profil force-vitesse pour savoir quoi travailler en priorité.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .tintCard(Theme.jump)
    }
}

struct TestRow: View {
    @EnvironmentObject var tests: TestStore
    let kind: TestKind

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: kind.icon)
                .font(.title3)
                .foregroundStyle(kind.group.color)
                .frame(width: 44, height: 44)
                .background(Circle().fill(kind.group.color.opacity(0.15)))
            VStack(alignment: .leading, spacing: 3) {
                Text(kind.title).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                if let r = tests.latest(kind) {
                    Text("\(kind.format(r)) · \(Fmt.day(r.date))").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Jamais fait").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding(12)
        .background(SmokedGlass(radius: 18))
    }
}

struct TestDetailView: View {
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var engine: AnalysisEngine
    let kind: TestKind
    @State private var running = false

    var body: some View {
        let history = tests.history(kind)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(kind.summary).font(.subheadline).foregroundStyle(.secondary)

                Button {
                    running = true
                } label: {
                    Label("Faire le test", systemImage: "play.fill")
                        .font(.system(size: 16, weight: .regular))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(GoldButtonStyle())
                .tint(kind.group.color)
                .controlSize(.large)

                if let last = history.last {
                    ResultCard(result: last)
                }

                if history.count >= 1, let def = Metrics.catalog(engine: engine, tests: tests).first(where: { $0.id == metricId }) {
                    NavigationLink { MetricDetailView(def: def) } label: {
                        HStack {
                            Image(systemName: "chart.xyaxis.line").foregroundStyle(kind.group.color)
                            Text("Progression (7 j → 1 an)").font(.subheadline.weight(.medium))
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                        .tintCard(kind.group.color)
                    }
                    .buttonStyle(PressableStyle())
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label("Protocole", systemImage: "list.bullet.clipboard").font(.system(size: 16, weight: .regular))
                    Text(TestProtocols.text(kind)).font(.subheadline).foregroundStyle(.secondary)
                }
                .tintCard(kind.group.color)

                if !history.isEmpty {
                    Text("Historique").font(.system(size: 16, weight: .regular))
                    ForEach(history.reversed()) { r in
                        HStack {
                            Text(Fmt.day(r.date)).font(.subheadline)
                            Text(r.method).font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Text(kind.format(r)).font(.subheadline.weight(.medium))
                        }
                        .padding(.vertical, 6)
                        .contextMenu {
                            Button("Supprimer", role: .destructive) { withAnimation { tests.delete(r) } }
                        }
                    }
                    Text("Appui long sur une ligne pour la supprimer.").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $running) {
            NavigationStack { TestRunner(kind: kind) }
        }
    }

    private var metricId: String {
        switch kind {
        case .cmj: return "cmj"
        case .sj: return "sj"
        case .approach: return "approach"
        case .dropJump: return "rsi"
        case .fvJump: return "pmax"
        case .sprint: return "t30"
        case .ruffier: return "ruffier"
        case .cooper: return "cooper"
        case .braking: return "decel"
        }
    }
}

/// Shows every value of one result, plus the F-V chart when relevant
struct ResultCard: View {
    let result: TestResult

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Dernier résultat").font(.system(size: 16, weight: .regular))
                Spacer()
                Text(Fmt.day(result.date)).font(.caption).foregroundStyle(.secondary)
            }
            Text(result.kind.format(result))
                .font(.system(size: 38, weight: .light, design: .default))
                .foregroundStyle(result.kind.group.color)
            ForEach(TestDisplay.rows(result), id: \.0) { row in
                StatRow(label: row.0, value: row.1)
            }
            if result.kind == .fvJump, let p = TestDisplay.profile(from: result) {
                FVChart(profile: p).frame(height: 240)
                Text(p.orientation).font(.system(size: 16, weight: .regular))
                Text(p.advice).font(.subheadline).foregroundStyle(.secondary)
            }
            if result.kind == .ruffier, let r = result.values["ruffier"] {
                Text("Niveau : \(Biomech.ruffierLabel(r))").font(.subheadline.weight(.medium))
            }
        }
        .tintCard(result.kind.group.color)
    }
}

enum TestDisplay {
    static func rows(_ r: TestResult) -> [(String, String)] {
        let v = r.values
        func f(_ k: String, _ fmt: String) -> String? { v[k].map { String(format: fmt, $0) } }
        var out: [(String, String)] = []
        func add(_ label: String, _ value: String?) { if let value = value { out.append((label, value)) } }
        switch r.kind {
        case .cmj, .sj:
            add("Hauteur", f("h", "%.1f cm"))
            add("Temps de vol", f("flight", "%.0f ms"))
            add("Essais", f("attempts", "%.0f"))
        case .approach:
            add("Hauteur", f("h", "%.1f cm"))
            add("Vitesse d'élan", f("vh", "%.2f m/s"))
            add("Gain vs CMJ", f("ratio", "× %.2f"))
            add("Conversion élan → vertical", f("conv", "%.0f %%"))
        case .dropJump:
            add("RSI", f("rsi", "%.2f"))
            add("Hauteur", f("h", "%.1f cm"))
            add("Temps de contact", f("contact", "%.0f ms"))
            add("Hauteur de chute", f("box", "%.0f cm"))
        case .fvJump:
            add("F0", f("F0", "%.1f N/kg"))
            add("V0", f("V0", "%.2f m/s"))
            add("Pmax", f("Pmax", "%.1f W/kg"))
            add("Pente actuelle", f("Sfv", "%.1f"))
            add("Pente optimale", f("SfvOpt", "%.1f"))
            add("Profil / optimal", f("ratio", "%.0f %%"))
            add("Déficit (FVimb)", f("FVimb", "%.0f %%"))
            add("Qualité (R²)", f("r2", "%.2f"))
        case .sprint:
            add("30 m", f("t30", "%.2f s"))
            add("10 m", f("t10", "%.2f s"))
            add("Vitesse max", f("vmax", "%.2f m/s"))
            add("F0 horizontale", f("F0", "%.1f N/kg"))
            add("V0", f("V0", "%.2f m/s"))
            add("Pmax", f("Pmax", "%.1f W/kg"))
        case .ruffier:
            add("Indice de Ruffier", f("ruffier", "%.1f"))
            add("Indice de Dickson", f("dickson", "%.1f"))
            add("FC repos (P0)", f("p0", "%.0f bpm"))
            add("FC après effort (P1)", f("p1", "%.0f bpm"))
            add("FC après 1 min (P2)", f("p2", "%.0f bpm"))
        case .cooper:
            add("VO2max", f("vo2", "%.1f ml/kg/min"))
            add("Distance", f("dist", "%.0f m"))
            add("FC max mesurée", f("hrMax", "%.0f bpm"))
            add("FC moyenne", f("hrAvg", "%.0f bpm"))
        case .braking:
            add("Décélération", f("decel", "%.1f m/s²"))
            add("En g", f("g", "%.2f g"))
            add("Vitesse d'entrée", f("v", "%.2f m/s"))
            add("Temps d'arrêt", f("stopTime", "%.2f s"))
            add("Distance d'arrêt", f("stopDist", "%.2f m"))
        }
        return out
    }

    static func profile(from r: TestResult) -> Biomech.FVProfile? {
        let jumps = r.series.compactMap { s -> (load: Double, height: Double)? in
            s.count >= 2 ? (s[0], s[1]) : nil
        }
        let mass = r.values["mass"] ?? Prefs.massKg
        let hpo = r.values["hPO"] ?? Prefs.hPO
        return Biomech.jumpProfile(jumps: jumps, mass: mass, hPO: hpo)
    }
}

/// Force (y) versus velocity (x): your measured line and the optimal line for the same Pmax
struct FVChart: View {
    let profile: Biomech.FVProfile

    var body: some View {
        let optF0 = 2 * (profile.Pmax * -profile.SfvOpt).squareRoot()
        let optV0 = 2 * (profile.Pmax / -profile.SfvOpt).squareRoot()
        Chart {
            LineMark(x: .value("Vitesse", 0.0), y: .value("Force", profile.F0), series: .value("Profil", "Ton profil"))
                .foregroundStyle(Theme.power)
            LineMark(x: .value("Vitesse", profile.V0), y: .value("Force", 0.0), series: .value("Profil", "Ton profil"))
                .foregroundStyle(Theme.power)
            LineMark(x: .value("Vitesse", 0.0), y: .value("Force", optF0), series: .value("Profil", "Optimal"))
                .foregroundStyle(Theme.good)
                .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
            LineMark(x: .value("Vitesse", optV0), y: .value("Force", 0.0), series: .value("Profil", "Optimal"))
                .foregroundStyle(Theme.good)
                .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
            ForEach(Array(profile.points.enumerated()), id: \.offset) { _, p in
                PointMark(x: .value("Vitesse", p.v), y: .value("Force", p.f))
                    .foregroundStyle(Color.white)
                    .symbolSize(60)
            }
            PointMark(x: .value("Vitesse", profile.V0 / 2), y: .value("Force", profile.F0 / 2))
                .foregroundStyle(Theme.jump)
                .symbolSize(90)
                .annotation(position: .topTrailing) {
                    Text(String(format: "Pmax %.1f W/kg", profile.Pmax)).font(.caption2.weight(.medium))
                }
        }
        .chartXAxisLabel("Vitesse (m/s)")
        .chartYAxisLabel("Force (N/kg)")
        .chartLegend(position: .bottom)
    }
}

enum TestProtocols {
    static func text(_ k: TestKind) -> String {
        switch k {
        case .cmj:
            return "Échauffe-toi 10 minutes. Mains sur les hanches du début à la fin. Descends à la profondeur que tu veux puis saute le plus haut possible. En l'air, garde les jambes tendues ; atterris sur l'avant des pieds, jambes encore tendues au contact. 3 essais avec 1 minute de repos : l'app garde le meilleur."
        case .sj:
            return "Position accroupie, genoux à 90°, mains sur les hanches. Tiens 2 secondes sans bouger, puis saute le plus haut possible sans redescendre avant. Même atterrissage que le CMJ. 3 essais."
        case .approach:
            return "Prends 3 à 5 pas d'élan et saute le plus haut possible, toujours avec le même appel. Pour mesurer la conversion élan → hauteur, pose deux repères au sol (par exemple à 3 m d'écart) juste avant ta zone d'appel, et filme de profil au ralenti. Fais aussi un CMJ le même jour pour comparer."
        case .dropJump:
            return "Monte sur une marche ou un banc stable de 30 à 40 cm. Laisse-toi tomber (ne saute pas vers le bas), mains sur les hanches, et dès que tu touches le sol rebondis le plus vite et le plus haut possible. Objectif : contact court et saut haut. 3 essais."
        case .fvJump:
            return "Squat jumps (genoux à 90°, mains sur les hanches) avec un sac à dos de plus en plus lourd et bien serré : 0 kg, puis par exemple +10, +20 et +30 kg (bouteilles d'eau : 1 L = 1 kg), jusqu'à environ 10 cm de saut, en restant prudent. 2 essais par charge, garde le meilleur. Renseigne d'abord ton poids, ta longueur de jambe et ta hauteur accroupie dans Réglages › Corps : la précision du profil en dépend."
        case .sprint:
            return "Place des plots à 0, 5, 10, 20 et 30 m. Pose l'iPhone fixe sur le côté, à 15–20 m de la piste, à hauteur des 15 m, pour voir tous les plots. Départ debout, pied avant sur la ligne. Marque l'image du premier mouvement, puis le passage de ton buste à chaque plot. Tu peux aussi saisir des temps de chronos. Renseigne poids et taille dans Réglages › Corps."
        case .ruffier:
            return "Avec la ceinture. 1) Reste allongé ou assis au calme 1 minute. 2) Fais 30 squats complets en 45 secondes en suivant le rythme. 3) Allonge-toi immédiatement : l'app mesure ta FC juste après, puis 1 minute plus tard. Tout est automatique."
        case .cooper:
            return "Sur une piste ou un parcours mesuré, cours la plus grande distance possible en 12 minutes. Garde la ceinture : l'app enregistre ta FC max et moyenne. À la fin, saisis la distance parcourue."
        case .braking:
            return "Pose deux repères A et B espacés de 3 m. Sprinte sur environ 15 m : dès que ton buste passe B, freine pour t'arrêter le plus vite possible en restant équilibré (comme avant un appel de saut). Filme de profil au ralenti et marque : passage en A, passage en B, arrêt complet. Plus la décélération est haute, mieux tu sais convertir ta vitesse."
        }
    }
}
