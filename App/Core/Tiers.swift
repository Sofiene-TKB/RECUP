import Foundation

/// Levels of a measure, from the best (index 0, "Élite") to the weakest (index 6).
/// Thresholds are set from usual adult values and from what trained endurance athletes reach;
/// they are reference points, not medical norms.
struct TierScale {
    let id: String
    let title: String
    let unit: String
    let lowerIsBetter: Bool
    /// six limits, from the Élite limit to the "À travailler" limit
    let limits: [Double]
    let note: String
    var digits = 0

    static let names = ["Élite", "Excellent", "Très bon", "Bon", "Moyen", "À travailler", "Faible"]

    func tier(of v: Double) -> Int {
        for (i, l) in limits.enumerated() {
            if lowerIsBetter ? v <= l : v >= l { return i }
        }
        return 6
    }

    /// "≤ 10" or "≥ 40" for a tier
    func limitText(_ i: Int) -> String {
        guard i < limits.count else { return lowerIsBetter ? "> \(fmt(limits[5]))" : "< \(fmt(limits[5]))" }
        return (lowerIsBetter ? "≤ " : "≥ ") + fmt(limits[i])
    }

    /// How much is left to reach tier `i` (positive), or nil when already there
    func gap(_ v: Double, to i: Int) -> Double? {
        guard i < limits.count else { return nil }
        let l = limits[i]
        let d = lowerIsBetter ? v - l : l - v
        return d > 0 ? d : nil
    }

    func fmt(_ v: Double) -> String { String(format: "%.\(digits)f", v) }

    // MARK: breathing rate (breaths per minute)
    static let respRest = TierScale(id: "resp.rest", title: "Respiration au repos", unit: "/min", lowerIsBetter: true,
                                    limits: [8, 10, 12, 14, 16, 20],
                                    note: "Adulte éveillé et immobile : 12 à 20 habituellement. Les sportifs d'endurance et les pratiquants de respiration lente descendent sous 10.", digits: 1)
    static let respNight = TierScale(id: "resp.night", title: "Respiration la nuit", unit: "/min", lowerIsBetter: true,
                                     limits: [10, 11.5, 13, 14.5, 16, 18],
                                     note: "Pendant le sommeil : 12 à 16 habituellement. Une hausse soudaine par rapport à ton habitude signale souvent fatigue ou début de maladie.", digits: 1)
    static let respActivity = TierScale(id: "resp.activity", title: "Respiration en activité", unit: "/min", lowerIsBetter: true,
                                        limits: [20, 24, 28, 32, 36, 42],
                                        note: "À effort modéré, respirer moins vite pour le même effort traduit une meilleure efficacité. Indicatif : dépend de l'intensité de tes activités.", digits: 1)
    static let respAll = TierScale(id: "resp.all", title: "Respiration globale", unit: "/min", lowerIsBetter: true,
                                   limits: [11, 12.5, 14, 15.5, 17, 19],
                                   note: "Moyenne de toutes tes minutes mesurées.", digits: 1)

    // MARK: heart rate (bpm)
    static let hrRest = TierScale(id: "hr.rest", title: "Cœur au repos (éveillé)", unit: "bpm", lowerIsBetter: true,
                                  limits: [50, 56, 62, 68, 74, 82],
                                  note: "Assis ou allongé, éveillé, en journée : 60 à 80 habituellement ; sous 55 chez les sportifs entraînés.")
    static let hrNight = TierScale(id: "hr.night", title: "Cœur la nuit", unit: "bpm", lowerIsBetter: true,
                                   limits: [45, 50, 55, 60, 65, 72],
                                   note: "Moyenne pendant le sommeil. Les athlètes d'endurance descendent sous 45.")
    static let hrActivity = TierScale(id: "hr.activity", title: "Cœur en activité", unit: "bpm", lowerIsBetter: true,
                                      limits: [110, 118, 126, 134, 142, 152],
                                      note: "Indicatif : plus bas pour des activités semblables = cœur plus efficace. Dépend beaucoup de l'intensité.")
    static let hrAll = TierScale(id: "hr.all", title: "Cœur global", unit: "bpm", lowerIsBetter: true,
                                 limits: [55, 60, 65, 70, 75, 82],
                                 note: "Moyenne de toutes tes minutes mesurées sur 24 h.")

    // MARK: heart-rate recovery (drop in the minute after an effort)
    static let hrr = TierScale(id: "hrr", title: "Récupération cardiaque (1 min)", unit: "bpm", lowerIsBetter: false,
                               limits: [50, 40, 32, 25, 18, 12],
                               note: "Baisse de la FC dans la minute qui suit l'arrêt d'un effort. Sous 12 : faible ; 25 et plus : bonne forme ; 40 à 60 chez les athlètes.")

    // MARK: sleep
    static let sleepDuration = TierScale(id: "sleep.duration", title: "Durée de sommeil (moyenne 7 nuits)", unit: "h", lowerIsBetter: false,
                                         limits: [8.5, 8, 7.5, 7, 6.5, 6],
                                         note: "Les sportifs qui dorment 8 h et plus sprintent plus vite et se blessent moins. Sous 7 h, la récupération et la détente baissent.", digits: 1)

