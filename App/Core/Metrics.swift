import Foundation
import SwiftUI

struct ValuePoint: Identifiable, Equatable {
    let date: Date
    let value: Double
    var id: Date { date }

    /// At most `max` points, keeping the shape: each bucket keeps its lowest and highest value
    static func thinned(_ pts: [ValuePoint], max n: Int) -> [ValuePoint] {
        guard pts.count > n, n >= 4 else { return pts }
        let buckets = n / 2
        let size = Double(pts.count) / Double(buckets)
        var out: [ValuePoint] = []
        out.reserveCapacity(n)
        for b in 0..<buckets {
            let lo = Int(Double(b) * size)
            let hi = min(pts.count, Int(Double(b + 1) * size))
            guard hi > lo else { continue }
            let slice = pts[lo..<hi]
            guard let mn = slice.min(by: { $0.value < $1.value }), let mx = slice.max(by: { $0.value < $1.value }) else { continue }
            if mn.date <= mx.date { out.append(mn); if mx.date != mn.date { out.append(mx) } }
            else { out.append(mx); out.append(mn) }
        }
        return out
    }
}

/// J / S / M / 3M / 6M / A, like Google Health (plus 6 months)
enum ChartPeriod: String, CaseIterable, Identifiable {
    case day = "J", week = "S", month = "M", quarter = "3M", half = "6M", year = "A"
    var id: String { rawValue }

    var days: Int {
        switch self {
        case .day: return 1
        case .week: return 7
        case .month: return 30
        case .quarter: return 91
        case .half: return 182
        case .year: return 365
        }
    }

    /// Interval for this period, `offset` periods back in time
    func range(offset: Int) -> (start: Date, end: Date) {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
        let end = cal.date(byAdding: .day, value: -offset * days, to: tomorrow) ?? tomorrow
        let start = cal.date(byAdding: .day, value: -days, to: end) ?? end
        return (start, end)
    }

    func label(offset: Int) -> String {
        let r = range(offset: offset)
        let last = r.end.addingTimeInterval(-1)
        if self == .day {
            if offset == 0 { return "Aujourd'hui" }
            if offset == 1 { return "Hier" }
            return r.start.formatted(.dateTime.weekday(.wide).day().month(.wide))
        }
        let sameYear = Calendar.current.isDate(r.start, equalTo: last, toGranularity: .year)
        let f1 = sameYear ? r.start.formatted(.dateTime.day().month(.abbreviated)) : r.start.formatted(.dateTime.day().month(.abbreviated).year())
        return f1 + " – " + last.formatted(.dateTime.day().month(.abbreviated).year())
    }

    /// How points are grouped in the chart and in the breakdown list
    var chartGroup: Calendar.Component? {
        switch self {
        case .day, .week, .month: return nil
        case .quarter: return nil
        case .half: return .weekOfYear
        case .year: return .month
        }
    }

    var listGroup: Calendar.Component {
        switch self {
        case .day, .week: return .day
        case .month, .quarter: return .weekOfYear
        case .half, .year: return .month
        }
    }
}

enum Aggregation { case mean, sum, max, min, last }
enum ChartStyle { case line, bar, point }

enum FocusArea: String, CaseIterable, Identifiable {
    case recovery, heart, sleep, respiration, activity, fitness, nutrition, body, vitals, mind
    var id: String { rawValue }

    var title: String {
        switch self {
        case .recovery: return "Récupération"
        case .heart: return "Cœur"
        case .sleep: return "Sommeil"
        case .respiration: return "Respiration"
        case .activity: return "Activité"
        case .fitness: return "Performance"
        case .nutrition: return "Nutrition"
        case .body: return "Corps"
        case .vitals: return "Signes vitaux"
        case .mind: return "Bien-être mental"
        }
    }

    var icon: String {
        switch self {
        case .recovery: return "bolt.heart.fill"
        case .heart: return "heart.fill"
        case .sleep: return "moon.fill"
        case .respiration: return "lungs.fill"
        case .activity: return "figure.walk"
        case .fitness: return "figure.jumprope"
        case .nutrition: return "fork.knife"
        case .body: return "scalemass.fill"
        case .vitals: return "waveform.path.ecg"
        case .mind: return "leaf.fill"
        }
    }

