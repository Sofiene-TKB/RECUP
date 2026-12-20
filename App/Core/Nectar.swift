import Foundation

// MARK: - Nectar: the common thread of the app
//
// Each system of the body distils a nectar. Its level (0…1) says how full it is today,
// its grade says its quality, from "Brut" to "Doré" (the same seven tiers as the goals).

enum NectarGrade {
    static let names = ["Brut", "Trouble", "Clair", "Raffiné", "Pur", "Précieux", "Doré"]
    /// grade 0 (Brut) … 6 (Doré) from a level 0…1
    static func grade(_ level: Double) -> Int { min(6, max(0, Int(level * 7))) }
    /// grade from a tier index (0 Élite … 6 Faible)
    static func fromTier(_ t: Int) -> Int { 6 - t }
}

struct NectarReading {
    var level: Double          // 0…1
    var value: String          // key number, engraved on the cell
    var detail: String         // one line under it
    var sealed: Bool           // the goal of this nectar is reached: the wax seals in gold
    var grade: Int { NectarGrade.grade(level) }
}

// MARK: - Nutrition (the "Nectar de table")

struct NutritionDay {
    var kcalIn: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var water: Double = 0
    var meals = 0
    var kcalOut: Double = 0                // resting metabolism (prorated today) + activity

    var balance: Double { kcalIn - kcalOut }
}

enum Nutrition {
    /// Daily targets for an athlete training jump and speed
    static func targets(trainingDay: Bool) -> (protein: Double, carbs: Double, fat: Double, water: Double) {
        let m = Prefs.massKg, g = NutritionGoals.shared
        return (protein: g.value(.protein, trainingDay) * m, carbs: g.value(.carbs, trainingDay) * m,
                fat: g.value(.fat, trainingDay) * m, water: g.value(.water, trainingDay))
    }

    static func day(_ key: String, load: DayLoad?, logs: LogStore) -> NutritionDay {
        var d = NutritionDay()
        for e in logs.entries where DayKey.key(e.date) == key {
            switch e.type {
            case .food:
                d.kcalIn += e.values["kcal"] ?? 0
                d.protein += e.values["protein"] ?? 0
                d.carbs += e.values["carbs"] ?? 0
                d.fat += e.values["fat"] ?? 0
                d.meals += 1
            case .water:
                d.water += e.values["ml"] ?? 0
            default: break
            }
        }
        var bmrPart = Prefs.bmr
        if key == DayKey.key(Date()) {
            let start = Calendar.current.startOfDay(for: Date())
            bmrPart *= min(1, Date().timeIntervalSince(start) / 86400)
        }
        d.kcalOut = bmrPart + (load?.kcal ?? 0)
        return d
    }

    /// 0…1: how well the day is fed (protein, water, energy balance near zero)
    static func level(_ d: NutritionDay, trainingDay: Bool) -> Double? {
        guard d.meals > 0 || d.water > 0 else { return nil }
        let t = targets(trainingDay: trainingDay)
        let p = min(1, d.protein / max(t.protein, 1))
        let w = min(1, d.water / max(t.water, 1))
        let balance = d.meals > 0 ? max(0, 1 - abs(d.balance) / 900) : 0
        return (p * 0.45 + w * 0.3 + balance * 0.25)
    }

    static let proteinScale = TierScale(id: "nutri.protein", title: "Protéines (g/kg/jour)", unit: "g/kg", lowerIsBetter: false,
                                        limits: [2.0, 1.8, 1.6, 1.4, 1.2, 1.0],
                                        note: "Pour développer force et détente : 1,6 à 2,2 g de protéines par kg et par jour, répartis sur 3 à 5 repas.", digits: 2)
    static let waterScale = TierScale(id: "nutri.water", title: "Hydratation (% de l'objectif)", unit: "%", lowerIsBetter: false,
                                      limits: [100, 90, 80, 70, 60, 45],
                                      note: "Une perte d'eau de 2 % du poids suffit à baisser la puissance et la vitesse. Bois avant d'avoir soif, plus les jours d'entraînement.")
}

