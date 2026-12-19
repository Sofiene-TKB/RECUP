import Foundation
import SwiftUI

// Algorithms in this file are independent re-implementations of ideas documented in NOOP
// (github.com/ryanbr/noop, PolyForm Noncommercial 1.0.0, "Copyright 2026 NoopApp"),
// adapted to the Polar H10 data of Récup. Non-medical, approximate.

// MARK: - Stress index (Baevsky)

enum Stress {
    /// SI = AMo / (2 · Mo · MxDMn) on a 50 ms histogram of R-R intervals (in seconds).
    static func baevsky(_ rrMs: [Double]) -> Double? {
        let rr = rrMs.filter { $0 >= 300 && $0 <= 2000 }.map { $0 / 1000 }
        guard rr.count >= 60, let lo = rr.min(), let hi = rr.max(), hi - lo > 0.001 else { return nil }
        var bins: [Int: Int] = [:]
        for x in rr { bins[Int(x / 0.05), default: 0] += 1 }
        guard let mode = bins.max(by: { $0.value < $1.value }) else { return nil }
        let mo = (Double(mode.key) + 0.5) * 0.05
        let amo = Double(mode.value) / Double(rr.count) * 100
        return amo / (2 * mo * (hi - lo))
    }

    static func label(_ si: Double) -> String {
        if si < 100 { return "Calme" }
        if si < 300 { return "Normal" }
        if si < 600 { return "Tension" }
        return "Stress élevé"
    }

    static func color(_ si: Double) -> Color {
        if si < 100 { return Theme.recovery }
        if si < 300 { return Theme.speed }
        if si < 600 { return Theme.caution }
        return Theme.alert
    }
}

// MARK: - Confidence

enum Confidence: String {
    case calibrating = "Calibrage", building = "En construction", solid = "Solide"
    var color: Color {
        switch self {
        case .calibrating: return .gray
        case .building: return Theme.caution
        case .solid: return Theme.recovery
        }
    }
}

// MARK: - Charge (recovery 0–100)

struct ChargeResult {
    var key: String
    var score: Double?            // nil while calibrating
    var confidence: Confidence
    var nightsInBaseline: Int
    var drivers: [(name: String, weight: Double, z: Double)]

    var band: String {
        guard let s = score else { return "Calibrage" }
        if s >= 67 { return "Vert" }
        if s >= 34 { return "Jaune" }
        return "Rouge"
    }
    var color: Color {
        guard let s = score else { return .gray }
        if s >= 67 { return Theme.recovery }
        if s >= 34 { return Theme.caution }
        return Theme.heart
    }
}

enum Intelligence {
    // Charge weights (NOOP's documented model)
    static let wHRV = 0.55, wRHR = 0.20, wSleep = 0.15, wResp = 0.05, wBalance = 0.05

