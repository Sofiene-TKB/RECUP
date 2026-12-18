import Foundation
import SwiftUI

/// All the calculations: sleep detection, nightly HRV, resting HR, readiness, resilience, training load.
enum Analysis {
    // Activity thresholds (mean deviation of acceleration magnitude, in mG)
    static let stillAct = 20.0
    static let sleepAct = 25.0
    static let activeAct = 80.0
    static let breathAct = 30.0
    static let wakeAct = 45.0
    static let nightVersion = 3
    static let dayVersion = 5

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
    static func detectNight(key: String, dayStart: Date, minutes: [MinuteRecord], ref: Vec3?,
                            beats: [(t: Double, rr: Double, valid: Bool)] = [], sleepTarget: Double = 8) -> NightSummary {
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

        // Sleep stages
        let st = stages(slots: Array(slots[b.s...b.e]), asleep: asleep)
        night.hypno = st.hypno
        night.deepMin = st.deep
        night.remMin = st.rem
        night.lightMin = st.light
        night.wakeBouts = st.wakeBouts

        // Breathing during sleep: chest movements first, heartbeats otherwise
        let accResp = (b.s...b.e).compactMap { i -> Double? in
            guard let m = slots[i], asleep(m) else { return nil }
            return m.br
        }.sorted()
        if accResp.count >= 30 {
            night.resp = accResp[accResp.count / 2]
            night.respSource = "mouvements de la poitrine"
        } else if !beats.isEmpty {
            let r = rsaRespiration(beats: beats, from: night.start, to: night.end)
            if let r = r {
                night.resp = r
                night.respSource = "battements du cœur"
            }
        }

        night.sleepScore = sleepScore(night, target: sleepTarget)
        night.v = nightVersion
        return night
    }

    // MARK: Sleep stages (estimation)

    /// Classifies each minute of the night as W (awake), L (light), D (deep), R (REM) or - (no data).
    /// Deep sleep: low, very steady heart rate and high HRV. REM: faster, irregular heart rate,
    /// lower HRV, no movement, rare in the first hour. Thresholds adapt to each night.
    static func stages(slots: [MinuteRecord?], asleep: (MinuteRecord) -> Bool) -> (hypno: String, deep: Int, rem: Int, light: Int, wakeBouts: Int) {
        let n = slots.count
        var cls = [Character](repeating: "-", count: n)
        var hr = [Double?](repeating: nil, count: n)
        for i in 0..<n {
            guard let m = slots[i] else { continue }
            if !asleep(m) { cls[i] = "W"; continue }
            cls[i] = "L"
            if m.validFrac >= 0.6 { hr[i] = m.hr }
        }

        // Rolling features over ±3 minutes
        var fHR = [Double?](repeating: nil, count: n)
        var fSD = [Double?](repeating: nil, count: n)
        var fRM = [Double?](repeating: nil, count: n)
        var fAct = [Double](repeating: 0, count: n)
        for i in 0..<n where cls[i] == "L" {
            let lo = max(0, i - 3), hi = min(n - 1, i + 3)
            let h = (lo...hi).compactMap { hr[$0] }
            var ssd = 0.0, nd = 0
            var act = 0.0, na = 0
            for j in lo...hi {
                if let m = slots[j] {
                    if m.validFrac >= 0.6 { ssd += m.ssd; nd += m.nd }
                    if let a = m.act { act += a; na += 1 }
                }
            }
            if h.count >= 4 {
                let mean = h.reduce(0, +) / Double(h.count)
                fHR[i] = mean
                fSD[i] = (h.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(h.count)).squareRoot()
            }
            if nd >= 100 { fRM[i] = log((ssd / Double(nd)).squareRoot()) }
            fAct[i] = na > 0 ? act / Double(na) : 0
        }

        func z(_ v: [Double?]) -> [Double?] {
            let vals = v.compactMap { $0 }
            guard vals.count >= 20 else { return v.map { _ in nil } }
            let (m, sd) = meanSD(vals)
            return v.map { $0.map { ($0 - m) / max(sd, 1e-6) } }
        }
        let zHR = z(fHR), zSD = z(fSD), zRM = z(fRM)

        let onset = cls.firstIndex(of: "L") ?? 0
        for i in 0..<n where cls[i] == "L" {
            guard let h = zHR[i], let sd = zSD[i] else { continue }
            let rm = zRM[i] ?? 0
            let deepScore = -h + 0.8 * rm - 0.8 * sd - (fAct[i] > 8 ? 1 : 0)
            let remScore = 0.8 * h + 1.0 * sd - 0.6 * rm - (fAct[i] > 15 ? 1 : 0)
            if deepScore > 0.9 {
                cls[i] = "D"
            } else if remScore > 0.8 && i - onset >= 60 {
                cls[i] = "R"
            }
        }

        // Smooth: majority over 5 minutes for sleep stages (keeps W and - as they are)
        var smooth = cls
        for i in 0..<n where "LDR".contains(cls[i]) {
            var counts: [Character: Int] = [:]
            for j in max(0, i - 2)...min(n - 1, i + 2) where "LDR".contains(cls[j]) {
                counts[cls[j], default: 0] += 1
            }
            if let best = counts.max(by: { $0.value < $1.value }), best.value >= 3 { smooth[i] = best.key }
        }

        var wakeBouts = 0
        for i in 1..<max(n, 1) where smooth[i] == "W" && smooth[i - 1] != "W" { wakeBouts += 1 }
        let deep = smooth.filter { $0 == "D" }.count
        let rem = smooth.filter { $0 == "R" }.count
        let light = smooth.filter { $0 == "L" }.count
        return (String(smooth), deep, rem, light, wakeBouts)
    }

