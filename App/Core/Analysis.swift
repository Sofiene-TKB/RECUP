import Foundation
import SwiftUI

/// All the calculations: sleep detection, nightly HRV, resting HR, readiness, resilience, training load.
enum Analysis {
    // Activity thresholds (mean deviation of acceleration magnitude, in mG)
    static let stillAct = 20.0
    static let sleepAct = 25.0
    static let activeAct = 80.0

    // MARK: Posture

    /// Average gravity direction while walking/moving = "upright" direction of the belt on your chest.
    static func uprightReference(_ minutes: [MinuteRecord]) -> Vec3? {
        var sum = Vec3(x: 0, y: 0, z: 0)
        var n = 0
        for m in minutes {
            guard let a = m.act, a >= activeAct, a < 600, let x = m.gx, let y = m.gy, let z = m.gz else { continue }
            sum.x += x; sum.y += y; sum.z += z
            n += 1
        }
        guard n >= 10 else { return nil }
        return sum.normalized
    }

    /// true = lying down, false = upright, nil = unknown
    static func isLying(_ m: MinuteRecord, ref: Vec3?) -> Bool? {
        guard let ref = ref, let x = m.gx, let y = m.gy, let z = m.gz else { return nil }
        let v = Vec3(x: x, y: y, z: z).normalized
        return v.dot(ref) < 0.5   // more than 60° away from upright
    }

    // MARK: Night

    /// Finds the main sleep period between 18:00 the evening before and 14:00 on `dayStart`'s day.
    static func detectNight(key: String, dayStart: Date, minutes: [MinuteRecord], ref: Vec3?) -> NightSummary {
        let ws = dayStart.timeIntervalSince1970 - 6 * 3600
        let n = 20 * 60
        var slots = [MinuteRecord?](repeating: nil, count: n)
        for m in minutes where m.t >= ws && m.t < ws + Double(n) * 60 {
            let i = Int((m.t - ws) / 60)
            if i >= 0 && i < n { slots[i] = m }
        }
        let hrs = slots.compactMap { $0?.hr }.sorted()
        guard hrs.count >= 60 else { return NightSummary(key: key, found: false) }
        let p25 = hrs[hrs.count / 4]

        func asleep(_ m: MinuteRecord) -> Bool {
            if let a = m.act {
                if a >= sleepAct { return false }
                if let lying = isLying(m, ref: ref), !lying { return false }
                return true
            }
            guard let h = m.hr else { return false }
            return h <= p25 + 8      // no accelerometer: fall back on low heart rate
        }

        var best: (s: Int, e: Int)?
        func consider(_ s: Int, _ e: Int) {
            if let b = best {
                if e - s > b.e - b.s { best = (s, e) }
            } else {
                best = (s, e)
            }
        }
        // Smooth: a minute counts as sleep only if ≥70 % of the surrounding 10 minutes look like sleep.
        // This stops a few still minutes on the couch from stretching the night.
        let raw: [Bool?] = slots.map { m in m.map { asleep($0) } }
        var smooth = [Bool](repeating: false, count: n)
        for i in 0..<n where raw[i] != nil {
            var yes = 0, total = 0
            for j in max(0, i - 5)..<min(n, i + 5) {
                if let v = raw[j] { total += 1; if v { yes += 1 } }
            }
            smooth[i] = total > 0 && Double(yes) / Double(total) >= 0.7
        }

        var runStart: Int?
        var last = -1
        let gapTolerance = 30
        for i in 0..<n {
            if smooth[i] {
                if runStart == nil { runStart = i }
                last = i
            } else if let s = runStart, i - last > gapTolerance {
                consider(s, last)
                runStart = nil
            }
        }
        if let s = runStart { consider(s, last) }

        guard let b = best, b.e - b.s + 1 >= 120 else { return NightSummary(key: key, found: false) }

        var night = NightSummary(key: key, found: true)
        night.start = ws + Double(b.s) * 60
        night.end = ws + Double(b.e + 1) * 60

        var goodMinutes = 0
        var sleepHRs: [Double?] = []
        for i in b.s...b.e {
            if let m = slots[i] {
                if asleep(m) {
                    night.asleepMin += 1
                    if m.validFrac >= 0.8, let h = m.hr {
                        goodMinutes += 1
                        sleepHRs.append(h)
                    } else {
                        sleepHRs.append(nil)
                    }
                } else {
                    night.awakeMin += 1
                    sleepHRs.append(nil)
                }
            } else {
                night.missingMin += 1
                sleepHRs.append(nil)
            }
        }
        night.quality = Double(goodMinutes) / Double(b.e - b.s + 1)

        // Nightly HRV: median of 5-minute RMSSD blocks over the first 4 hours of sleep
        var blocks: [Int: (ssd: Double, nd: Int)] = [:]
        for i in b.s...min(b.e, b.s + 239) {
            guard let m = slots[i], asleep(m), m.validFrac >= 0.8, m.nd > 0 else { continue }
            let k = (i - b.s) / 5
            var cur = blocks[k] ?? (ssd: 0, nd: 0)
            cur.ssd += m.ssd
            cur.nd += m.nd
            blocks[k] = cur
        }
        let values = blocks.values.filter { $0.nd >= 150 }.map { ($0.ssd / Double($0.nd)).squareRoot() }.sorted()
        if values.count >= 6 { night.rmssd = values[values.count / 2] }

        // Resting HR: lowest 30-minute average during sleep
        let known = sleepHRs.compactMap { $0 }
        if !known.isEmpty { night.avgHr = known.reduce(0, +) / Double(known.count) }
        if sleepHRs.count >= 30 {
            var lowest: Double?
            for st in 0...(sleepHRs.count - 30) {
                let w = sleepHRs[st..<(st + 30)].compactMap { $0 }
                if w.count >= 20 {
                    let avg = w.reduce(0, +) / Double(w.count)
                    if lowest == nil || avg < lowest! { lowest = avg }
                }
            }
            night.rhr = lowest
        }
        if night.rhr == nil && known.count >= 20 {
            night.rhr = known.sorted()[known.count / 10]
        }
        return night
    }

