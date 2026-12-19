import SwiftUI

// MARK: - Targets of the day

enum AimKind: String, CaseIterable, Identifiable {
    case effort, sleep, cardio, steps
    var id: String { rawValue }
    var title: String {
        switch self {
        case .effort: return "Effort du jour"
        case .sleep: return "Sommeil cette nuit"
        case .cardio: return "Cardio de la semaine"
        case .steps: return "Pas du jour"
        }
    }
    var short: String {
        switch self {
        case .effort: return "Effort"
        case .sleep: return "Sommeil"
        case .cardio: return "Cardio"
        case .steps: return "Pas"
        }
    }
    var icon: String {
        switch self {
        case .effort: return "flame"
        case .sleep: return "moon"
        case .cardio: return "heart"
        case .steps: return "figure.walk"
        }
    }
    var unit: String {
        switch self {
        case .effort: return "/ 100"
        case .sleep: return "h"
        case .cardio: return "%"
        case .steps: return "pas"
        }
    }
    var range: ClosedRange<Double> {
        switch self {
        case .effort: return 0...100
        case .sleep: return 5...10
        case .cardio: return 0...150
        case .steps: return 0...25000
        }
    }
}

/// Targets you fixed today (kept per day)
final class AimStore: ObservableObject {
    static let shared = AimStore()
    @Published private(set) var targets: [String: Double] = [:]
    private let key = "ciblesDuJour"

    private var today = DayKey.key(Date())

    private init() { load() }

    private func load() {
        today = DayKey.key(Date())
        let all = UserDefaults.standard.dictionary(forKey: key) as? [String: [String: Double]] ?? [:]
        targets = all[today] ?? [:]
    }

    func set(_ kind: AimKind, _ v: Double) {
        if DayKey.key(Date()) != today { load() }
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: [String: Double]] ?? [:]
        var day = all[today] ?? [:]
        day[kind.rawValue] = v
        all[today] = day
        // keep only the last 30 days
        let keep = all.keys.sorted().suffix(30)
        all = all.filter { keep.contains($0.key) }
        UserDefaults.standard.set(all, forKey: key)
        targets = day
    }

    func target(_ kind: AimKind) -> Double? {
        if DayKey.key(Date()) != today { load() }
        return targets[kind.rawValue]
    }
}

// MARK: - What each level asks of you

enum AimMath {
    static let lnMax = log(7201.0)

    /// Effort score ⇄ weighted minutes (Edwards zones, weights 1–5)
    static func weighted(_ effort: Double) -> Double { exp(effort * lnMax / 100) - 1 }

    static func bpm(_ r: Double) -> Int { Int((Prefs.lastRHR + r * max(Prefs.hrMax - Prefs.lastRHR, 40)).rounded()) }

    static func minutes(_ m: Double) -> String {
        if m < 1 { return "moins d'une minute" }
        if m < 60 { return "\(Int(m.rounded())) min" }
        if m > 600 { return "plus de 10 h" }
        return String(format: "%d h %02d", Int(m) / 60, Int(m) % 60)
    }

    static func clock(_ minutesOfDay: Double) -> String {
        var m = minutesOfDay.truncatingRemainder(dividingBy: 1440)
        if m < 0 { m += 1440 }
        return String(format: "%02d:%02d", Int(m) / 60, Int(m) % 60)
    }

    static func effort(target: Double, now: Double, charge: Double?) -> GaugeCondition {
        if target <= now + 0.5 {
            return GaugeCondition(headline: "Déjà atteint aujourd'hui.", lines: ["Tu es à \(Int(now)) sur 100."], reached: true)
        }
        let need = weighted(target) - weighted(now)
        let headline: String
        switch target {
        case ..<25: headline = "Une journée légère, de la récupération active."
        case ..<45: headline = "Une séance modérée."
        case ..<65: headline = "Une vraie séance d'entraînement."
        case ..<80: headline = "Une grosse séance, exigeante."
        default: headline = "Un effort maximal, à garder pour les jours de pleine forme."
        }
        var lines = [
            "\(minutes(need / 2)) en endurance, entre \(bpm(0.6)) et \(bpm(0.7)) bpm",
            "ou \(minutes(need / 3)) en tempo, entre \(bpm(0.7)) et \(bpm(0.8)) bpm",
            "ou \(minutes(need / 4)) au seuil, entre \(bpm(0.8)) et \(bpm(0.9)) bpm",
            "ou \(minutes(need / 5)) d'intervalles au-dessus de \(bpm(0.9)) bpm",
        ]
        if let c = charge, c < 34, target > 50 {
            lines.append("Ta charge est basse aujourd'hui : au-delà de 50, la récupération sera longue.")
        } else if let c = charge, c >= 67, target < 30 {
            lines.append("Ta charge est haute : c'est un bon jour pour pousser plus.")
        }
        return GaugeCondition(headline: headline, lines: lines)
    }