    /// Sleep score (0–100): duration, efficiency, deep and REM share, calm.
    static func sleepScore(_ n: NightSummary, target: Double) -> Int {
        let staged = Double((n.deepMin ?? 0) + (n.remMin ?? 0) + (n.lightMin ?? 0))
        let asleep = Double(n.asleepMin)
        let duration = min(n.sleepHours / max(target, 1), 1) * 30
        let eff = asleep / max(asleep + Double(n.awakeMin), 1)
        let efficiency = min(max((eff - 0.75) / 0.2, 0), 1) * 20
        let deepPct = staged > 0 ? Double(n.deepMin ?? 0) / staged : 0
        let remPct = staged > 0 ? Double(n.remMin ?? 0) / staged : 0
        let deep = min(deepPct / 0.18, 1) * 15
        let rem = min(remPct / 0.22, 1) * 15
        let calm = n.quality * 10 + (10 - Double(min(n.wakeBouts ?? 0, 5)) * 2)
        return Int(min(100, max(1, duration + efficiency + deep + rem + calm)).rounded())
    }

    /// Breathing from heartbeats: median of 5-minute blocks
    static func rsaRespiration(beats: [(t: Double, rr: Double, valid: Bool)], from: Double, to: Double) -> Double? {
        var rates: [Double] = []
        var blockStart = from
        while blockStart + 300 <= to {
            let blk = beats.filter { $0.t >= blockStart && $0.t < blockStart + 300 }
            let valid = blk.filter { $0.valid }
            if blk.count >= 150, Double(valid.count) / Double(blk.count) >= 0.85,
               let r = Breathing.fromBeats(valid.map { (t: $0.t, rr: $0.rr) }) {
                rates.append(r)
            }
            blockStart += 300
        }
        guard rates.count >= 6 else { return nil }
        let sorted = rates.sorted()
        return sorted[sorted.count / 2]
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

    // MARK: Energy, zones, workouts

    struct DayActivity {
        var kcal: Double
        var azm: Int
        var zones: [Int]
        var workouts: [Workout]
        var hrAvg: Double?
        var hrMin: Double?
        var hrMax: Double?
        var activeHours: Int
        var effort: Double
    }

    /// Edwards-style 5-zone TRIMP on % of heart-rate reserve, compressed to 0–100:
    /// effort = 100 × ln(TRIMP + 1) / ln(7201)   (idea and scale from NOOP's StrainScorer)
    static func zoneWeight(_ r: Double) -> Int {
        if r >= 0.9 { return 5 }
        if r >= 0.8 { return 4 }
        if r >= 0.7 { return 3 }
        if r >= 0.6 { return 2 }
        if r >= 0.5 { return 1 }
        return 0
    }

    static func effort(fromTrimp t: Double) -> Double { min(100, 100 * log(t + 1) / log(7201)) }

    /// Keytel et al. (2005): energy from heart rate, kcal/min
    static func keytel(hr: Double, mass: Double, age: Double, female: Bool) -> Double {
        let kj = female ? (-20.4022 + 0.4472 * hr - 0.1263 * mass + 0.074 * age)
                        : (-55.0969 + 0.6309 * hr + 0.1988 * mass + 0.2017 * age)
        return max(0, kj / 4.184)
    }

    static func dayActivity(_ minutes: [MinuteRecord], dayStart: Double, rhr: Double, prefs: PrefsSnapshot) -> DayActivity {
        let reserve = max(prefs.hrMax - rhr, 40)
        let bmrMin = prefs.bmr / 1440
        let elapsed = min(1440, max(0, Int((Date().timeIntervalSince1970 - dayStart) / 60)))
        var kcal = 0.0
        var azm = 0
        var zones = [0, 0, 0]
        var hrs: [Double] = []
        var worn = 0
        var activeByHour = [Int](repeating: 0, count: 24)
        var edwards = 0.0
        for m in minutes {
            let hour = min(23, max(0, Int((m.t - dayStart) / 3600)))
            if (m.act ?? 0) >= activeAct { activeByHour[hour] += 1 }
            guard let h = m.hr, m.validFrac >= 0.5 else { continue }
            worn += 1
            hrs.append(h)
            let r = (h - rhr) / reserve
            if r >= 0.3 {
                kcal += max(keytel(hr: h, mass: prefs.mass, age: prefs.age, female: prefs.female), bmrMin * 1.2)
            } else {
                kcal += bmrMin * 1.2
            }
            edwards += Double(zoneWeight(r))
            if r >= 0.85 { zones[2] += 1; azm += 2 }
            else if r >= 0.6 { zones[1] += 1; azm += 2 }
            else if r >= 0.4 { zones[0] += 1; azm += 1 }
        }
        kcal += Double(max(0, elapsed - worn)) * bmrMin * 1.2

        // Workouts: at least 10 minutes above 40 % of heart-rate reserve (gaps up to 3 min allowed)
        var workouts: [Workout] = []
        var current: [MinuteRecord] = []
        var lastT = -1e9
        func closeWorkout() {
            guard current.count >= 10, let first = current.first, let last = current.last else { current = []; return }
            let hr = current.compactMap { $0.hr }
            let avg = hr.reduce(0, +) / Double(max(hr.count, 1))
            var wk = 0.0, wz = 0, wt = 0.0
            let k = prefs.female ? 1.67 : 1.92
            for x in hr {
                let r = (x - rhr) / reserve
                wk += max(keytel(hr: x, mass: prefs.mass, age: prefs.age, female: prefs.female), bmrMin)
                wz += r >= 0.6 ? 2 : (r >= 0.4 ? 1 : 0)
                if r > 0.3 { wt += min(r, 1.05) * 0.64 * exp(k * min(r, 1.05)) }
            }
            var w = Workout(start: first.t, end: last.t + 60, avgHr: avg, maxHr: hr.max() ?? avg,
                            kcal: wk, azm: wz, trimp: wt)
            var z5 = [0, 0, 0, 0, 0]
            for x in hr {
                let zw = zoneWeight((x - rhr) / reserve)
                if zw > 0 { z5[zw - 1] += 1 }
            }
            w.zones = z5
            // Heart-rate recovery: last minute of effort vs 1, 2 and 5 minutes later
            let endHR = current.suffix(2).compactMap { $0.hr }.max() ?? avg
            func hrAt(_ k: Double) -> Double? {
                minutes.first { abs($0.t - (last.t + k * 60)) < 31 && $0.validFrac >= 0.5 }?.hr
            }
            w.hrr1 = hrAt(1).map { endHR - $0 }
            w.hrr2 = hrAt(2).map { endHR - $0 }
            w.hrr5 = hrAt(5).map { endHR - $0 }
            workouts.append(w)
            current = []
        }
        for m in minutes {
            guard let h = m.hr, m.validFrac >= 0.5 else { continue }
            if (h - rhr) / reserve >= 0.4 {
                if m.t - lastT > 4 * 60 { closeWorkout() }
                current.append(m)
                lastT = m.t
            }
        }
        closeWorkout()

        return DayActivity(kcal: kcal, azm: azm, zones: zones, workouts: workouts,
                           hrAvg: hrs.isEmpty ? nil : hrs.reduce(0, +) / Double(hrs.count),
                           hrMin: hrs.min(), hrMax: hrs.max(),
                           activeHours: (9...17).filter { activeByHour[$0] >= 5 }.count,
                           effort: effort(fromTrimp: edwards))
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
            if back >= 2, let cached = nightCache[key], !cached.found || cached.v == nightVersion {
                if cached.found { nights.append(cached) }
            } else if hasFolder {
                let from = Date(timeIntervalSince1970: s - 6 * 3600)
                let to = Date(timeIntervalSince1970: s + 14 * 3600)
                let slice = store.minutes(from: from, to: to)
                let beats = store.beats(from: from, to: to)
                let night = detectNight(key: key, dayStart: day, minutes: slice, ref: ref,
                                        beats: beats, sleepTarget: prefs.sleepTarget)
                nightCache[key] = night
                if night.found { nights.append(night) }
            }

            // Day load
            if back >= 2, let cached = dayCache[key], cached.v == dayVersion {
                loads.append(cached)
            } else if FileManager.default.fileExists(atPath: store.dayDir(key).path) {
                let dayMinutes = store.minutes(from: day, to: Date(timeIntervalSince1970: s + 86400))
                let rhr = nights.last?.rhr ?? rhrGuess
                let l = dayLoad(dayMinutes, rhr: rhr, hrMax: prefs.hrMax, female: prefs.female)
                let wear = dayMinutes.filter { $0.validFrac >= 0.5 }.count
                var d = DayLoad(key: key, trimp: l.trimp, activeMin: l.active,
                                episodes: store.episodeCount(dayKey: key), wearMin: wear)
                // Breathing at rest during the day (outside the night's sleep)
                let sleepEnd = nights.last(where: { $0.key == key })?.end ?? 0
                let rest = dayMinutes.filter { $0.t > sleepEnd && $0.t < s + 22 * 3600 && ($0.act ?? 99) < breathAct }.compactMap { $0.br }.sorted()
                if rest.count >= 10 { d.respRest = rest[rest.count / 2] }
                let act = dayActivity(dayMinutes, dayStart: s, rhr: rhr, prefs: prefs)
                d.kcal = act.kcal
                d.azm = act.azm
                d.zoneMin = act.zones
                d.workouts = act.workouts
                d.hrAvg = act.hrAvg
                d.hrMin = act.hrMin
                d.hrMax = act.hrMax
                d.accActiveHours = act.activeHours
                d.effort = act.effort
                // Baevsky stress index per hour, from still minutes only
                let beatsDay = store.beats(from: day, to: Date(timeIntervalSince1970: s + 86400))
                let still = Set(dayMinutes.filter { ($0.act ?? 99) < stillAct }.map { Int($0.t / 60) })
                var hourly = [Double](repeating: -1, count: 24)
                for h in 0..<24 {
                    let hs = s + Double(h) * 3600
                    let rr = beatsDay.filter { $0.valid && $0.t >= hs && $0.t < hs + 3600 && still.contains(Int($0.t / 60)) }.map { $0.rr }
                    if let si = Stress.baevsky(rr) { hourly[h] = si }
                }
                d.stressHourly = hourly
                let wake = hourly[8...21].filter { $0 >= 0 }.sorted()
                if wake.count >= 2 { d.stressDay = wake[wake.count / 2] }
                d.v = dayVersion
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
    @Published var chargeMap: [String: ChargeResult] = [:]

    func refresh() {
        guard !busy else { return }
        busy = true
        DataStore.shared.flush()
        let prefs = PrefsSnapshot.current()
        DispatchQueue.global(qos: .utility).async {
            let r = Analysis.run(prefs: prefs)
            // the charge history is computed here too, off the screen's thread
            let charges = Intelligence.charges(nights: r.nights, loads: r.loads)
            DispatchQueue.main.async { self.apply(r, charges: charges) }
        }
    }

    private func apply(_ r: Analysis.Result, charges: [String: ChargeResult]) {
        // one plain update (an animated update of the whole app cost a lot each time the app came back)
        do {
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
            chargeMap = charges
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