// MARK: - Readings for each nectar

enum NectarLab {
    @MainActor
    static func reading(_ k: ThemeKind, engine: AnalysisEngine, tests: TestStore, logs: LogStore, polar: PolarService?) -> NectarReading? {
        let goals = TierGoals.shared
        switch k {
        case .recovery:
            guard let c = engine.todayCharge?.score else { return nil }
            return NectarReading(level: c / 100, value: "\(Int(c.rounded()))", detail: engine.dayRead.level, sealed: c >= 80)
        case .sleep:
            guard let n = engine.lastNight, n.found else { return nil }
            let h = Double(n.asleepMin) / 60
            let score = Double(n.sleepScore ?? Int(min(100, h / max(Prefs.sleepTarget, 1) * 85)))
            return NectarReading(level: score / 100, value: Fmt.hours(h), detail: n.sleepScore.map { "Score \($0)" } ?? "Dernière nuit",
                                 sealed: h >= Prefs.sleepTarget)
        case .heart:
            let night = engine.lastNight?.rhr
            let live = polar?.currentHR
            guard let ref = night ?? live.map(Double.init) else { return nil }
            let scale = TierScale.hrNight
            let tier = scale.tier(of: ref)
            let sealed = goals.goal(scale.id).map { tier <= $0 } ?? false
            let value = live.map { "\($0) bpm" } ?? "\(Int(ref.rounded())) bpm"
            return NectarReading(level: Double(NectarGrade.fromTier(tier)) / 6, value: value,
                                 detail: live != nil ? "En direct · repos \(night.map { String(Int($0.rounded())) } ?? "—")" : "FC de repos de la nuit",
                                 sealed: sealed)
        case .breath:
            let bs = BreathStore.shared
            guard let r = bs.average(.night, days: 7) ?? bs.average(.all, days: 7) else { return nil }
            let scale = TierScale.respNight
            let tier = scale.tier(of: r)
            let sealed = goals.goal(scale.id).map { tier <= $0 } ?? false
            let live = LiveBody.shared.breathLive ? LiveBody.shared.breathRate : nil
            return NectarReading(level: Double(NectarGrade.fromTier(tier)) / 6,
                                 value: String(format: "%.0f /min", live ?? r),
                                 detail: live != nil ? "En direct" : "Nuit, 7 jours", sealed: sealed)
        case .effort:
            let e = engine.todayLoad?.effort ?? 0
            let target = AimStore.shared.target(.effort) ?? 60
            return NectarReading(level: min(1, e / max(target, 1)), value: "\(Int(e.rounded()))",
                                 detail: "Cible \(Int(target))", sealed: e >= target)
        case .performance:
            guard let best = tests.best(.cmj, key: "h") else { return nil }
            let f = JumpForecast.compute(results: tests.results, charges: engine.chargeMap, lastNight: engine.lastNight)
            let today = f?.todayActual ?? f?.value ?? best
            return NectarReading(level: min(1, today / best), value: String(format: "%.1f cm", today),
                                 detail: f?.todayActual != nil ? "Mesuré aujourd'hui" : "Prévu aujourd'hui",
                                 sealed: (f?.todayActual ?? 0) >= best)
        case .nutrition:
            let key = DayKey.key(Date())
            let training = (engine.todayLoad?.effort ?? 0) > 35
            let d = Nutrition.day(key, load: engine.todayLoad, logs: logs)
            let lvl = Nutrition.level(d, trainingDay: training)
            let t = Nutrition.targets(trainingDay: training)
            return NectarReading(level: lvl ?? 0, value: d.meals > 0 ? "\(Int(d.kcalIn)) kcal" : "—",
                                 detail: String(format: "%.0f/%.0f g prot. · %.1f L", d.protein, t.protein, d.water / 1000),
                                 sealed: d.protein >= t.protein && d.water >= t.water)
        case .coach:
            return nil
        }
    }
}


