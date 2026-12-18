import Foundation
import SwiftUI

struct ValuePoint: Identifiable, Equatable {
    let date: Date
    let value: Double
    var id: Date { date }
}

enum ChartPeriod: String, CaseIterable, Identifiable {
    case week = "7 j", month = "1 mois", quarter = "3 mois", half = "6 mois", year = "1 an"
    var id: String { rawValue }

    var days: Int {
        switch self {
        case .week: return 7
        case .month: return 30
        case .quarter: return 91
        case .half: return 182
        case .year: return 365
        }
    }

    /// Long periods are grouped by week so the chart stays readable
    var groupsByWeek: Bool { self == .half || self == .year }

    var start: Date {
        Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: Date())) ?? Date()
    }
}

enum Aggregation { case mean, sum, max, min }

struct MetricDef: Identifiable {
    let id: String
    let title: String
    let unit: String
    let icon: String
    let color: Color
    let digits: Int
    let higherIsBetter: Bool
    let aggregation: Aggregation
    let sparse: Bool              // tests: few points, never grouped
    let explanation: String
    let points: () -> [ValuePoint]

    func format(_ v: Double) -> String {
        String(format: "%.\(digits)f", v)
    }

    /// Points for a period, grouped by week for long periods
    func series(_ p: ChartPeriod) -> [ValuePoint] {
        let start = p.start
        let raw = points().filter { $0.date >= start }
        guard p.groupsByWeek, !sparse else { return raw }
        let cal = Calendar.current
        var groups: [Date: [Double]] = [:]
        for pt in raw {
            let wk = cal.dateInterval(of: .weekOfYear, for: pt.date)?.start ?? pt.date
            groups[wk, default: []].append(pt.value)
        }
        return groups.keys.sorted().map { k in
            ValuePoint(date: k, value: Metrics.aggregate(groups[k] ?? [], aggregation == .sum ? .mean : aggregation))
        }
    }

    /// Summary value for a period (mean, total, best…)
    func summary(_ p: ChartPeriod) -> Double? {
        let v = points().filter { $0.date >= p.start }.map { $0.value }
        guard !v.isEmpty else { return nil }
        return Metrics.aggregate(v, aggregation)
    }

    var latest: ValuePoint? { points().last }
}

enum Metrics {
    static func aggregate(_ v: [Double], _ a: Aggregation) -> Double {
        guard !v.isEmpty else { return 0 }
        switch a {
        case .mean: return v.reduce(0, +) / Double(v.count)
        case .sum: return v.reduce(0, +)
        case .max: return v.max() ?? 0
        case .min: return v.min() ?? 0
        }
    }

    /// Simple trend: slope per week of a linear fit (in metric units)
    static func weeklyTrend(_ pts: [ValuePoint]) -> Double? {
        guard pts.count >= 3, let first = pts.first?.date else { return nil }
        let fit = Biomech.linearFit(pts.map { (x: $0.date.timeIntervalSince(first) / 86400, y: $0.value) })
        return fit.map { $0.b * 7 }
    }