    static func sleep(hours: Double, debtMin: Double) -> GaugeCondition {
        let wake = Prefs.wakeTime
        let bed = wake - hours * 60 - 15                      // ~15 min to fall asleep
        let need = Prefs.sleepTarget * 60
        let after = max(0, debtMin - (hours * 60 - need))
        var lines = ["Lever prévu à \(clock(wake)) (modifiable dans Réglages > Objectifs)",
                     "15 minutes comptées pour t'endormir"]
        if debtMin > 5 || after > 5 {
            lines.append("Dette de sommeil : \(minutes(debtMin)) → \(minutes(after))")
        }
        if hours >= 8.5 {
            lines.append("Les nuits longues renforcent le sommeil profond après une grosse charge.")
        } else if hours < 6.5 {
            lines.append("Moins de 6 h 30 : ta détente et ta récupération nerveuse en pâtiront demain.")
        }
        return GaugeCondition(headline: "Au lit à \(clock(bed)).", lines: lines, reached: false)
    }

    static func cardio(pct: Double, earned: Double, target: Double, daysLeft: Int) -> GaugeCondition {
        let goal = pct / 100 * target
        let remaining = goal - earned
        if remaining <= 0 {
            return GaugeCondition(headline: "Déjà atteint cette semaine.", lines: ["\(Int(earned)) points sur \(Int(goal))."], reached: true)
        }
        let k = Prefs.female ? 1.67 : 1.92
        func rate(_ r: Double) -> Double { r * 0.64 * exp(k * r) }
        let days = max(1, daysLeft)
        return GaugeCondition(
            headline: "Encore \(Int(remaining.rounded())) points de cardio d'ici dimanche.",
            lines: [
                "\(minutes(remaining / rate(0.65))) à allure facile (≈ \(bpm(0.65)) bpm)",
                "ou \(minutes(remaining / rate(0.8))) à allure soutenue (≈ \(bpm(0.8)) bpm)",
                "soit \(minutes(remaining / rate(0.65) / Double(days))) par jour sur les \(days) jours restants",
            ])
    }

    static func steps(target: Double, now: Int) -> GaugeCondition {
        let remaining = target - Double(now)
        if remaining <= 0 {
            return GaugeCondition(headline: "Déjà atteint aujourd'hui.", lines: ["\(Fmt.thousands(now)) pas."], reached: true)
        }
        let stride = Prefs.heightCm * 0.415 / 100
        return GaugeCondition(
            headline: "Encore \(Fmt.thousands(Int(remaining))) pas.",
            lines: [
                "\(minutes(remaining / 105)) de marche normale",
                "ou \(minutes(remaining / 160)) de course légère",
                String(format: "environ %.1f km", remaining * stride / 1000),
            ])
    }
}

// MARK: - Screen