    var color: Color {
        switch self {
        case .recovery: return Theme.recovery
        case .heart: return Theme.heart
        case .sleep: return Theme.sleep
        case .respiration: return Theme.speed
        case .activity: return Theme.activity
        case .fitness: return Theme.jump
        case .nutrition: return Theme.power
        case .body: return Theme.decel
        case .vitals: return Theme.heart
        case .mind: return Theme.recovery
        }
    }
}

struct MetricDef: Identifiable {
    let id: String
    let title: String
    let unit: String
    let icon: String
    let color: Color
    var digits: Int = 0
    var higherIsBetter: Bool = true
    var aggregation: Aggregation = .mean
    var sparse: Bool = false
    var style: ChartStyle = .line
    var goal: Double? = nil
    var log: LogType? = nil
    var area: FocusArea = .heart
    var explanation: String = ""
    let points: () -> [ValuePoint]
    var intraday: ((Date) -> [ValuePoint])? = nil

    func format(_ v: Double) -> String {
        if unit == "pas" || (digits == 0 && v >= 10000) { return Fmt.thousands(Int(v.rounded())) }
        return String(format: "%.\(digits)f", v)
    }

    var latest: ValuePoint? { points().last }

    func inRange(_ r: (start: Date, end: Date)) -> [ValuePoint] {
        points().filter { $0.date >= r.start && $0.date < r.end }
    }

    func summary(_ pts: [ValuePoint]) -> Double? {
        guard !pts.isEmpty else { return nil }
        return Metrics.aggregate(pts.map { $0.value }, aggregation == .sum ? .mean : aggregation)
    }

    var summaryLabel: String {
        switch aggregation {
        case .mean, .sum: return "moy."
        case .max: return "meilleur"
        case .min: return "meilleur"
        case .last: return "dernier"
        }
    }

    /// Points grouped by week or month
    func grouped(_ pts: [ValuePoint], by c: Calendar.Component?) -> [ValuePoint] {
        guard let c = c, !sparse else { return pts }
        let cal = Calendar.current
        var groups: [Date: [Double]] = [:]
        for p in pts {
            let k = cal.dateInterval(of: c, for: p.date)?.start ?? p.date
            groups[k, default: []].append(p.value)
        }
        return groups.keys.sorted().map { k in
            ValuePoint(date: k, value: Metrics.aggregate(groups[k] ?? [], aggregation == .sum ? .mean : aggregation))
        }
    }
}

enum Metrics {
    static func aggregate(_ v: [Double], _ a: Aggregation) -> Double {
        guard !v.isEmpty else { return 0 }
        switch a {
        case .mean: return v.reduce(0, +) / Double(v.count)
        case .sum: return v.reduce(0, +)
        case .max: return v.max() ?? 0
        case .min: return v.min() ?? 0
        case .last: return v.last ?? 0
        }
    }

    static func weeklyTrend(_ pts: [ValuePoint]) -> Double? {
        guard pts.count >= 3, let first = pts.first?.date else { return nil }
        let fit = Biomech.linearFit(pts.map { (x: $0.date.timeIntervalSince(first) / 86400, y: $0.value) })
        return fit.map { $0.b * 7 }
    }

    /// Minute-level heart rate (or breathing) for one day, read from disk
    static func minuteSeries(_ day: Date, _ value: @escaping (MinuteRecord) -> Double?) -> [ValuePoint] {
        let start = Calendar.current.startOfDay(for: day)
        return DataStore.shared.minutes(from: start, to: start.addingTimeInterval(86400))
            .compactMap { m in value(m).map { ValuePoint(date: m.date, value: $0) } }
    }