    // MARK: Readiness (1–100)

    static func meanSD(_ v: [Double]) -> (Double, Double) {
        let m = v.reduce(0, +) / Double(v.count)
        let variance = v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(max(1, v.count - 1))
        return (m, variance.squareRoot())
    }

    static func clampZ(_ z: Double) -> Double { min(2.5, max(-2.5, z)) }

    static func readiness(for n: NightSummary, history: [NightSummary], sleepTarget: Double) -> Readiness? {
        guard n.found, let ln = n.lnRmssd else { return nil }
        let prior = Array(history.filter { $0.found && $0.key < n.key && $0.lnRmssd != nil }.suffix(60))
        let lns = prior.compactMap { $0.lnRmssd }
        let rhrs = prior.compactMap { $0.rhr }

        var zH = 0.0, zR = 0.0
        var hrvDelta: Double?
        var rhrDelta: Double?
        if lns.count >= 3 {
            let (m, sd) = meanSD(lns)
            zH = (ln - m) / max(sd, 0.05)
            hrvDelta = (exp(ln - m) - 1) * 100
        }
        if rhrs.count >= 3, let r = n.rhr {
            let (m, sd) = meanSD(rhrs)
            zR = (r - m) / max(sd, 1.5)
            rhrDelta = r - m
        }
        let ratio = min(n.sleepHours / max(sleepTarget, 1), 1.05)
        var s = 65 + 13 * clampZ(zH) - 8 * clampZ(zR) + 30 * (ratio - 1)
        s = min(100, max(1, s))
        return Readiness(key: n.key, score: Int(s.rounded()), calibrating: lns.count < 7, nightsUsed: lns.count,
                         hrvDeltaPct: hrvDelta, rhrDelta: rhrDelta, sleepHours: n.sleepHours)
    }

    // MARK: Training load (Banister TRIMP)

    static func dayLoad(_ minutes: [MinuteRecord], rhr: Double, hrMax: Double, female: Bool) -> (trimp: Double, active: Int) {
        let k = female ? 1.67 : 1.92
        let reserve = max(hrMax - rhr, 40)
        var trimp = 0.0
        var active = 0
        for m in minutes {
            guard let h = m.hr, m.validFrac >= 0.5 else { continue }
            let r = (h - rhr) / reserve
            if r > 0.3 { trimp += min(r, 1.05) * 0.64 * exp(k * min(r, 1.05)) }
            if r > 0.4 || (m.act ?? 0) >= activeAct { active += 1 }
        }
        return (trimp, active)
    }