struct PlannerView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var pedo: PedometerStore
    @ObservedObject private var store = AimStore.shared
    @State private var kind: AimKind = .effort
    @State private var values: [AimKind: Double] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Fais glisser l'anneau. La lumière prend le temps de monter, et chaque niveau te dit ce qu'il demande.")
                    .font(.system(size: 14, weight: .light))
                    .foregroundStyle(Theme.chrome.opacity(0.85))

                selector

                gauge
                    .id(kind)
                    .padding(20)
                    .background(SmokedGlass(radius: 28))
                    .floating(1.2)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.97)), removal: .opacity))

                HStack {
                    Spacer()
                    HoldToConfirm(label: store.target(kind) == nil ? "Maintenir pour viser" : "Maintenir pour changer", icon: "scope") {
                        store.set(kind, values[kind] ?? defaultValue(kind))
                    }
                    Spacer()
                }

                if !store.targets.isEmpty {
                    LuxHeader(title: "Tes cibles du jour")
                    AimProgressList()
                }
            }
            .padding()
        }
        .luxScreen()
        .navigationTitle("Viser")
    }

    /// Four machined discs; the chosen one lights up
    private var selector: some View {
        HStack(spacing: 0) {
            ForEach(AimKind.allCases) { k in
                Button {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { kind = k }
                } label: {
                    VStack(spacing: 8) {
                        ZStack {
                            Circle().stroke(Theme.goldLight.opacity(kind == k ? 0.9 : 0), lineWidth: 1.2)
                                .frame(width: 60, height: 60).blur(radius: kind == k ? 1 : 0)
                                .shadow(color: Theme.gold.opacity(kind == k ? 0.8 : 0), radius: 6)
                            MachinedDisc(lightAngle: kind == k ? 30 : -30)
                                .frame(width: 50, height: 50)
                                .overlay(Circle().stroke(LinearGradient(colors: [.white, Theme.chromeDark], startPoint: .top, endPoint: .bottom), lineWidth: 0.6))
                                .shadow(color: .black.opacity(0.6), radius: kind == k ? 2 : 6, y: kind == k ? 1 : 4)
                                .scaleEffect(kind == k ? 0.94 : 1)
                            Image(systemName: k.icon).font(.system(size: 17, weight: .regular)).foregroundStyle(Theme.ink)
                        }
                        Text(k.short).font(.system(size: 11, weight: kind == k ? .medium : .light))
                            .foregroundStyle(kind == k ? Theme.goldLight : Theme.chrome.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .sensoryFeedback(.selection, trigger: kind)
    }

    private func binding(_ k: AimKind) -> Binding<Double> {
        Binding(get: { values[k] ?? store.target(k) ?? defaultValue(k) }, set: { values[k] = $0 })
    }

    private func defaultValue(_ k: AimKind) -> Double {
        switch k {
        case .effort: return 55
        case .sleep: return Prefs.sleepTarget
        case .cardio: return 100
        case .steps: return Double(Prefs.stepGoal)
        }
    }

    @ViewBuilder private var gauge: some View {
        switch kind {
        case .effort:
            let now = engine.todayLoad?.effort ?? 0
            let charge = engine.todayCharge?.score
            TargetGauge(title: kind.title, unit: kind.unit, range: kind.range, current: now, target: binding(.effort),
                        condition: { AimMath.effort(target: $0, now: now, charge: charge) })
        case .sleep:
            let debt = engine.sleepDebt.debtMin
            TargetGauge(title: kind.title, unit: kind.unit, range: kind.range, current: nil, target: binding(.sleep),
                        format: { h in
                            let m = Int((h * 60 / 5).rounded()) * 5
                            return String(format: "%d h %02d", m / 60, m % 60)
                        },
                        condition: { AimMath.sleep(hours: $0, debtMin: debt) },
                        climbRate: 0.22)
        case .cardio:
            let wc = engine.weeklyCardio
            TargetGauge(title: kind.title, unit: kind.unit, range: kind.range, current: wc.pct * 100, target: binding(.cardio),
                        condition: { AimMath.cardio(pct: $0, earned: wc.earned, target: wc.target, daysLeft: wc.daysLeft) })
        case .steps:
            let now = pedo.todaySteps
            TargetGauge(title: kind.title, unit: kind.unit, range: kind.range, current: Double(now), target: binding(.steps),
                        format: { Fmt.thousands(Int(($0 / 250).rounded() * 250)) },
                        condition: { AimMath.steps(target: $0, now: now) },
                        climbRate: 0.32)
        }
    }
}

/// Fixed targets with a thread of light showing how far along you are
struct AimProgressList: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var pedo: PedometerStore
    @ObservedObject private var store = AimStore.shared

    var body: some View {
        VStack(spacing: 14) {
            ForEach(AimKind.allCases) { k in
                if let t = store.target(k) {
                    let now = progressValue(k)
                    let ratio: Double = min(1, (now ?? 0) / max(t, 0.001))
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: k.icon).font(.system(size: 12)).foregroundStyle(Theme.gold)
                            Text(k.short).font(.system(size: 14, weight: .light))
                            Spacer()
                            Text(label(k, now: now, target: t)).font(.system(size: 13, weight: .light).monospacedDigit())
                                .foregroundStyle(Theme.chrome)
                        }
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                RecessedWell(shape: Capsule())
                                Capsule().fill(Theme.goldGradient)
                                    .frame(width: max(3, g.size.width * CGFloat(ratio)))
                                    .shadow(color: Theme.gold.opacity(0.6), radius: 4)
                                    .padding(2)
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }
        }
        .tintCard()
    }

    private func progressValue(_ k: AimKind) -> Double? {
        switch k {
        case .effort: return engine.todayLoad?.effort ?? 0
        case .sleep: return nil
        case .cardio: return engine.weeklyCardio.pct * 100
        case .steps: return Double(pedo.todaySteps)
        }
    }

    private func label(_ k: AimKind, now: Double?, target: Double) -> String {
        switch k {
        case .sleep: return "au lit à \(AimMath.clock(Prefs.wakeTime - target * 60 - 15))"
        case .steps: return "\(Fmt.thousands(Int(now ?? 0))) / \(Fmt.thousands(Int(target)))"
        default: return "\(Int(now ?? 0)) / \(Int(target))"
        }
    }
}

/// Entry on the home screen
struct AimCard: View {
    @ObservedObject private var store = AimStore.shared
    var body: some View {
        NavigationLink { PlannerView() } label: {
            HStack(spacing: 16) {
                ZStack {
                    RecessedWell(shape: Capsule()).frame(width: 22, height: 64)
                    Capsule().fill(Theme.goldGradient).frame(width: 10, height: 36)
                        .shadow(color: Theme.gold.opacity(0.7), radius: 6)
                        .offset(y: 9)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Viser").luxGoldLabel()
                    Text(store.targets.isEmpty ? "Fixe tes cibles du jour" : "\(store.targets.count) cible\(store.targets.count > 1 ? "s" : "") fixée\(store.targets.count > 1 ? "s" : "")")
                        .font(.system(size: 18, weight: .light)).foregroundStyle(Theme.platinum)
                    Text("Fais monter une jauge : elle te dit ce qu'il faut faire.")
                        .font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.75))
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Theme.chrome.opacity(0.6))
            }
            .tintCard()
        }
        .buttonStyle(PressableStyle())
    }
}
