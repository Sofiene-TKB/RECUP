import Foundation

// MARK: - Orthostatic test
//
// 2 minutes lying down, then 2 minutes standing. Standing up asks the nervous system to react:
// a rested body keeps a low resting heart rate and a high HRV lying down, and settles quickly once
// standing. Compared with your own usual values, it shows fatigue that the night alone may miss.

struct OrthoResult: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var hrRest: Double          // mean HR, last minute lying
    var rmssdRest: Double?      // ms, last minute lying
    var hrPeak: Double          // highest HR in the 30 s after standing up
    var hrStand: Double         // mean HR, last minute standing
    var rmssdStand: Double?
}

struct OrthoVerdict {
    var title: String
    var lines: [String]
    var level: Int              // 0 ready, 1 watch, 2 fatigue
}

final class OrthoStore: ObservableObject {
    static let shared = OrthoStore()
    @Published private(set) var results: [OrthoResult] = []
    private var url: URL { DataStore.shared.root.appendingPathComponent("orthostatique.json") }

    private init() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let d = try? Data(contentsOf: url), let r = try? dec.decode([OrthoResult].self, from: d) {
            results = r.sorted { $0.date < $1.date }
        }
    }

    func add(_ r: OrthoResult) {
        results.append(r)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let d = try? enc.encode(results) { try? d.write(to: url, options: .atomic) }
    }

    /// Compares a result with the mean of the previous ones (up to 10)
    func verdict(for r: OrthoResult) -> OrthoVerdict {
        let previous = results.filter { $0.date < r.date }.suffix(10)
        guard previous.count >= 3 else {
            return OrthoVerdict(title: "Référence en construction",
                                lines: ["Encore \(3 - previous.count) test(s) pour connaître tes valeurs habituelles. Fais-le le matin, au réveil, avant le café."],
                                level: 0)
        }
        let n = Double(previous.count)
        let hrRest = previous.map(\.hrRest).reduce(0, +) / n
        let hrStand = previous.map(\.hrStand).reduce(0, +) / n
        let rm = previous.compactMap(\.rmssdRest)
        let rmRest: Double? = rm.isEmpty ? nil : rm.reduce(0, +) / Double(rm.count)
        var lines: [String] = []
        var signals = 0
        let dRest = r.hrRest - hrRest
        if dRest >= 5 { signals += 1; lines.append(String(format: "FC allongé %+.0f bpm au-dessus de ton habitude", dRest)) }
        else { lines.append(String(format: "FC allongé : %.0f bpm (habituel %.0f)", r.hrRest, hrRest)) }
        let dStand = r.hrStand - hrStand
        if dStand >= 6 { signals += 1; lines.append(String(format: "FC debout %+.0f bpm au-dessus de ton habitude", dStand)) }
        else { lines.append(String(format: "FC debout : %.0f bpm (habituel %.0f)", r.hrStand, hrStand)) }
        if let now = r.rmssdRest, let base = rmRest {
            let ratio = now / base
            if ratio < 0.85 { signals += 1; lines.append(String(format: "VFC allongé %.0f %% sous ton habitude", (1 - ratio) * 100)) }
            else { lines.append(String(format: "VFC allongé : %.0f ms (habituel %.0f)", now, base)) }
        }
        switch signals {
        case 0: return OrthoVerdict(title: "Système nerveux reposé", lines: lines, level: 0)
        case 1: return OrthoVerdict(title: "Un signal à surveiller", lines: lines, level: 1)
        default: return OrthoVerdict(title: "Fatigue : allège la séance du jour", lines: lines, level: 2)
        }
    }
}

// MARK: - Jump forecast
//
// Your jump height of the day predicted from your recent CMJ level, your charge and last night.
// It learns how much your own jumps follow your charge once there are enough tests; until then it
// uses a typical sensitivity (about 3 % for 25 points of charge).

struct JumpForecast {
    var value: Double            // cm
    var band: Double             // ± cm
    var base: Double             // recent level, cm
    var lines: [String]
    var learned: Bool
    var todayActual: Double?

    static func compute(results: [TestResult], charges: [String: ChargeResult], lastNight: NightSummary?) -> JumpForecast? {
        // best jump of each test day
        var bestByDay: [String: (date: Date, h: Double)] = [:]
        for r in results where r.kind == .cmj {
            guard let h = r.values["h"], h > 5 else { continue }
            let k = DayKey.key(r.date)
            if let cur = bestByDay[k], cur.h >= h { continue }
            bestByDay[k] = (r.date, h)
        }
        let days = bestByDay.values.sorted { $0.date < $1.date }
        let todayKey = DayKey.key(Date())
        let past = days.filter { DayKey.key($0.date) != todayKey }
        guard !past.isEmpty else { return nil }
        let recent = past.suffix(5)
        let base = recent.map(\.h).reduce(0, +) / Double(recent.count)

        // how your jumps follow your charge (relative deviation vs charge − 50)
        var xs: [Double] = []
        var ys: [Double] = []
        for (i, d) in past.enumerated() {
            guard let c = charges[DayKey.key(d.date)]?.score else { continue }
            let lo = max(0, i - 3), hi = min(past.count, i + 4)
            let local = past[lo..<hi].map(\.h)
            let ref = local.reduce(0, +) / Double(local.count)
            xs.append(c - 50)
            ys.append(d.h / ref - 1)
        }
        var slope = 0.0012
        var learned = false
        var resid = 0.03
        if xs.count >= 6 {
            let mx = xs.reduce(0, +) / Double(xs.count)
            let my = ys.reduce(0, +) / Double(ys.count)
            var sxy = 0.0, sxx = 0.0
            for (x, y) in zip(xs, ys) { sxy += (x - mx) * (y - my); sxx += (x - mx) * (x - mx) }
            if sxx > 0 {
                slope = min(0.004, max(0, sxy / sxx))
                learned = true
                var ss = 0.0
                for (x, y) in zip(xs, ys) { let e = y - (my + slope * (x - mx)); ss += e * e }
                resid = max(0.015, (ss / Double(xs.count)).squareRoot())
            }
        }

        var lines: [String] = [String(format: "Ton niveau récent : %.1f cm (moyenne de tes %d dernières séances)", base, recent.count)]
        var adj = 0.0
        if let c = charges[todayKey]?.score {
            let a = slope * (c - 50)
            adj += a
            lines.append(String(format: "Charge du jour %.0f : %+.1f %%", c, a * 100))
        } else {
            lines.append("Charge du jour pas encore calculée")
        }
        if let n = lastNight, n.found {
            let h = Double(n.asleepMin) / 60
            let short = max(0, Prefs.sleepTarget - h)
            if short > 0.25 {
                let a = -min(0.04, short * 0.012)
                adj += a
                lines.append(String(format: "Nuit de %@ : %+.1f %%", Fmt.hours(h), a * 100))
            }
        }
        lines.append(learned ? "Sensibilité apprise sur \(xs.count) séances" : "Sensibilité typique, en attendant 6 séances avec charge")
        let value = base * (1 + adj)
        return JumpForecast(value: value, band: max(0.5, base * resid), base: base, lines: lines,
                            learned: learned, todayActual: bestByDay[todayKey]?.h)
    }
}