// MARK: - Daily targets: set automatically, changeable by hand

enum NutriKey: String, CaseIterable, Identifiable {
    case protein, carbs, fat, water
    var id: String { rawValue }
    var title: String { switch self { case .protein: return "Protéines"; case .carbs: return "Glucides"; case .fat: return "Lipides"; case .water: return "Eau" } }
    /// unit of the setting (per kg for the macros, ml per day for water)
    var unit: String { self == .water ? "ml" : "g/kg" }
    var range: ClosedRange<Double> { switch self { case .protein: return 0.8...3; case .carbs: return 2...10; case .fat: return 0.4...2; case .water: return 1000...5000 } }
    var step: Double { self == .water ? 50 : 0.1 }
}

final class NutritionGoals: ObservableObject {
    static let shared = NutritionGoals()
    @Published private(set) var over: [String: Double] = [:]
    private let key = "nutriCibles"
    private init() { over = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:] }

    static func auto(_ k: NutriKey, _ training: Bool) -> Double {
        switch k {
        case .protein: return 1.8
        case .carbs: return training ? 6 : 4
        case .fat: return 1.0
        case .water: return (35 * Prefs.massKg + (training ? 600 : 0)).rounded()
        }
    }

    func isAuto(_ k: NutriKey) -> Bool { over[k.rawValue] == nil }

    /// value used today. A hand-set carbohydrate target is the training-day value; rest days take two thirds of it.
    func value(_ k: NutriKey, _ training: Bool) -> Double {
        guard let v = over[k.rawValue] else { return NutritionGoals.auto(k, training) }
        if k == .carbs && !training { return v * 4 / 6 }
        if k == .water && !training { return max(1000, v - 600) }
        return v
    }

    func set(_ k: NutriKey, _ v: Double?) {
        over[k.rawValue] = v
        UserDefaults.standard.set(over, forKey: key)
    }

    /// What a value means, in one sentence
    static func implication(_ k: NutriKey, _ v: Double) -> String {
        let m = Prefs.massKg
        switch k {
        case .protein:
            let g = Int((v * m).rounded())
            if v < 1.2 { return "\(g) g par jour : sous 1,2 g/kg, tu risques de perdre du muscle si tu t'entraînes dur." }
            if v < 1.6 { return "\(g) g par jour : de quoi entretenir, un peu juste pour gagner en force et en détente." }
            if v <= 2.2 { return "\(g) g par jour : la zone qui soutient le mieux la force et la récupération, en 3 à 5 prises." }
            return "\(g) g par jour : au-delà de 2,2 g/kg, aucun gain prouvé, ça prend juste la place des glucides."
        case .carbs:
            let g = Int((v * m).rounded())
            if v < 3 { return "\(g) g les jours d'entraînement : peu de carburant, tes séances explosives et ta récupération en pâtiront." }
            if v < 5 { return "\(g) g les jours d'entraînement : assez pour des séances courtes ou légères." }
            if v <= 7 { return "\(g) g les jours d'entraînement : le bon carburant pour sprints et sauts intenses." }
            return "\(g) g les jours d'entraînement : plutôt pour l'endurance longue, tu risques de dépasser ta dépense."
        case .fat:
            let g = Int((v * m).rounded())
            if v < 0.6 { return "\(g) g par jour : trop peu de lipides peut perturber tes hormones." }
            if v <= 1.2 { return "\(g) g par jour : zone équilibrée." }
            return "\(g) g par jour : beaucoup de lipides, ils prennent la place des glucides utiles à l'effort."
        case .water:
            let perKg = v / max(m, 30)
            if perKg < 30 { return String(format: "%.0f ml par kg : sous 30, une petite déshydratation peut te coûter de la puissance.", perKg) }
            if perKg <= 45 { return String(format: "%.0f ml par kg : bonne hydratation pour ton poids.", perKg) }
            return String(format: "%.0f ml par kg : utile s'il fait chaud ou si tu transpires beaucoup, sinon inutile.", perKg)
        }
    }
}