    static func meanSD(_ v: [Double]) -> (Double, Double)? {
        guard v.count >= 2 else { return nil }
        let m = v.reduce(0, +) / Double(v.count)
        let sd = (v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count - 1)).squareRoot()
        return (m, sd)
    }

    static func clampZ(_ z: Double) -> Double { min(3, max(-3, z)) }

    /// Z-score composite squashed by a logistic: Z = 0 → ~58 (population average), ±2 → red/green
    static func charges(nights: [NightSummary], loads: [DayLoad]) -> [String: ChargeResult] {
        var out: [String: ChargeResult] = [:]
        let sorted = nights.sorted { $0.key < $1.key }
        let loadBy = Dictionary(loads.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for (i, n) in sorted.enumerated() {
            guard let hrv = n.rmssd else { continue }
            let prior = Array(sorted[max(0, i - 30)..<i])
            let lnBase = prior.compactMap { $0.rmssd.map { log($0) } }
            guard lnBase.count >= 7, case let (mH, sdH)? = meanSD(lnBase) else {
                out[n.key] = ChargeResult(key: n.key, score: nil, confidence: .calibrating, nightsInBaseline: lnBase.count, drivers: [])
                continue
            }
            var terms: [(String, Double, Double)] = []
            terms.append(("Variabilité cardiaque", wHRV, clampZ((log(hrv) - mH) / max(sdH, 0.05))))
            if let r = n.rhr, case let (m, sd)? = meanSD(prior.compactMap { $0.rhr }) {
                terms.append(("FC au repos", wRHR, clampZ((m - r) / max(sd, 1))))
            }
            let eff = Double(n.asleepMin) / Double(max(n.asleepMin + n.awakeMin, 1))
            terms.append(("Qualité du sommeil", wSleep, clampZ((eff - 0.85) / 0.12)))
            if let br = n.resp, case let (m, sd)? = meanSD(prior.compactMap { $0.resp }) {
                terms.append(("Respiration", wResp, clampZ((m - br) / max(sd, 0.5))))
            }
            // Activity balance: yesterday's effort vs your usual effort
            if let day = DayKey.date(n.key) {
                let yKey = DayKey.key(day.addingTimeInterval(-86400 + 3600))
                let hist = loads.filter { $0.key < yKey }.suffix(28).compactMap { $0.effort }
                if let ye = loadBy[yKey]?.effort, case let (m, sd)? = meanSD(hist) {
                    terms.append(("Effort de la veille", wBalance, clampZ(-(ye - m) / max(sd, 5))))
                }
            }
            let wsum = terms.map { $0.1 }.reduce(0, +)
            let Z = terms.map { $0.1 * $0.2 }.reduce(0, +) / max(wsum, 0.0001)
            let score = 100 / (1 + exp(-1.6 * (Z + 0.2)))
            out[n.key] = ChargeResult(key: n.key, score: score,
                                      confidence: lnBase.count >= 30 ? .solid : .building,
                                      nightsInBaseline: lnBase.count,
                                      drivers: terms.map { (name: $0.0, weight: $0.1 / wsum, z: $0.2) })
        }
        return out
    }

    // MARK: - Day read (Primed / Balanced / Strained / Run down)

    enum Flag { case good, neutral, watch, bad
        var color: Color {
            switch self {
            case .good: return Theme.recovery
            case .neutral: return .gray
            case .watch: return Theme.caution
            case .bad: return Theme.heart
            }
        }
        var icon: String {
            switch self {
            case .good: return "arrow.up.circle.fill"
            case .neutral: return "minus.circle.fill"
            case .watch: return "exclamationmark.circle.fill"
            case .bad: return "arrow.down.circle.fill"
            }
        }
    }

    struct Signal: Identifiable {
        let id: String
        let label: String
        let detail: String
        let flag: Flag
    }

    struct DayRead {
        var level: String
        var message: String
        var color: Color
        var signals: [Signal]
        var confidence: Confidence
    }

    static func flagFor(z: Double, watch: Double = 0.5, bad: Double = 1.0) -> Flag {
        if z >= 0.5 { return .good }
        if z > -watch { return .neutral }
        if z > -bad { return .watch }
        return .bad
    }

    static func dayRead(nights: [NightSummary], loads: [DayLoad]) -> DayRead {
        let todayKey = DayKey.key(Date())
        guard let last = nights.last, last.key == todayKey else {
            return DayRead(level: "Calibrage", message: "Porte la ceinture cette nuit : ta lecture du jour s'affichera au réveil.",
                           color: .gray, signals: [], confidence: .calibrating)
        }
        let prior = nights.filter { $0.key < last.key }.suffix(30)
        var signals: [Signal] = []
        if let h = last.rmssd, case let (m, sd)? = meanSD(prior.compactMap { $0.rmssd.map { log($0) } }), prior.count >= 7 {
            let z = (log(h) - m) / max(sd, 0.05)
            let f = flagFor(z: z)
            signals.append(Signal(id: "hrv", label: "VFC",
                                  detail: String(format: "%.0f ms (normale %.0f) · ", h, exp(m)) + (f == .good ? "au-dessus de ta normale" : f == .neutral ? "dans ta normale" : "en dessous de ta normale"), flag: f))
        }
        if let r = last.rhr, case let (m, sd)? = meanSD(prior.compactMap { $0.rhr }), prior.count >= 7 {
            let z = (m - r) / max(sd, 1)
            let f = flagFor(z: z)
            signals.append(Signal(id: "rhr", label: "FC au repos",
                                  detail: String(format: "%.0f bpm (normale %.0f) · ", r, m) + (z < -0.5 ? "plus haute que d'habitude" : "stable"), flag: f))
        }
        let respPrior = prior.compactMap { $0.resp }.filter { $0 >= 8 && $0 <= 25 }
        if let br = last.resp, br >= 8, br <= 25, case let (m, sd)? = meanSD(respPrior), respPrior.count >= 7 {
            let z = (m - br) / max(sd, 0.5)
            let f = flagFor(z: z, watch: 1.5, bad: 2.0)
            signals.append(Signal(id: "resp", label: "Respiration",
                                  detail: String(format: "%.1f /min (normale %.1f)", br, m) + (z <= -1.5 ? " · en hausse, signe précoce de fatigue ou de maladie" : ""), flag: f == .good ? .neutral : f))
        }
        let done = loads.filter { $0.key < todayKey }
        let t7 = done.suffix(7).map { $0.trimp }, t28 = done.suffix(28).map { $0.trimp }
        if t28.count >= 14 {
            let a = t7.reduce(0, +) / Double(max(t7.count, 1)), c = t28.reduce(0, +) / Double(t28.count)
            if c > 1 {
                let ratio = a / c
                let f: Flag = ratio < 0.8 ? .watch : (ratio < 1.3 ? .good : (ratio < 1.5 ? .watch : .bad))
                let text = ratio < 0.8 ? "en baisse, tu as de la marge" : (ratio < 1.3 ? "zone idéale" : (ratio < 1.5 ? "monte vite, surveille la fatigue" : "pic de charge, risque de blessure plus élevé"))
                signals.append(Signal(id: "acwr", label: "Charge 7 j / 28 j", detail: String(format: "%.2f · ", ratio) + text, flag: f))
            }
            if case let (m, sd)? = meanSD(t7), sd > 0, t7.count >= 7 {
                let mono = m / sd
                let f: Flag = mono >= 2.5 ? .bad : (mono >= 2.0 ? .watch : .neutral)
                signals.append(Signal(id: "mono", label: "Monotonie (Foster)",
                                      detail: String(format: "%.1f · ", mono) + (mono >= 2.0 ? "séances trop semblables, varie les intensités" : "bonne variété"), flag: f))
            }
        }
        guard !signals.isEmpty else {
            return DayRead(level: "Calibrage", message: "Encore quelques nuits et ta lecture du jour sera précise.",
                           color: .gray, signals: [], confidence: .calibrating)
        }
        let bad = signals.filter { $0.flag == .bad }, watch = signals.filter { $0.flag == .watch }, good = signals.filter { $0.flag == .good }
        let recoveryDown = signals.contains { ["hrv", "rhr", "resp"].contains($0.id) && $0.flag == .bad }
        let loadHigh = signals.contains { $0.id == "acwr" && $0.flag == .bad }
        let conf: Confidence = prior.count >= 30 ? .solid : (prior.count >= 7 ? .building : .calibrating)
        if bad.count >= 2 || (recoveryDown && loadHigh) {
            return DayRead(level: "À plat", message: "Plusieurs signaux sont en baisse. Journée de récupération : mobilité, marche, et vraie nuit ce soir.",
                           color: Theme.heart, signals: signals, confidence: conf)
        }
        if recoveryDown || loadHigh || bad.count >= 1 {
            return DayRead(level: "Sous tension", message: "Un signal clignote. Tu peux t'entraîner, mais garde le contrôle (technique, volume réduit) et soigne ta récupération.",
                           color: Theme.caution, signals: signals, confidence: conf)
        }
        if good.count >= 2 && watch.isEmpty {
            return DayRead(level: "Prêt", message: "Tes signaux sont alignés et ta charge est bien encaissée. Jour idéal pour une séance intense de détente ou de sprint.",
                           color: Theme.recovery, signals: signals, confidence: conf)
        }
        return DayRead(level: "Équilibré", message: "Rien ne clignote. Entraîne-toi aux sensations, ton corps tient bon.",
                       color: Theme.speed, signals: signals, confidence: conf)
    }

    // MARK: - Sleep debt (14 nights, 55 % of unmet need carried forward)

    struct SleepDebt {
        var debtMin: Double
        var needTonightMin: Double
        var nights: [(key: String, delta: Double)]
    }

    static func sleepDebt(nights: [NightSummary], needHours: Double) -> SleepDebt {
        let base = needHours * 60
        var debt = 0.0
        var list: [(key: String, delta: Double)] = []
        for n in nights.suffix(14) {
            let slept = n.sleepHours * 60
            let need = base + debt
            let short = need - slept
            debt = short > 0 ? short * 0.55 : 0
            if debt < 10 { debt = 0 }
            list.append((n.key, slept - base))
        }
        return SleepDebt(debtMin: debt, needTonightMin: base + debt, nights: list)
    }

    // MARK: - Tomorrow's Charge forecast

    struct Forecast {
        var value: Double
        var band: Double
        var nights: Int
    }

    static func forecast(charges: [String: ChargeResult], loads: [DayLoad], plannedSleepH: Double, needH: Double) -> Forecast? {
        let recent = charges.values.compactMap { c in c.score.map { (c.key, $0) } }.sorted { $0.0 < $1.0 }.suffix(14)
        guard recent.count >= 5 else { return nil }
        let vals = recent.map { $0.1 }
        let center = vals.reduce(0, +) / Double(vals.count)
        let todayKey = DayKey.key(Date())
        let efforts = loads.filter { $0.key < todayKey }.suffix(28).compactMap { $0.effort }
        var adj = 0.0
        if let te = loads.first(where: { $0.key == todayKey })?.effort, case let (m, sd)? = meanSD(efforts) {
            adj += max(-15, min(15, -8 * (te - m) / max(sd, 5)))
        }
        adj += 20 * max(-1, min(0.25, plannedSleepH / max(needH, 1) - 1))
        if vals.count >= 4, let fit = Biomech.linearFit(vals.suffix(7).enumerated().map { (x: Double($0.offset), y: $0.element) }) {
            adj += max(-5, min(5, -3 * fit.b))
        }
        let sd = meanSD(vals)?.1 ?? 10
        let band = max(8, sd) * (vals.count < 14 ? 1.3 : 1)
        return Forecast(value: min(100, max(0, center + adj)), band: band, nights: vals.count)
    }

    // MARK: - Behaviour insights (Welch t-test, Cohen's d)

    struct Effect: Identifiable {
        var id: String { tag + outcome }
        let tag: String
        let outcome: String
        let unit: String
        let meanWith: Double
        let meanWithout: Double
        let nWith: Int
        let nWithout: Int
        let d: Double
        let p: Double
        var delta: Double { meanWith - meanWithout }
        var significant: Bool { p < 0.05 && min(nWith, nWithout) >= 5 }
        var sentence: String {
            let dir = delta >= 0 ? "plus haute" : "plus basse"
            return String(format: "Après « %@ », ta %@ est %@ de %.1f %@ (%d jours vs %d).", tag, outcome.lowercased(), dir, abs(delta), unit, nWith, nWithout)
        }
    }

    static func normalCDF(_ x: Double) -> Double { 0.5 * (1 + erf(x / 2.0.squareRoot())) }

    static func effect(tag: String, outcome: String, unit: String, with a: [Double], without b: [Double]) -> Effect? {
        guard a.count >= 2, b.count >= 2, case let (m1, s1)? = meanSD(a), case let (m2, s2)? = meanSD(b) else { return nil }
        let n1 = Double(a.count), n2 = Double(b.count)
        let sp = (((n1 - 1) * s1 * s1 + (n2 - 1) * s2 * s2) / max(n1 + n2 - 2, 1)).squareRoot()
        let d = sp > 0 ? (m1 - m2) / sp : 0
        let se = (s1 * s1 / n1 + s2 * s2 / n2).squareRoot()
        let t = se > 0 ? (m1 - m2) / se : 0
        let p = 2 * (1 - normalCDF(abs(t)))
        return Effect(tag: tag, outcome: outcome, unit: unit, meanWith: m1, meanWithout: m2, nWith: a.count, nWithout: b.count, d: d, p: p)
    }

    /// Effect of each journal tag on the NEXT morning (Charge, VFC, sleep score, resting HR)
    static func insights(journal: JournalStore, charges: [String: ChargeResult], nights: [NightSummary]) -> [Effect] {
        let nightBy = Dictionary(nights.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let loggedDays = journal.days.keys.sorted()
        func next(_ k: String) -> String? { DayKey.date(k).map { DayKey.key($0.addingTimeInterval(86400 + 3600)) } }
        let outcomes: [(String, String, (String) -> Double?)] = [
            ("Charge", "pts", { k in charges[k]?.score }),
            ("VFC", "ms", { k in nightBy[k]?.rmssd }),
            ("Score de sommeil", "pts", { k in nightBy[k]?.sleepScore.map(Double.init) }),
            ("FC au repos", "bpm", { k in nightBy[k]?.rhr }),
        ]
        var out: [Effect] = []
        for tag in journal.allTags {
            for (name, unit, get) in outcomes {
                var a: [Double] = [], b: [Double] = []
                for k in loggedDays {
                    guard let nk = next(k), let v = get(nk) else { continue }
                    if journal.days[k]?.tags.contains(tag) == true { a.append(v) } else { b.append(v) }
                }
                if let e = effect(tag: tag, outcome: name, unit: unit, with: a, without: b) { out.append(e) }
            }
        }
        return out.sorted { a, b in
            if a.significant != b.significant { return a.significant }
            return abs(a.d) > abs(b.d)
        }
    }

    /// Pearson correlation
    static func pearson(_ pairs: [(Double, Double)]) -> Double? {
        guard pairs.count >= 5 else { return nil }
        let n = Double(pairs.count)
        let mx = pairs.map { $0.0 }.reduce(0, +) / n, my = pairs.map { $0.1 }.reduce(0, +) / n
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for p in pairs { sxy += (p.0 - mx) * (p.1 - my); sxx += (p.0 - mx) * (p.0 - mx); syy += (p.1 - my) * (p.1 - my) }
        guard sxx > 0, syy > 0 else { return nil }
        return sxy / (sxx * syy).squareRoot()
    }

    // MARK: - Activity cost (what each type of session costs your next-morning Charge)

    struct ActivityCost: Identifiable {
        var id: String { sport }
        let sport: String
        let cost: Double              // positive = next morning below your rest baseline
        let sessions: Int
        let daysToBaseline: Int?
    }

    static func activityCosts(journal: JournalStore, charges: [String: ChargeResult]) -> [ActivityCost] {
        let scores = charges.compactMapValues { $0.score }
        var sportDays: [String: [String]] = [:]
        for (k, e) in journal.days { for s in e.tags where JournalStore.sportTags.contains(s) { sportDays[s, default: []].append(k) } }
        for (wk, sport) in journal.workoutTags {
            if let t = Double(wk) { sportDays[sport, default: []].append(DayKey.key(Date(timeIntervalSince1970: t * 60))) }
        }
        func shift(_ k: String, _ n: Int) -> String? { DayKey.date(k).map { DayKey.key($0.addingTimeInterval(Double(n) * 86400 + 3600)) } }
        let allSportDays = Set(sportDays.values.flatMap { $0 })
        var touched = allSportDays
        for d in allSportDays { for k in 1...3 { if let s = shift(d, k) { touched.insert(s) } } }
        let rest = scores.filter { !touched.contains($0.key) }.map { $0.value }
        guard rest.count >= 3 else { return [] }
        let base = rest.reduce(0, +) / Double(rest.count)
        var out: [ActivityCost] = []
        for (sport, days) in sportDays {
            let uniq = Array(Set(days))
            let nextVals = uniq.compactMap { d in shift(d, 1).flatMap { scores[$0] } }
            guard nextVals.count >= 3 else { continue }
            let mean = nextVals.reduce(0, +) / Double(nextVals.count)
            var back: Int?
            for k in 1...4 {
                let v = uniq.compactMap { d in shift(d, k).flatMap { scores[$0] } }
                if !v.isEmpty && v.reduce(0, +) / Double(v.count) >= base - 3 { back = k; break }
            }
            out.append(ActivityCost(sport: sport, cost: base - mean, sessions: nextVals.count, daysToBaseline: back))
        }
        return out.sorted { abs($0.cost) > abs($1.cost) }
    }
}

// MARK: - Journal (habits, mood, workout tags)

struct JournalDay: Codable {
    var tags: Set<String> = []
    var mood: Int? = nil          // 1…5
    var note: String = ""
}

final class JournalStore: ObservableObject {
    static let shared = JournalStore()

    static let defaultTags = ["Alcool", "Caféine après 14 h", "Repas tardif", "Écrans au lit", "Sieste", "Méditation",
                              "Étirements", "Bain froid", "Sauna", "Stress / examens", "Malade", "Voyage"]
    static let sportTags = ["Pliométrie", "Séance jambes", "Musculation haut", "Sprint", "Basket", "Football",
                            "Course", "Match / compétition", "Mobilité"]

    @Published var days: [String: JournalDay] = [:]
    @Published var workoutTags: [String: String] = [:]     // workout key → sport
    @Published var customTags: [String] = []

    private var url: URL { DataStore.shared.root.appendingPathComponent("journal.json") }

    private struct File: Codable {
        var days: [String: JournalDay]
        var workoutTags: [String: String]
        var customTags: [String]
    }

    private init() {
        if let data = try? Data(contentsOf: url), let f = try? JSONDecoder().decode(File.self, from: data) {
            days = f.days
            workoutTags = f.workoutTags
            customTags = f.customTags
        }
    }

    func save() {
        let f = File(days: days, workoutTags: workoutTags, customTags: customTags)
        if let data = try? JSONEncoder().encode(f) { try? data.write(to: url, options: .atomic) }
    }

    var allTags: [String] { Self.defaultTags + Self.sportTags + customTags }

    func toggle(_ tag: String, day: String) {
        var d = days[day] ?? JournalDay()
        if d.tags.contains(tag) { d.tags.remove(tag) } else { d.tags.insert(tag) }
        days[day] = d
        save()
    }

    func setMood(_ m: Int?, day: String) {
        var d = days[day] ?? JournalDay()
        d.mood = m
        days[day] = d
        save()
    }

    func tagWorkout(_ key: String, sport: String?) {
        workoutTags[key] = sport
        save()
    }

    func addCustom(_ t: String) {
        let t = t.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !allTags.contains(t) else { return }
        customTags.append(t)
        save()
    }
}

// MARK: - Engine glue

extension AnalysisEngine {
    var charges: [String: ChargeResult] { chargeMap }
    var todayCharge: ChargeResult? { charges[DayKey.key(Date())] }
    var dayRead: Intelligence.DayRead { Intelligence.dayRead(nights: nights, loads: loads) }
    var sleepDebt: Intelligence.SleepDebt { Intelligence.sleepDebt(nights: nights, needHours: Prefs.sleepTarget) }
    var todayLoad: DayLoad? { load(DayKey.key(Date())) }

    var plannedSleepHours: Double {
        var m = Prefs.wakeTime - Prefs.bedtime
        if m <= 0 { m += 1440 }
        return m / 60
    }

    var forecast: Intelligence.Forecast? {
        Intelligence.forecast(charges: charges, loads: loads, plannedSleepH: plannedSleepHours,
                              needH: sleepDebt.needTonightMin / 60)
    }
}