    // MARK: Resilience

    static func resilience(today: NightSummary?, readiness: Readiness?, nights: [NightSummary],
                           loads: [DayLoad], sleepTarget: Double) -> Resilience? {
        guard let today = today, today.found else { return nil }

        // Reactivity: HRV / resting HR vs normal, and body responses yesterday
        var reactivity = 0
        let yesterdayKey = DayKey.key(Date().addingTimeInterval(-86400))
        let episodesYesterday = loads.first(where: { $0.key == yesterdayKey })?.episodes ?? 0
        let past = loads.filter { $0.key < yesterdayKey }.suffix(14)
        let avgEpisodes = past.isEmpty ? 0 : Double(past.map { $0.episodes }.reduce(0, +)) / Double(past.count)
        if let r = readiness {
            let hrvPct = r.hrvDeltaPct ?? 0
            let rhrD = r.rhrDelta ?? 0
            if hrvPct < -15 || rhrD > 4 || Double(episodesYesterday) > avgEpisodes + 2 { reactivity = -1 }
            else if hrvPct > -5 && rhrD < 2 && Double(episodesYesterday) <= avgEpisodes + 1 { reactivity = 1 }
        }

        // Effort balance: last 7 days vs last 28 days
        var effort = 0
        var ratio: Double?
        let todayKey = DayKey.key(Date())
        let done = loads.filter { $0.key < todayKey }
        let acute = done.suffix(7).map { $0.trimp }
        let chronic = done.suffix(28).map { $0.trimp }
        if chronic.count >= 14 {
            let a = acute.reduce(0, +) / Double(max(1, acute.count))
            let c = chronic.reduce(0, +) / Double(chronic.count)
            if c >= 5 {
                let r = a / c
                ratio = r
                if r >= 0.8 && r <= 1.3 { effort = 1 } else if r > 1.5 { effort = -1 }
            }
        }

        // Sleep: last night and last 7 nights
        var sleep = 0
        let lastRatio = today.sleepHours / sleepTarget
        let week = nights.filter { $0.found }.suffix(7).map { $0.sleepHours / sleepTarget }
        let weekRatio = week.isEmpty ? lastRatio : week.reduce(0, +) / Double(week.count)
        if lastRatio >= 0.9 && weekRatio >= 0.85 { sleep = 1 } else if lastRatio < 0.7 || weekRatio < 0.75 { sleep = -1 }

        return Resilience(reactivity: reactivity, effort: effort, sleep: sleep, loadRatio: ratio)
    }

    // MARK: Full run

    struct Result {
        var nights: [NightSummary] = []
        var lastNight: NightSummary?
        var readiness: Readiness?
        var resilience: Resilience?
        var scores: [ScorePoint] = []
        var loads: [DayLoad] = []
        var today: DayLoad?
        var ref: Vec3?
        var hrvNormal: (mean: Double, low: Double, high: Double)?
    }

    static let historyDays = 366

