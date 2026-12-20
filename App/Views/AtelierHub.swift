import SwiftUI

/// The alchemist's workshop: where you act on your nectars and prepare tomorrow
struct AtelierHub: View {
    @State private var showTests = false
    @State private var showTools = false
    @State private var showReport = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                LabApparatus(kind: .coach, level: 0.7).frame(height: 150).padding(.top, 4)
                Text("L'atelier de l'alchimiste").font(.system(size: 24, weight: .thin)).foregroundStyle(Theme.platinum)
                Text("Ici tu travailles tes nectars : comprendre ce qui les relie, simuler demain, viser plus haut.")
                    .font(.system(size: 13, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.85)).multilineTextAlignment(.center)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    station("Grimoire", "Le Coach IA et ses recettes", "book.closed") { CoachView().themed(.coach).navigationTitle("Grimoire") }
                    station("Coupe de mélange", "Le lien entre deux nectars", "wineglass") { MixingCup() }
                    station("Chaudron", "Simule ton nectar de demain", "flame") { Cauldron() }
                    station("Recettes", "Tes cibles et paliers", "scope") { RecipesView() }
                }
                LuxHeader(title: "L'établi")
                ThemeLinkRow(title: "Séance sport (basket, course…)", icon: "figure.basketball") { SportPickerView() }
                ThemeLinkRow(title: "Test orthostatique", icon: "bed.double") { OrthostaticTestView().themed(.heart) }
                ThemeLinkRow(title: "Journal du jour", icon: "book") { JournalView() }
                Button { showTests = true } label: { Text("Tous les tests physiques").frame(maxWidth: .infinity) }.buttonStyle(ChromeButtonStyle())
                Button { showTools = true } label: { Text("Instruments de calcul").frame(maxWidth: .infinity) }.buttonStyle(ChromeButtonStyle())
                Button { showReport = true } label: { Text("Rapport PDF").frame(maxWidth: .infinity) }.buttonStyle(ChromeButtonStyle())
            }
            .padding()
        }
        .themed(.coach)
        .navigationTitle("Atelier")
        .sheet(isPresented: $showTests) { TestsView() }
        .sheet(isPresented: $showTools) { AtelierView() }
        .sheet(isPresented: $showReport) { ReportSheet() }
    }

    private func station<D: View>(_ title: String, _ sub: String, _ icon: String, @ViewBuilder _ dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            VStack(alignment: .leading, spacing: 10) {
                MachinedButtonFace(icon: icon, size: 40)
                Text(title).font(.system(size: 16, weight: .light)).foregroundStyle(Theme.platinum)
                Text(sub).font(.system(size: 11, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.8)).lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
            .tintCard()
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - Daily series of each nectar (for the cup and the observatory)

enum NectarSeries {
    @MainActor
    static func daily(_ k: ThemeKind, engine: AnalysisEngine, tests: TestStore, logs: LogStore) -> [String: Double] {
        var out: [String: Double] = [:]
        switch k {
        case .recovery:
            for (key, c) in engine.chargeMap { if let v = c.score { out[key] = v } }
        case .sleep:
            for n in engine.nights where n.found { out[n.key] = Double(n.asleepMin) / 60 }
        case .heart:
            for n in engine.nights where n.found { if let r = n.rhr { out[n.key] = r } }
        case .breath:
            for d in BreathStore.shared.days.values { if let v = d.night ?? d.all { out[d.key] = v } }
        case .effort:
            for l in engine.loads { if let e = l.effort { out[l.key] = e } }
        case .performance:
            for r in tests.results where r.kind == .cmj {
                guard let h = r.values["h"] else { continue }
                let key = DayKey.key(r.date)
                out[key] = max(out[key] ?? 0, h)
            }
        case .nutrition:
            for e in logs.entries where e.type == .food {
                let key = DayKey.key(e.date)
                out[key, default: 0] += e.values["protein"] ?? 0
            }
        case .coach:
            break
        }
        return out
    }

    static func unit(_ k: ThemeKind) -> String {
        switch k {
        case .recovery: return "/100"
        case .sleep: return "h"
        case .heart: return "bpm"
        case .breath: return "/min"
        case .effort: return "/100"
        case .performance: return "cm"
        case .nutrition: return "g prot."
        case .coach: return ""
        }
    }

    static func pearson(_ a: [Double], _ b: [Double]) -> Double? {
        guard a.count == b.count, a.count >= 5 else { return nil }
        let n = Double(a.count)
        let ma = a.reduce(0, +) / n, mb = b.reduce(0, +) / n
        var sab = 0.0, saa = 0.0, sbb = 0.0
        for (x, y) in zip(a, b) { sab += (x - ma) * (y - mb); saa += (x - ma) * (x - ma); sbb += (y - mb) * (y - mb) }
        guard saa > 0, sbb > 0 else { return nil }
        return sab / (saa * sbb).squareRoot()
    }
}

// MARK: - The mixing cup

struct MixingCup: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    @State private var a: ThemeKind?
    @State private var b: ThemeKind?
    @State private var nextDay = false
    private let kinds: [ThemeKind] = [.sleep, .heart, .breath, .effort, .performance, .nutrition, .recovery]

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Touche deux nectars : ils se versent dans la coupe et révèlent leur lien sur tes 90 derniers jours.")
                    .font(.system(size: 13, weight: .light)).foregroundStyle(Theme.chrome).multilineTextAlignment(.center)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
                    ForEach(kinds) { k in
                        Button { pour(k) } label: { vial(k) }.buttonStyle(PressableStyle())
                    }
                }
                cup
                Toggle("Effet sur le lendemain", isOn: $nextDay).font(.system(size: 14, weight: .light))
                result
                if a != nil || b != nil {
                    Button("Vider la coupe") { withAnimation(.spring) { a = nil; b = nil } }.buttonStyle(ChromeButtonStyle())
                }
            }
            .padding()
        }
        .themed(.coach)
        .navigationTitle("Coupe de mélange")
        .sensoryFeedback(.impact(weight: .medium), trigger: (a?.rawValue ?? "") + (b?.rawValue ?? ""))
    }

    private func pour(_ k: ThemeKind) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
            if a == nil { a = k } else if b == nil && k != a { b = k } else { a = k; b = nil }
        }
    }

    private func vial(_ k: ThemeKind) -> some View {
        let used = k == a || k == b
        return VStack(spacing: 4) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.35), lineWidth: 1).frame(width: 24, height: 46)
                RoundedRectangle(cornerRadius: 8).fill(CelestialArt.color(k.palette.mid)).frame(width: 20, height: used ? 6 : 30).padding(.bottom, 2)
            }
            Text(k.title).font(.system(size: 10, weight: .light)).foregroundStyle(Theme.platinum).lineLimit(1).minimumScaleFactor(0.7)
        }
        .opacity(used ? 0.5 : 1)
    }

    private var cup: some View {
        ZStack {
            Path { p in
                p.move(to: CGPoint(x: 10, y: 10)); p.addQuadCurve(to: CGPoint(x: 150, y: 10), control: CGPoint(x: 80, y: 150))
            }
            .stroke(Theme.goldGradient, lineWidth: 2)
            .frame(width: 160, height: 90)
            HStack(spacing: 0) {
                Circle().fill(a.map { CelestialArt.color($0.palette.mid) } ?? .clear).frame(width: 46, height: 46).blur(radius: 6)
                Circle().fill(b.map { CelestialArt.color($0.palette.mid) } ?? .clear).frame(width: 46, height: 46).blur(radius: 6).offset(x: -14)
            }
            .offset(y: 8)
        }
        .frame(height: 100)
    }

    @ViewBuilder private var result: some View {
        if let a = a, let b = b {
            let sa = NectarSeries.daily(a, engine: engine, tests: tests, logs: logs)
            let sb = NectarSeries.daily(b, engine: engine, tests: tests, logs: logs)
            let since = DayKey.key(Date().addingTimeInterval(-90 * 86400))
            let pairs: [(Double, Double)] = sa.keys.sorted().filter { $0 >= since }.compactMap { (k: String) -> (Double, Double)? in
                let target = nextDay ? DayKey.key((DayKey.date(k) ?? Date()).addingTimeInterval(86400)) : k
                guard let x = sa[k], let y = sb[target] else { return nil }
                return (x, y)
            }
            let r = NectarSeries.pearson(pairs.map { $0.0 }, pairs.map { $0.1 })
            VStack(alignment: .leading, spacing: 8) {
                Text("\(a.nectar) + \(b.nectar)").luxLabel()
                if let r = r {
                    let strength = abs(r) >= 0.5 ? "fort" : (abs(r) >= 0.3 ? "net" : (abs(r) >= 0.15 ? "faible" : "quasi nul"))
                    Text(String(format: "Lien %@ (r = %.2f, %d jours)", strength, r, pairs.count))
                        .font(.system(size: 18, weight: .light)).foregroundStyle(Theme.platinum)
                    Text(abs(r) < 0.15
                         ? "Ces deux nectars évoluent indépendamment chez toi."
                         : "Quand ton \(a.title.lowercased()) monte, ton \(b.title.lowercased())\(nextDay ? " du lendemain" : "") a tendance à \(r > 0 ? "monter" : "baisser").")
                        .font(.system(size: 14, weight: .light)).foregroundStyle(Theme.chrome)
                    Text("Un lien n'est pas forcément une cause, mais c'est une piste à tester.")
                        .font(.system(size: 11, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.7))
                } else {
                    Text("Pas encore assez de jours en commun (il en faut au moins 5).")
                        .font(.system(size: 14, weight: .light)).foregroundStyle(Theme.chrome)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .tintCard()
        }
    }
}

// MARK: - The cauldron: simulate tomorrow's nectar

struct Cauldron: View {
    @EnvironmentObject var engine: AnalysisEngine
    @State private var sleep: Double = Prefs.sleepTarget

    var body: some View {
        let need: Double = engine.sleepDebt.needTonightMin / 60
        let f = Intelligence.forecast(charges: engine.charges, loads: engine.loads, plannedSleepH: sleep, needH: need)
        let level: Double = (f?.value ?? 50) / 100
        ScrollView {
            VStack(spacing: 20) {
                ZStack {
                    LabApparatus(kind: .recovery, level: level).frame(height: 200)
                }
                Text(f.map { "Nectar prévu demain : \(Int($0.value.rounded())) ± \(Int($0.band.rounded()))" } ?? "Il faut 5 jours de données pour prévoir demain")
                    .font(.system(size: 20, weight: .thin)).foregroundStyle(Theme.platinum)
                    .contentTransition(.numericText())
                Text(f.map { NectarGrade.names[NectarGrade.grade($0.value / 100)] } ?? "")
                    .font(.system(size: 14, weight: .light)).foregroundStyle(Theme.goldLight)
                RotaryKnob(value: $sleep, range: 4...11, step: 0.25, label: "Ingrédient : sommeil cette nuit", unit: "h", digits: 2, size: 140, degreesPerStep: 8)
                Text("Besoin estimé cette nuit : \(Fmt.hours(need)). Tourne la molette pour voir comment ta nuit colore le nectar de demain.")
                    .font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome).multilineTextAlignment(.center)
            }
            .padding()
        }
        .themed(.recovery)
        .navigationTitle("Chaudron")
    }
}

// MARK: - Recipes: all targets in one place

struct RecipesView: View {
    @ObservedObject private var store = BreathStore.shared
    @EnvironmentObject var engine: AnalysisEngine

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ThemeLinkRow(title: "Viser un effort, un sommeil, des pas", icon: "scope") { PlannerView() }
                LuxHeader(title: "Nectar de souffle")
                ForEach(BreathSituation.allCases) { s in TierLadder(scale: .resp(s), value: store.average(s, days: 30)) }
                LuxHeader(title: "Nectar de cœur")
                ForEach(BreathSituation.allCases) { s in TierLadder(scale: .heart(s), value: store.heartAverage(s, days: 30)) }
                TierLadder(scale: .hrr, value: Recovery.hrr1(loads: engine.loads)?.median)
            }
            .padding()
        }
        .themed(.coach)
        .navigationTitle("Recettes")
    }
}
