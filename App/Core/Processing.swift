import Foundation

/// Rejects RR intervals that are physiologically impossible or that jump
/// too much compared to the recent beats (ectopic beats, bad contact).
struct RRFilter {
    private var recent: [Int] = []

    mutating func check(_ rr: Int) -> Bool {
        guard rr >= 300 && rr <= 2000 else { return false }
        defer {
            recent.append(rr)
            if recent.count > 7 { recent.removeFirst() }
        }
        guard recent.count >= 3 else { return true }
        let med = recent.sorted()[recent.count / 2]
        return abs(Double(rr - med)) / Double(med) <= 0.25
    }

    mutating func reset() { recent.removeAll() }
}

/// Turns the beat stream and the accelerometer stream into one record per minute.
final class MinuteAggregator {
    var onMinute: ((MinuteRecord) -> Void)?

    private var current: MinuteRecord?
    private var rrSumValid = 0.0
    private var prevBeatT: Double?
    private var prevValidRR: Int?
    private var mags: [Double] = []
    private var gx = 0.0, gy = 0.0, gz = 0.0

    private func minuteStart(_ t: Double) -> Double { floor(t / 60.0) * 60.0 }

    private func ensure(_ t: Double) {
        let m = minuteStart(t)
        if let c = current {
            if m > c.t { finalize(); current = MinuteRecord(t: m) }
        } else {
            current = MinuteRecord(t: m)
        }
    }

    func addBeat(t: Double, rr: Int, valid: Bool) {
        ensure(t)
        current?.beats += 1
        if valid {
            current?.validBeats += 1
            rrSumValid += Double(rr)
            if let p = prevValidRR, let pt = prevBeatT, t - pt < 2.5 {
                let d = Double(rr - p)
                current?.ssd += d * d
                current?.nd += 1
            }
            prevValidRR = rr
        } else {
            prevValidRR = nil
        }
        prevBeatT = t
    }

    func addAcc(t: Double, x: Double, y: Double, z: Double) {
        ensure(t)
        let mag = (x * x + y * y + z * z).squareRoot()
        mags.append(mag)
        gx += x; gy += y; gz += z
    }

    /// Called regularly: closes the current minute when time has moved on.
    func tick(now: Double) {
        if let c = current, now >= c.t + 65 {
            finalize()
            current = nil
        }
    }

    private func finalize() {
        guard var c = current else { return }
        if c.validBeats > 0 {
            c.hr = 60000.0 / (rrSumValid / Double(c.validBeats))
        }
        if mags.count >= 100 {
            let mean = mags.reduce(0, +) / Double(mags.count)
            c.act = mags.reduce(0) { $0 + abs($1 - mean) } / Double(mags.count)
            let g = Vec3(x: gx, y: gy, z: gz).normalized
            c.gx = g.x; c.gy = g.y; c.gz = g.z
        }
        if c.beats > 0 || c.act != nil { onMinute?(c) }
        rrSumValid = 0
        mags.removeAll(keepingCapacity: true)
        gx = 0; gy = 0; gz = 0
        current = nil
    }
}

/// Detects "body responses": the heart speeds up and HRV drops while you are not moving.
final class StressDetector {
    var onEpisode: ((Double, Double, Bool) -> Void)?   // time, heart rate, notify?

    private var streak = 0
    private var lastEpisode = 0.0

    func evaluate(_ m: MinuteRecord) {
        guard let hr = m.hr, let act = m.act, m.validFrac >= 0.7 else { streak = 0; return }
        let rhr = Prefs.lastRHR
        let still = act < Analysis.stillAct
        let elevated = hr >= rhr + 20
        var lowHRV = true
        if let r = m.rmssd, let night = Prefs.lastNightRMSSD { lowHRV = r < 0.7 * night }
        if still && elevated && lowHRV { streak += 1 } else { streak = 0 }

        if streak >= 3 && m.t - lastEpisode > 1800 {
            lastEpisode = m.t
            streak = 0
            let lying = Analysis.isLying(m, ref: Prefs.uprightRef) ?? false
            onEpisode?(m.t, hr, !lying)
        }
    }
}
