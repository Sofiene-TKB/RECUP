import Foundation

struct VitalStatus: Identifiable {
    let id: String
    let title: String
    let unit: String
    let digits: Int
    let value: Double?
    let low: Double?
    let high: Double?

    var inRange: Bool? {
        guard let v = value, let lo = low, let hi = high else { return nil }
        return v >= lo && v <= hi
    }
}

struct WeeklyCardio {
    var earned: Double
    var target: Double
    var calibrating: Bool
    var daysLeft: Int
    var pct: Double { target > 0 ? earned / target : 0 }
}

extension AnalysisEngine {
    /// Last night's vitals compared to your personal normal range (mean ± 2 SD over 30 nights)
    var vitals: [VitalStatus] {
        guard let last = lastNight else { return [] }
        let prior = nights.filter { $0.key < last.key }.suffix(30)
        func range(_ v: [Double]) -> (Double, Double)? {
            guard v.count >= 5 else { return nil }
            let (m, sd) = Analysis.meanSD(v)
            return (m - 2 * max(sd, m * 0.03), m + 2 * max(sd, m * 0.03))
        }
        let rr = range(prior.compactMap { $0.resp })
        let rhr = range(prior.compactMap { $0.rhr })
        let hrv = range(prior.compactMap { $0.rmssd })
        let shr = range(prior.compactMap { $0.avgHr })
        return [
            VitalStatus(id: "resp", title: "Fréquence respiratoire", unit: "resp/min", digits: 1, value: last.resp, low: rr?.0, high: rr?.1),
            VitalStatus(id: "rhr", title: "FC au repos", unit: "bpm", digits: 0, value: last.rhr, low: rhr?.0, high: rhr?.1),
            VitalStatus(id: "hrv", title: "Variabilité cardiaque", unit: "ms", digits: 0, value: last.rmssd, low: hrv?.0, high: hrv?.1),
            VitalStatus(id: "shr", title: "FC pendant le sommeil", unit: "bpm", digits: 0, value: last.avgHr, low: shr?.0, high: shr?.1),
        ]
    }

    /// Cardio load of the current week (Monday → now) against a target based on your last 4 weeks
    var weeklyCardio: WeeklyCardio {
        let cal = Calendar(identifier: .iso8601)
        let weekStart = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let earned = loads.filter { $0.date >= weekStart }.map { $0.trimp }.reduce(0, +)
        let before = loads.filter { $0.date < weekStart && $0.date >= weekStart.addingTimeInterval(-28 * 86400) }
        let daysWithData = loads.filter { ($0.wearMin) >= 300 }.count
        let calibrating = daysWithData < 7
        var target = 150.0
        if !before.isEmpty {
            let perDay = before.map { $0.trimp }.reduce(0, +) / Double(before.count)
            target = max(100, perDay * 7)
        }
        if let r = readiness {
            if r.score >= 65 { target *= 1.1 } else if r.score < 30 { target *= 0.7 }
        }
        return WeeklyCardio(earned: earned, target: target, calibrating: calibrating, daysLeft: max(0, 7 - daysWithData))
    }

    func load(_ key: String) -> DayLoad? { loads.first { $0.key == key } }

    var exerciseDaysThisWeek: [Bool] {
        let cal = Calendar(identifier: .iso8601)
        let weekStart = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return (0..<7).map { i in
            let key = DayKey.key(weekStart.addingTimeInterval(Double(i) * 86400 + 3600))
            guard let d = load(key) else { return false }
            return !(d.workouts ?? []).isEmpty || (d.azm ?? 0) >= 15
        }
    }
}