    static func catalog(engine: AnalysisEngine, tests: TestStore, logs: LogStore = .shared,
                        pedo: PedometerStore = .shared) -> [MetricDef] {
        let nights = engine.nights
        let loads = engine.loads
        func nightPts(_ f: @escaping (NightSummary) -> Double?) -> () -> [ValuePoint] {
            { nights.compactMap { n in f(n).map { ValuePoint(date: n.date, value: $0) } } }
        }
        func loadPts(_ f: @escaping (DayLoad) -> Double?) -> () -> [ValuePoint] {
            { loads.compactMap { d in f(d).map { ValuePoint(date: d.date, value: $0) } } }
        }
        func pedoPts(_ f: @escaping (StepDay) -> Double) -> () -> [ValuePoint] {
            {
                pedo.days.values.sorted { $0.key < $1.key }.compactMap { d in
                    DayKey.date(d.key).map { ValuePoint(date: $0, value: d.key == DayKey.key(Date()) && f(d) == Double(d.steps) ? Double(pedo.steps(d.key) ?? d.steps) : f(d)) }
                }
            }
        }
        let hourly: (Date) -> [ValuePoint] = { day in
            guard let d = pedo.days[DayKey.key(day)] else { return [] }
            let start = Calendar.current.startOfDay(for: day)
            return d.hours.enumerated().map { ValuePoint(date: start.addingTimeInterval(Double($0.offset) * 3600), value: Double($0.element)) }
        }

        let charges = engine.chargeMap
        return [
            // NOOP-style scores
            MetricDef(id: "charge", title: "Charge", unit: "/100", icon: "drop.fill", color: Theme.recovery,
                      area: .recovery,
                      explanation: "Ta récupération de 0 à 100 : VFC (55 %), FC au repos (20 %), qualité du sommeil (15 %), respiration (5 %) et effort de la veille (5 %), comparés à ta normale des 30 dernières nuits. Vert ≥ 67, jaune 34–66, rouge < 34. Modèle inspiré de NOOP.",
                      points: {
                          charges.values.compactMap { c in
                              guard let sc = c.score, let d = DayKey.date(c.key) else { return nil }
                              return ValuePoint(date: d, value: sc)
                          }.sorted { $0.date < $1.date }
                      }),
            MetricDef(id: "effort", title: "Effort", unit: "/100", icon: "flame.circle.fill", color: Theme.speed,
                      style: .bar, area: .activity,
                      explanation: "Charge cardiovasculaire de la journée sur une échelle logarithmique de 0 à 100 (zones à 50/60/70/80/90 % de ta réserve cardiaque). Inspiré du Strain WHOOP via NOOP.",
                      points: loadPts { $0.effort }),
            MetricDef(id: "stress", title: "Stress (Baevsky)", unit: "", icon: "waveform.path.ecg.rectangle", color: Theme.decel,
                      higherIsBetter: false, style: .bar, area: .mind,
                      explanation: "Indice de stress de Baevsky calculé sur tes battements quand tu es immobile (médiane de la journée). Moins de 100 : calme ; 100–300 : normal ; 300–600 : tension ; plus de 600 : stress élevé.",
                      points: loadPts { $0.stressDay }),
            MetricDef(id: "mood", title: "Humeur", unit: "/5", icon: "face.smiling", color: Theme.jump,
                      style: .point, area: .mind,
                      explanation: "Ton humeur notée dans le Journal (1 à 5).",
                      points: {
                          JournalStore.shared.days.compactMap { k, d in
                              guard let m = d.mood, let date = DayKey.date(k) else { return nil }
                              return ValuePoint(date: date, value: Double(m))
                          }.sorted { $0.date < $1.date }
                      }),
            // Recovery
            MetricDef(id: "readiness", title: "Forme du matin", unit: "/100", icon: "bolt.heart.fill", color: Theme.recovery,
                      area: .recovery,
                      explanation: "Ton score de forme du matin va de 1 à 100. Il combine ta VFC nocturne, ta FC au repos et ton sommeil, comparés à ta normale. 65 à 100 : élevée ; 30 à 64 : modérée ; 1 à 29 : faible.",
                      points: { engine.scores.map { ValuePoint(date: $0.date, value: Double($0.score)) } }),

            // Heart
            MetricDef(id: "hr", title: "Fréquence cardiaque", unit: "bpm", icon: "heart.fill", color: Theme.heart,
                      higherIsBetter: false, area: .heart,
                      explanation: "Fréquence cardiaque moyenne de la journée. La vue Jour montre chaque minute.",
                      points: loadPts { $0.hrAvg }, intraday: { day in Metrics.minuteSeries(day) { $0.hr } }),
            MetricDef(id: "rhr", title: "FC au repos", unit: "bpm", icon: "heart.fill", color: Theme.heart,
                      higherIsBetter: false, area: .heart,
                      explanation: "Moyenne sur 30 minutes la plus basse de la nuit. Une hausse de plusieurs jours signale fatigue, stress ou début de maladie ; une baisse sur des mois, un meilleur cardio.",
                      points: nightPts { $0.rhr }),
            MetricDef(id: "hrv", title: "Variabilité cardiaque", unit: "ms", icon: "waveform.path.ecg", color: Theme.recovery,
                      area: .heart,
                      explanation: "VFC nocturne (RMSSD) sur les 4 premières heures de sommeil. Reflète ton système nerveux parasympathique : plus elle est haute par rapport à ta normale, mieux tu récupères.",
                      points: nightPts { $0.rmssd }),
            MetricDef(id: "vo2rest", title: "VO2max", unit: "ml/kg/min", icon: "lungs.fill", color: Theme.heart,
                      digits: 1, area: .fitness,
                      explanation: "Estimation quotidienne (formule d'Uth : 15,3 × FC max ÷ FC repos). Le test de Cooper donne une valeur plus fiable.",
                      points: { engine.vo2Points }),
            MetricDef(id: "episodes", title: "Réponses du corps", unit: "", icon: "waveform.badge.exclamationmark", color: Theme.decel,
                      higherIsBetter: false, aggregation: .sum, style: .bar, area: .mind,
                      explanation: "Moments où ton cœur s'accélère et ta VFC chute alors que tu es immobile : stress, caféine, début de maladie…",
                      points: loadPts { Double($0.episodes) }),

            // Sleep
            MetricDef(id: "sleep", title: "Sommeil", unit: "h", icon: "moon.zzz.fill", color: Theme.sleep,
                      digits: 1, style: .bar, goal: Prefs.sleepTarget, area: .sleep,
                      explanation: "Durée de ton sommeil principal, détectée par la posture et les mouvements de la ceinture.",
                      points: nightPts { $0.sleepHours }),
            MetricDef(id: "sleepScore", title: "Score de sommeil", unit: "/100", icon: "bed.double.fill", color: Theme.sleep,
                      area: .sleep,
                      explanation: "Durée par rapport à ton objectif, efficacité, part de sommeil profond et paradoxal, calme de la nuit. 80+ excellent ; 65–79 réparateur ; 50–64 moyen ; moins de 50 peu réparateur.",
                      points: nightPts { $0.sleepScore.map(Double.init) }),
            MetricDef(id: "deep", title: "Sommeil profond", unit: "min", icon: "moon.fill", color: Theme.sleep,
                      style: .bar, area: .sleep,
                      explanation: "Estimé par un rythme cardiaque bas et très régulier, une VFC haute et l'immobilité. Récupération physique : en général 15 à 25 % de la nuit.",
                      points: nightPts { $0.deepMin.map(Double.init) }),
            MetricDef(id: "rem", title: "Sommeil paradoxal", unit: "min", icon: "sparkles", color: Theme.decel,
                      style: .bar, area: .sleep,
                      explanation: "Estimé par un rythme cardiaque plus rapide et irrégulier avec le corps immobile, surtout en fin de nuit. Mémoire et apprentissage moteur : en général 20 à 25 % de la nuit.",
                      points: nightPts { $0.remMin.map(Double.init) }),

            // Breathing
            MetricDef(id: "respNight", title: "Respiration (nuit)", unit: "resp/min", icon: "lungs.fill", color: Theme.speed,
                      digits: 1, higherIsBetter: false, area: .respiration,
                      explanation: "Fréquence respiratoire médiane pendant ton sommeil (mouvements de la poitrine ou variations du rythme cardiaque). Très stable d'une nuit à l'autre : une hausse nette peut signaler fatigue ou début de maladie.",
                      points: nightPts { $0.resp }, intraday: { day in Metrics.minuteSeries(day) { $0.br } }),
            MetricDef(id: "respDay", title: "Respiration (repos)", unit: "resp/min", icon: "wind", color: Theme.speed,
                      digits: 1, higherIsBetter: false, area: .respiration,
                      explanation: "Fréquence respiratoire médiane de la journée, mesurée quand tu es immobile. Au repos, un adulte est souvent entre 12 et 20 respirations par minute.",
                      points: loadPts { $0.respRest }, intraday: { day in Metrics.minuteSeries(day) { $0.br } }),

            // Activity
            MetricDef(id: "steps", title: "Pas", unit: "pas", icon: "shoeprints.fill", color: Theme.recovery,
                      aggregation: .sum, style: .bar, goal: Double(Prefs.stepGoal), area: .activity,
                      explanation: "Pas comptés par ton iPhone (quand tu l'as sur toi). iOS ne garde que 7 jours : Récup les enregistre au fur et à mesure.",
                      points: pedoPts { Double($0.steps) }, intraday: hourly),
            MetricDef(id: "distance", title: "Distance", unit: "km", icon: "location.fill", color: Theme.recovery,
                      digits: 2, aggregation: .sum, style: .bar, area: .activity,
                      explanation: "Distance parcourue à pied, mesurée par l'iPhone.",
                      points: pedoPts { $0.distance / 1000 }),
            MetricDef(id: "floors", title: "Étages", unit: "", icon: "stairs", color: Theme.recovery,
                      aggregation: .sum, style: .bar, goal: 10, area: .activity,
                      explanation: "Étages montés, mesurés par le baromètre de l'iPhone.",
                      points: pedoPts { Double($0.floors) }),
            MetricDef(id: "azm", title: "Minutes en zone active", unit: "min", icon: "bolt.fill", color: Theme.activity,
                      aggregation: .sum, style: .bar, goal: Double(Prefs.azmGoal) / 7, area: .activity,
                      explanation: "1 minute par minute en zone brûle-graisses (40–59 % de ta réserve cardiaque), 2 minutes par minute en zone cardio ou pic (60 % et plus). Objectif santé : 150 par semaine.",
                      points: loadPts { $0.azm.map(Double.init) }),
            MetricDef(id: "kcal", title: "Énergie dépensée", unit: "kcal", icon: "flame.fill", color: Theme.activity,
                      aggregation: .sum, style: .bar, area: .activity,
                      explanation: "Calories brûlées sur la journée : métabolisme de repos (Mifflin-St Jeor) + effort mesuré par ta fréquence cardiaque (formule de Keytel).",
                      points: loadPts { $0.kcal }),
            MetricDef(id: "hourly", title: "Activité horaire", unit: "h sur 9", icon: "clock.fill", color: Theme.recovery,
                      aggregation: .sum, style: .bar, goal: 9, area: .activity,
                      explanation: "Nombre d'heures entre 9 h et 18 h où tu as bougé (250 pas ou plus dans l'heure, ou mouvement détecté par la ceinture).",
                      points: {
                          loads.compactMap { d in
                              let v = pedo.activeHours(d.key) ?? d.accActiveHours
                              return v.map { ValuePoint(date: d.date, value: Double($0)) }
                          }
                      }),
            MetricDef(id: "exercise", title: "Exercices", unit: "séances", icon: "figure.run", color: Theme.activity,
                      aggregation: .sum, style: .bar, area: .activity,
                      explanation: "Séances détectées automatiquement : au moins 10 minutes au-dessus de 40 % de ta réserve cardiaque.",
                      points: loadPts { $0.workouts.map { Double($0.count) } }),
            MetricDef(id: "load", title: "Charge cardio", unit: "TRIMP", icon: "chart.bar.fill", color: Theme.activity,
                      aggregation: .sum, style: .bar, area: .activity,
                      explanation: "TRIMP de Banister : effort cardiaque de la journée, pondéré par l'intensité. Le « cardio hebdo » compare ta semaine à ton objectif.",
                      points: loadPts { $0.trimp }),
            MetricDef(id: "active", title: "Minutes actives", unit: "min", icon: "figure.walk", color: Theme.activity,
                      aggregation: .sum, style: .bar, area: .activity,
                      explanation: "Minutes où tu bouges franchement ou où ton cœur dépasse 40 % de ta réserve cardiaque.",
                      points: loadPts { Double($0.activeMin) }),

            // Body & nutrition (entries)
            MetricDef(id: "weight", title: "Poids", unit: "kg", icon: "scalemass.fill", color: Theme.decel,
                      digits: 1, higherIsBetter: false, aggregation: .last, style: .point, log: .weight, area: .body,
                      explanation: "Il est normal que le poids varie dans la journée selon ce que tu manges, l'hydratation et le moment de la pesée. Pèse-toi idéalement le matin à jeun.",
                      points: { logs.daily(.weight, key: "kg") }),
            MetricDef(id: "bodyFat", title: "Masse grasse", unit: "%", icon: "percent", color: Theme.decel,
                      digits: 1, higherIsBetter: false, aggregation: .last, style: .point, log: .bodyFat, area: .body,
                      explanation: "Pourcentage de masse grasse saisi (balance, pince…).",
                      points: { logs.daily(.bodyFat, key: "pct") }),
            MetricDef(id: "kcalIn", title: "Apport calorique", unit: "kcal", icon: "fork.knife", color: Theme.power,
                      aggregation: .sum, style: .bar, log: .food, area: .nutrition,
                      explanation: "Calories mangées, d'après tes saisies de repas. Compare-les à ton énergie dépensée.",
                      points: { logs.daily(.food, key: "kcal") }),
            MetricDef(id: "carbs", title: "Glucides", unit: "g", icon: "leaf", color: Theme.power,
                      aggregation: .sum, style: .bar, log: .food, area: .nutrition,
                      explanation: "Glucides saisis : le carburant des efforts intenses.",
                      points: { logs.daily(.food, key: "carbs") }),
            MetricDef(id: "fat", title: "Lipides", unit: "g", icon: "drop.triangle", color: Theme.power,
                      aggregation: .sum, style: .bar, log: .food, area: .nutrition,
                      explanation: "Lipides saisis.",
                      points: { logs.daily(.food, key: "fat") }),
            MetricDef(id: "protein", title: "Protéines", unit: "g", icon: "fish", color: Theme.power,
                      aggregation: .sum, style: .bar, log: .food, area: .nutrition,
                      explanation: "Protéines saisies. Pour un sportif en développement musculaire, on vise souvent 1,6 à 2 g par kg de poids.",
                      points: { logs.daily(.food, key: "protein") }),
            MetricDef(id: "water", title: "Hydratation", unit: "ml", icon: "drop.fill", color: Theme.speed,
                      aggregation: .sum, style: .bar, goal: Prefs.waterGoal, log: .water, area: .nutrition,
                      explanation: "Eau bue, d'après tes saisies.",
                      points: { logs.daily(.water, key: "ml") }),
            MetricDef(id: "bpSys", title: "Tension (systolique)", unit: "mmHg", icon: "heart.text.square", color: Theme.heart,
                      higherIsBetter: false, aggregation: .last, style: .point, log: .bloodPressure, area: .vitals,
                      explanation: "Tension artérielle saisie (chiffre du haut).",
                      points: { logs.daily(.bloodPressure, key: "sys") }),
            MetricDef(id: "glucose", title: "Glycémie", unit: "mg/dL", icon: "drop.circle", color: Theme.heart,
                      higherIsBetter: false, aggregation: .last, style: .point, log: .glucose, area: .vitals,
                      explanation: "Glycémie saisie.",
                      points: { logs.daily(.glucose, key: "mgdl") }),
            MetricDef(id: "temp", title: "Température", unit: "°C", icon: "thermometer.medium", color: Theme.heart,
                      digits: 1, higherIsBetter: false, aggregation: .last, style: .point, log: .temperature, area: .vitals,
                      explanation: "Température corporelle saisie.",
                      points: { logs.daily(.temperature, key: "c") }),
            MetricDef(id: "mindful", title: "Pleine conscience", unit: "min", icon: "leaf.fill", color: Theme.recovery,
                      aggregation: .sum, style: .bar, log: .mindful, area: .mind,
                      explanation: "Minutes de respiration guidée ou de méditation. Quelques minutes par jour aident à réduire le stress et à mieux dormir.",
                      points: { logs.daily(.mindful, key: "min") }),

            // Performance tests
            MetricDef(id: "cmj", title: "Détente (CMJ)", unit: "cm", icon: "figure.jumprope", color: Theme.jump,
                      digits: 1, aggregation: .max, sparse: true, style: .point, area: .fitness,
                      explanation: "Hauteur de saut avec contre-mouvement, mains sur les hanches.",
                      points: { tests.points(.cmj, key: "h") }),
            MetricDef(id: "sj", title: "Squat jump", unit: "cm", icon: "figure.jumprope", color: Theme.jump,
                      digits: 1, aggregation: .max, sparse: true, style: .point, area: .fitness,
                      explanation: "Hauteur de saut depuis la position accroupie, sans élan.",
                      points: { tests.points(.sj, key: "h") }),
            MetricDef(id: "approach", title: "Saut avec élan", unit: "cm", icon: "figure.run.circle", color: Theme.jump,
                      digits: 1, aggregation: .max, sparse: true, style: .point, area: .fitness,
                      explanation: "Hauteur de saut avec course d'élan.",
                      points: { tests.points(.approach, key: "h") }),
            MetricDef(id: "rsi", title: "RSI (drop jump)", unit: "", icon: "arrow.down.to.line.compact", color: Theme.power,
                      digits: 2, aggregation: .max, sparse: true, style: .point, area: .fitness,
                      explanation: "Indice de force réactive : hauteur ÷ temps de contact. Au-dessus de 2, c'est très réactif.",
                      points: { tests.points(.dropJump, key: "rsi") }),
            MetricDef(id: "pmax", title: "Puissance max (saut)", unit: "W/kg", icon: "bolt.fill", color: Theme.power,
                      digits: 1, aggregation: .max, sparse: true, style: .point, area: .fitness,
                      explanation: "Pmax = F0 × V0 ÷ 4, issue de ton profil force-vitesse en saut.",
                      points: { tests.points(.fvJump, key: "Pmax") }),
            MetricDef(id: "fvratio", title: "Profil F-V", unit: "% optimal", icon: "chart.line.downtrend.xyaxis", color: Theme.power,
                      aggregation: .last, sparse: true, style: .point, area: .fitness,
                      explanation: "Pente de ton profil ÷ pente optimale. 100 % = profil parfait pour sauter haut. Moins de 90 % : déficit de force ; plus de 110 % : déficit de vitesse.",
                      points: { tests.points(.fvJump, key: "ratio") }),
            MetricDef(id: "t30", title: "Sprint 30 m", unit: "s", icon: "hare.fill", color: Theme.speed,
                      digits: 2, higherIsBetter: false, aggregation: .min, sparse: true, style: .point, area: .fitness,
                      explanation: "Temps sur 30 m départ arrêté.",
                      points: { tests.points(.sprint, key: "t30") }),
            MetricDef(id: "vmax", title: "Vitesse max", unit: "m/s", icon: "speedometer", color: Theme.speed,
                      digits: 2, aggregation: .max, sparse: true, style: .point, area: .fitness,
                      explanation: "Vitesse maximale modélisée à partir de tes temps de passage.",
                      points: { tests.points(.sprint, key: "vmax") }),
            MetricDef(id: "ruffier", title: "Indice de Ruffier", unit: "", icon: "heart.circle", color: Theme.heart,
                      digits: 1, higherIsBetter: false, aggregation: .min, sparse: true, style: .point, area: .fitness,
                      explanation: "Moins de 5 : très bon ; 5 à 10 : bon ; 10 à 15 : moyen ; plus de 15 : faible.",
                      points: { tests.points(.ruffier, key: "ruffier") }),
            MetricDef(id: "cooper", title: "VO2max (Cooper)", unit: "ml/kg/min", icon: "lungs.fill", color: Theme.heart,
                      digits: 1, aggregation: .max, sparse: true, style: .point, area: .fitness,
                      explanation: "VO2max estimée à partir de la distance courue en 12 minutes.",
                      points: { tests.points(.cooper, key: "vo2") }),
            MetricDef(id: "decel", title: "Décélération", unit: "m/s²", icon: "hand.raised.fill", color: Theme.decel,
                      digits: 1, aggregation: .max, sparse: true, style: .point, area: .fitness,
                      explanation: "Freinage moyen lors du test de freinage.",
                      points: { tests.points(.braking, key: "decel") }),
            MetricDef(id: "conversion", title: "Conversion élan → hauteur", unit: "%", icon: "arrow.up.right", color: Theme.decel,
                      aggregation: .max, sparse: true, style: .point, area: .fitness,
                      explanation: "Part de ta vitesse d'élan transformée en vitesse verticale supplémentaire au décollage.",
                      points: { tests.points(.approach, key: "conv") }),
        ]
    }
}
