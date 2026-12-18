import Foundation

/// Breathing rate per day, split by situation (breaths per minute):
/// - rest: awake, still (sitting or lying), outside the night
/// - night: during the detected sleep
/// - activity: heart rate above 40 % of your reserve, or moving, when the chest rhythm is clean
/// - all: every measured minute of the day
struct BreathDay: Codable {
    var key: String
    var restSum = 0.0, restN = 0
    var nightSum = 0.0, nightN = 0
    var actSum = 0.0, actN = 0
    // heart rate in the same situations (bpm)
    var hrRestSum = 0.0, hrRestN = 0
    var hrNightSum = 0.0, hrNightN = 0
    var hrActSum = 0.0, hrActN = 0
    var v = 2

    var hrRest: Double? { hrRestN >= 10 ? hrRestSum / Double(hrRestN) : nil }
    var hrNight: Double? { hrNightN >= 30 ? hrNightSum / Double(hrNightN) : nil }
    var hrActivity: Double? { hrActN >= 5 ? hrActSum / Double(hrActN) : nil }
    var hrAll: Double? {
        let n = hrRestN + hrNightN + hrActN
        return n >= 30 ? (hrRestSum + hrNightSum + hrActSum) / Double(n) : nil
    }

    var rest: Double? { restN >= 5 ? restSum / Double(restN) : nil }
    var night: Double? { nightN >= 10 ? nightSum / Double(nightN) : nil }
    var activity: Double? { actN >= 3 ? actSum / Double(actN) : nil }
    var all: Double? {
        let n = restN + nightN + actN
        return n >= 5 ? (restSum + nightSum + actSum) / Double(n) : nil
    }
}

enum BreathSituation: String, CaseIterable, Identifiable {
    case rest, night, activity, all
    var id: String { rawValue }
    var title: String {
        switch self {
        case .rest: return "Au repos"
        case .night: return "La nuit"
        case .activity: return "En activité"
        case .all: return "Moyenne globale"
        }
    }
    var short: String {
        switch self {
        case .rest: return "Repos"
        case .night: return "Nuit"
        case .activity: return "Activité"
        case .all: return "Global"
        }
    }
    func value(_ d: BreathDay) -> Double? {
        switch self {
        case .rest: return d.rest
        case .night: return d.night
        case .activity: return d.activity
        case .all: return d.all
        }
    }
    func heartRate(_ d: BreathDay) -> Double? {
        switch self {
        case .rest: return d.hrRest
        case .night: return d.hrNight
        case .activity: return d.hrActivity
        case .all: return d.hrAll
        }
    }
}

final class BreathStore: ObservableObject {
    static let shared = BreathStore()
    @Published private(set) var days: [String: BreathDay] = [:]
    @Published private(set) var computing = false
    private var url: URL { DataStore.shared.root.appendingPathComponent("respiration-fc.json") }

    private init() {
        if let data = try? Data(contentsOf: url), let d = try? JSONDecoder().decode([String: BreathDay].self, from: data) {
            days = d
        }
    }

    /// Recomputes today and yesterday, and any past day not computed yet (up to a year), in the background.
    func refresh(nights: [NightSummary]) {
        guard !computing else { return }
        computing = true
        let known = days
        let nightRanges = nights.filter { $0.found }.map { ($0.start, $0.end) }
        let rhr = Prefs.lastRHR
        let hrMax = Prefs.hrMax
        Task.detached(priority: .utility) {
            var out = known
            let cal = Calendar.current
            let today = cal.startOfDay(for: Date())
            for back in 0..<366 {
                guard let day = cal.date(byAdding: .day, value: -back, to: today) else { continue }
                let key = DayKey.key(day)
                if back > 1, out[key] != nil { continue }
                let mins = DataStore.shared.minutes(from: day, to: day.addingTimeInterval(86400))
                if mins.isEmpty { continue }
                out[key] = BreathStore.compute(key: key, minutes: mins, nights: nightRanges, rhr: rhr, hrMax: hrMax)
            }
            let result = out
            await MainActor.run {
                self.days = result
                self.computing = false
                if let data = try? JSONEncoder().encode(result) { try? data.write(to: self.url, options: .atomic) }
            }
        }
    }

    static func compute(key: String, minutes: [MinuteRecord], nights: [(Double, Double)], rhr: Double, hrMax: Double) -> BreathDay {
        var d = BreathDay(key: key)
        let reserve = max(hrMax - rhr, 40)
        for m in minutes {
            let inNight = nights.contains { m.t >= $0.0 && m.t < $0.1 }
            let ratio = m.hr.map { ($0 - rhr) / reserve } ?? 0
            let act = m.act ?? 0
            let active = ratio >= 0.4 || act >= Analysis.breathAct
            if let hr = m.hr, m.validFrac >= 0.5 {
                if inNight { d.hrNightSum += hr; d.hrNightN += 1 }
                else if active { d.hrActSum += hr; d.hrActN += 1 }
                else { d.hrRestSum += hr; d.hrRestN += 1 }
            }
            guard let br = m.br else { continue }
            if inNight {
                d.nightSum += br; d.nightN += 1
            } else if active {
                d.actSum += br; d.actN += 1
            } else {
                d.restSum += br; d.restN += 1
            }
        }
        return d
    }

    /// Mean over the last `days` days
    func average(_ s: BreathSituation, days n: Int) -> Double? {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -(n - 1), to: cal.startOfDay(for: Date())) ?? Date()
        let startKey = DayKey.key(start)
        let vals = days.values.filter { $0.key >= startKey }.compactMap { s.value($0) }
        return vals.isEmpty ? nil : vals.reduce(0, +) / Double(vals.count)
    }

    /// Mean heart rate over the last `days` days in a situation
    func heartAverage(_ s: BreathSituation, days n: Int) -> Double? {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -(n - 1), to: cal.startOfDay(for: Date())) ?? Date()
        let startKey = DayKey.key(start)
        var sum = 0.0, count = 0
        for d in days.values where d.key >= startKey {
            if let v = s.heartRate(d) { sum += v; count += 1 }
        }
        return count == 0 ? nil : sum / Double(count)
    }

    /// One point per day over the last `days` days
    func series(_ s: BreathSituation, days n: Int) -> [(date: Date, value: Double)] {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -(n - 1), to: cal.startOfDay(for: Date())) ?? Date()
        let startKey = DayKey.key(start)
        var out: [(date: Date, value: Double)] = []
        for d in days.values where d.key >= startKey {
            guard let v = s.value(d), let date = DayKey.date(d.key) else { continue }
            out.append((date: date, value: v))
        }
        out.sort { $0.date < $1.date }
        return out
    }
}