    static func catalog(engine: AnalysisEngine, tests: TestStore) -> [MetricDef] {
        [
            MetricDef(id: "readiness", title: "Forme du matin", unit: "/100", icon: "bolt.heart.fill", color: Theme.recovery,
                      digits: 0, higherIsBetter: true, aggregation: .mean, sparse: false,
                      explanation: "Score de récupération calculé chaque matin à partir de ta VFC nocturne, de ta FC au repos et de ton sommeil, comparés à ta normale. 65 et plus : bien récupéré ; 30 à 64 : normal ; 29 et moins : fatigue.",
                      points: { engine.scores.map { ValuePoint(date: $0.date, value: Double($0.score)) } }),
            MetricDef(id: "hrv", title: "VFC nocturne", unit: "ms", icon: "waveform.path.ecg", color: Theme.recovery,
                      digits: 0, higherIsBetter: true, aggregation: .mean, sparse: false,
                      explanation: "Variabilité de la fréquence cardiaque (RMSSD) pendant les 4 premières heures de sommeil. Reflète l'activité du système parasympathique : plus elle est haute par rapport à ta normale, mieux tu récupères.",
                      points: { engine.nights.compactMap { n in n.rmssd.map { ValuePoint(date: n.date, value: $0) } } }),
            MetricDef(id: "rhr", title: "FC au repos", unit: "bpm", icon: "heart.fill", color: Theme.heart,
                      digits: 0, higherIsBetter: false, aggregation: .mean, sparse: false,
                      explanation: "Moyenne sur 30 minutes la plus basse de la nuit. Une hausse de plusieurs jours signale fatigue, stress ou début de maladie ; une baisse sur des mois, un meilleur cardio.",
                      points: { engine.nights.compactMap { n in n.rhr.map { ValuePoint(date: n.date, value: $0) } } }),
            MetricDef(id: "sleep", title: "Sommeil", unit: "h", icon: "moon.zzz.fill", color: Theme.sleep,
                      digits: 1, higherIsBetter: true, aggregation: .mean, sparse: false,
                      explanation: "Durée de sommeil détectée par la posture et les mouvements de la ceinture.",
                      points: { engine.nights.map { ValuePoint(date: $0.date, value: $0.sleepHours) } }),
            MetricDef(id: "load", title: "Charge d'entraînement", unit: "TRIMP", icon: "flame.fill", color: Theme.activity,
                      digits: 0, higherIsBetter: true, aggregation: .sum, sparse: false,
                      explanation: "TRIMP de Banister : temps passé à chaque intensité cardiaque, pondéré par l'intensité. Sur une période, c'est le total.",
                      points: { engine.loads.map { ValuePoint(date: $0.date, value: $0.trimp) } }),
            MetricDef(id: "active", title: "Minutes actives", unit: "min", icon: "figure.walk", color: Theme.activity,
                      digits: 0, higherIsBetter: true, aggregation: .mean, sparse: false,
                      explanation: "Minutes où tu bouges franchement ou où ton cœur dépasse 40 % de ta réserve cardiaque.",
                      points: { engine.loads.map { ValuePoint(date: $0.date, value: Double($0.activeMin)) } }),
            MetricDef(id: "episodes", title: "Réponses du corps", unit: "", icon: "exclamationmark.bubble.fill", color: Theme.decel,
                      digits: 0, higherIsBetter: false, aggregation: .sum, sparse: false,
                      explanation: "Moments où ton cœur s'accélère et ta VFC chute alors que tu es immobile : stress, caféine, début de maladie…",
                      points: { engine.loads.map { ValuePoint(date: $0.date, value: Double($0.episodes)) } }),
            MetricDef(id: "vo2rest", title: "VO2max estimée (repos)", unit: "ml/kg/min", icon: "lungs.fill", color: Theme.heart,
                      digits: 1, higherIsBetter: true, aggregation: .mean, sparse: false,
                      explanation: "Estimation quotidienne par la formule d'Uth (15,3 × FC max ÷ FC repos). Utile pour la tendance ; le test de Cooper donne une valeur plus fiable.",
                      points: { engine.vo2Points }),
            MetricDef(id: "cmj", title: "Détente (CMJ)", unit: "cm", icon: "figure.jumprope", color: Theme.jump,
                      digits: 1, higherIsBetter: true, aggregation: .max, sparse: true,
                      explanation: "Hauteur de saut avec contre-mouvement, mains sur les hanches.",
                      points: { tests.points(.cmj, key: "h") }),
            MetricDef(id: "sj", title: "Squat jump", unit: "cm", icon: "figure.jumprope", color: Theme.jump,
                      digits: 1, higherIsBetter: true, aggregation: .max, sparse: true,
                      explanation: "Hauteur de saut depuis la position accroupie, sans élan.",
                      points: { tests.points(.sj, key: "h") }),
            MetricDef(id: "approach", title: "Saut avec élan", unit: "cm", icon: "figure.run.circle", color: Theme.jump,
                      digits: 1, higherIsBetter: true, aggregation: .max, sparse: true,
                      explanation: "Hauteur de saut avec course d'élan.",
                      points: { tests.points(.approach, key: "h") }),
            MetricDef(id: "rsi", title: "RSI (drop jump)", unit: "", icon: "arrow.down.to.line.compact", color: Theme.power,
                      digits: 2, higherIsBetter: true, aggregation: .max, sparse: true,
                      explanation: "Indice de force réactive : hauteur ÷ temps de contact. Au-dessus de 2, c'est très réactif.",
                      points: { tests.points(.dropJump, key: "rsi") }),
            MetricDef(id: "pmax", title: "Puissance max (saut)", unit: "W/kg", icon: "bolt.fill", color: Theme.power,
                      digits: 1, higherIsBetter: true, aggregation: .max, sparse: true,
                      explanation: "Pmax = F0 × V0 ÷ 4, issue de ton profil force-vitesse en saut.",
                      points: { tests.points(.fvJump, key: "Pmax") }),
            MetricDef(id: "fvratio", title: "Profil F-V (% de l'optimal)", unit: "%", icon: "chart.line.downtrend.xyaxis", color: Theme.power,
                      digits: 0, higherIsBetter: true, aggregation: .mean, sparse: true,
                      explanation: "Pente de ton profil ÷ pente optimale. 100 % = profil parfait pour sauter haut. Moins de 90 % : il te manque de la force ; plus de 110 % : il te manque de la vitesse.",
                      points: { tests.points(.fvJump, key: "ratio") }),
            MetricDef(id: "t30", title: "Sprint 30 m", unit: "s", icon: "hare.fill", color: Theme.speed,
                      digits: 2, higherIsBetter: false, aggregation: .min, sparse: true,
                      explanation: "Temps sur 30 m départ arrêté.",
                      points: { tests.points(.sprint, key: "t30") }),
            MetricDef(id: "vmax", title: "Vitesse max", unit: "m/s", icon: "speedometer", color: Theme.speed,
                      digits: 2, higherIsBetter: true, aggregation: .max, sparse: true,
                      explanation: "Vitesse maximale modélisée à partir de tes temps de passage.",
                      points: { tests.points(.sprint, key: "vmax") }),
            MetricDef(id: "ruffier", title: "Indice de Ruffier", unit: "", icon: "heart.circle", color: Theme.heart,
                      digits: 1, higherIsBetter: false, aggregation: .min, sparse: true,
                      explanation: "Moins de 5 : très bon ; 5 à 10 : bon ; 10 à 15 : moyen ; plus de 15 : faible.",
                      points: { tests.points(.ruffier, key: "ruffier") }),
            MetricDef(id: "cooper", title: "VO2max (Cooper)", unit: "ml/kg/min", icon: "lungs.fill", color: Theme.heart,
                      digits: 1, higherIsBetter: true, aggregation: .max, sparse: true,
                      explanation: "VO2max estimée à partir de la distance courue en 12 minutes.",
                      points: { tests.points(.cooper, key: "vo2") }),
            MetricDef(id: "decel", title: "Décélération", unit: "m/s²", icon: "hand.raised.fill", color: Theme.decel,
                      digits: 1, higherIsBetter: true, aggregation: .max, sparse: true,
                      explanation: "Freinage moyen lors du test de freinage. Plus c'est haut, plus tu t'arrêtes vite.",
                      points: { tests.points(.braking, key: "decel") }),
            MetricDef(id: "conversion", title: "Conversion élan → hauteur", unit: "%", icon: "arrow.up.right", color: Theme.decel,
                      digits: 0, higherIsBetter: true, aggregation: .max, sparse: true,
                      explanation: "Part de ta vitesse d'élan transformée en vitesse verticale supplémentaire au décollage (par rapport à ton CMJ).",
                      points: { tests.points(.approach, key: "conv") }),
        ]
    }
}