    static let sleepScore = TierScale(id: "sleep.score", title: "Score de sommeil (moyenne 7 nuits)", unit: "/100", lowerIsBetter: false,
                                      limits: [90, 85, 80, 75, 70, 60],
                                      note: "Le score réunit durée, sommeil profond et paradoxal, réveils et régularité. Il dit mieux que la durée seule si la nuit a vraiment récupéré.")

    /// Sympathetic / parasympathetic balance of the day: hours in tension divided by calm hours, measured at rest by the belt
    static let autonomic = TierScale(id: "nerves.ratio", title: "Rapport sympathique / parasympathique", unit: "", lowerIsBetter: true,
                                     limits: [0.5, 0.7, 1.0, 1.3, 1.7, 2.2],
                                     note: "Repère scientifique : au repos, le rapport LF/HF (sympathique sur parasympathique) se situe habituellement entre 1,5 et 2 ; plus il est bas, plus le frein parasympathique domine. Sur 24 h, la nuit et les moments calmes doivent l'emporter : sous 1, ton corps passe plus de temps à récupérer qu'en tension. Ici le rapport compte les heures au repos où la ceinture mesure de la tension (indice de Baevsky au-dessus de 150) par rapport aux heures calmes.", digits: 2)

    /// Nightly HRV (RMSSD, first 4 h of sleep), 7-night median. Tiers set for a man of 20–24 and lowered with age:
    /// in a population of 84 000 adults the median falls about 2.5 % per year after 22 (Lifelines, 10-s ECG at rest);
    /// night values run higher than daytime ones, and trained athletes sit well above the sedentary.
    static func hrv(age: Int) -> TierScale {
        let f = age <= 22 ? 1.0 : max(0.5, 1 - 0.025 * Double(age - 22))
        let base: [Double] = [110, 90, 75, 60, 48, 35]
        return TierScale(id: "nerves.hrv", title: "VFC de la nuit (médiane 7 nuits)", unit: "ms", lowerIsBetter: false,
                         limits: base.map { ($0 * f).rounded() },
                         note: "Repères pour ton âge (\(age) ans). Chez les hommes de 20 à 24 ans, la VFC médiane au repos est d'environ 48 ms ; les sportifs entraînés en endurance montent couramment à 75–80 ms, et la nuit donne des valeurs plus hautes que la journée. La VFC dépend aussi beaucoup de la génétique : ta progression compte plus que la comparaison avec les autres.")
    }

    /// The goal suggested when none is chosen: the next tier above where you are
    func recommended(for v: Double?) -> Int? {
        guard let v else { return nil }
        return max(0, tier(of: v) - 1)
    }

    /// One sentence on what choosing tier `t` means for you
    func implication(value v: Double?, tier t: Int) -> String {
        guard let v else { return "Objectif \(TierScale.names[t]) (\(limitText(t)) \(unit)) : on te situera dès les premières mesures." }
        let steps = tier(of: v) - t
        let gapText = gap(v, to: t).map { " Encore " + (unit.isEmpty ? fmt(abs($0)) : "\(fmt(abs($0))) \(unit)") + "." } ?? ""
        switch steps {
        case ...0: return "Déjà atteint : l'objectif devient de le garder dans la durée."
        case 1: return "Un palier au-dessus de toi : atteignable en 4 à 8 semaines de régularité." + gapText
        case 2: return "Deux paliers : ambitieux, compte 2 à 4 mois d'efforts constants." + gapText
        default: return "Très ambitieux : plusieurs mois, voire un an. Vise d'abord le palier suivant." + gapText
        }
    }

    static func resp(_ s: BreathSituation) -> TierScale {
        switch s {
        case .rest: return respRest
        case .night: return respNight
        case .activity: return respActivity
        case .all: return respAll
        }
    }
    static func heart(_ s: BreathSituation) -> TierScale {
        switch s {
        case .rest: return hrRest
        case .night: return hrNight
        case .activity: return hrActivity
        case .all: return hrAll
        }
    }
}

/// Target tier for each measure (kept on the phone)
final class TierGoals: ObservableObject {
    static let shared = TierGoals()
    @Published private(set) var goals: [String: Int] = [:]
    private let key = "objectifsPaliers"

    private init() {
        goals = UserDefaults.standard.dictionary(forKey: key) as? [String: Int] ?? [:]
    }

    func goal(_ id: String) -> Int? { goals[id] }

    func set(_ id: String, _ tier: Int?) {
        goals[id] = tier
        UserDefaults.standard.set(goals, forKey: key)
    }
}

enum Recovery {
    /// Your usual heart-rate drop 1 minute after your efforts (median of the last 30 days)
    static func hrr1(loads: [DayLoad]) -> (median: Double, last: Double?, count: Int)? {
        let since = Date().addingTimeInterval(-30 * 86400).timeIntervalSince1970
        let ws = loads.flatMap { $0.workouts ?? [] }.filter { $0.start >= since }.sorted { $0.start < $1.start }
        let vals = ws.compactMap { $0.hrr1 }.filter { $0 > 0 && $0 < 90 }
        guard !vals.isEmpty else { return nil }
        let sorted = vals.sorted()
        let med = sorted.count % 2 == 1 ? sorted[sorted.count / 2] : (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
        return (med, ws.last?.hrr1, vals.count)
    }
}