    static func run(prefs: PrefsSnapshot) -> Result {
        let store = DataStore.shared
        let cal = Calendar.current
        let now = Date()
        let todayStart = cal.startOfDay(for: now)

        var result = Result()
        let recentFrom = now.addingTimeInterval(-3 * 86400)
        let recent = store.minutes(from: recentFrom, to: now)
        let ref = uprightReference(recent) ?? Prefs.uprightRef
        result.ref = ref

        // Nights and days are cached once they are older than 2 days, so a full year stays fast.
        var nightCache = store.loadNights()
        var dayCache = store.loadDays()
        var nights: [NightSummary] = []
        var loads: [DayLoad] = []
        let rhrGuess = Prefs.lastRHR

        for back in stride(from: historyDays - 1, through: 0, by: -1) {
            guard let day = cal.date(byAdding: .day, value: -back, to: todayStart) else { continue }
            let key = DayKey.key(day)
            let s = day.timeIntervalSince1970
            let hasFolder = FileManager.default.fileExists(atPath: store.dayDir(key).path)
                || FileManager.default.fileExists(atPath: store.dayDir(DayKey.key(day.addingTimeInterval(-86400))).path)

            // Night ending on the morning of `day`
            if back >= 2, let cached = nightCache[key] {
                if cached.found { nights.append(cached) }
            } else if hasFolder {
                let slice = store.minutes(from: Date(timeIntervalSince1970: s - 6 * 3600),
                                          to: Date(timeIntervalSince1970: s + 14 * 3600))
                let night = detectNight(key: key, dayStart: day, minutes: slice, ref: ref)
                nightCache[key] = night
                if night.found { nights.append(night) }
            }

            // Day load
            if back >= 2, let cached = dayCache[key] {
                loads.append(cached)
            } else if FileManager.default.fileExists(atPath: store.dayDir(key).path) {
                let dayMinutes = store.minutes(from: day, to: Date(timeIntervalSince1970: s + 86400))
                let rhr = nights.last?.rhr ?? rhrGuess
                let l = dayLoad(dayMinutes, rhr: rhr, hrMax: prefs.hrMax, female: prefs.female)
                let wear = dayMinutes.filter { $0.validFrac >= 0.5 }.count
                let d = DayLoad(key: key, trimp: l.trimp, activeMin: l.active,
                                episodes: store.episodeCount(dayKey: key), wearMin: wear)
                dayCache[key] = d
                loads.append(d)
            }
        }
        store.saveNights(nightCache)
        store.saveDays(dayCache)
        result.nights = nights
        result.loads = loads

        let todayKey = DayKey.key(todayStart)
        result.lastNight = nights.last
        if let last = nights.last, last.key == todayKey {
            result.readiness = readiness(for: last, history: nights, sleepTarget: prefs.sleepTarget)
        }
        result.today = loads.last(where: { $0.key == todayKey })

        for n in nights {
            if let r = readiness(for: n, history: nights, sleepTarget: prefs.sleepTarget) {
                result.scores.append(ScorePoint(key: n.key, score: r.score))
            }
        }
        let lns = nights.suffix(60).compactMap { $0.lnRmssd }
        if lns.count >= 5 {
            let (m, sd) = meanSD(lns)
            result.hrvNormal = (exp(m), exp(m - sd), exp(m + sd))
        }

        result.resilience = resilience(today: result.lastNight?.key == todayKey ? result.lastNight : nil,
                                       readiness: result.readiness, nights: nights,
                                       loads: Array(loads.suffix(29)), sleepTarget: prefs.sleepTarget)
        return result
    }
}

/// Runs the analysis in the background and publishes the results to the screens.
final class AnalysisEngine: ObservableObject {
    static let shared = AnalysisEngine()

    @Published var nights: [NightSummary] = []
    @Published var lastNight: NightSummary?
    @Published var readiness: Readiness?
    @Published var resilience: Resilience?
    @Published var scores: [ScorePoint] = []
    @Published var loads: [DayLoad] = []
    @Published var today: DayLoad?
    @Published var hrvNormalMean: Double?
    @Published var hrvNormalLow: Double?
    @Published var hrvNormalHigh: Double?
    @Published var busy = false
    @Published var lastRun: Date?

    func refresh() {
        guard !busy else { return }
        busy = true
        DataStore.shared.flush()
        let prefs = PrefsSnapshot.current()
        DispatchQueue.global(qos: .utility).async {
            let r = Analysis.run(prefs: prefs)
            DispatchQueue.main.async { self.apply(r) }
        }
    }

    private func apply(_ r: Analysis.Result) {
        withAnimation(.easeInOut(duration: 0.4)) {
            nights = r.nights
            lastNight = r.lastNight
            readiness = r.readiness
            resilience = r.resilience
            scores = r.scores
            loads = r.loads
            today = r.today
            hrvNormalMean = r.hrvNormal?.mean
            hrvNormalLow = r.hrvNormal?.low
            hrvNormalHigh = r.hrvNormal?.high
        }
        if let ref = r.ref { Prefs.uprightRef = ref }
        if let rhr = r.nights.last?.rhr { Prefs.lastRHR = rhr }
        if let hrv = r.nights.last?.rmssd { Prefs.lastNightRMSSD = hrv }
        busy = false
        lastRun = Date()
        RecapEngine.shared.autoGenerateDaily()
    }

    /// VO2max estimated every night from resting HR (Uth formula)
    var vo2Points: [ValuePoint] {
        let hrMax = Prefs.hrMax
        return nights.compactMap { n in
            n.rhr.map { ValuePoint(date: n.date, value: Biomech.uthVO2(hrMax: hrMax, hrRest: $0)) }
        }
    }
}
