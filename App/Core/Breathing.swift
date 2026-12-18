import Foundation

/// Breathing-rate estimation, from the chest accelerometer or from heartbeats (respiratory sinus arrhythmia).
enum Breathing {
    static func movingAverage(_ v: [Double], window: Int) -> [Double] {
        let n = v.count
        guard n > 0 else { return [] }
        var prefix = [Double](repeating: 0, count: n + 1)
        for i in 0..<n { prefix[i + 1] = prefix[i] + v[i] }
        let half = max(window, 1) / 2
        var out = [Double](repeating: 0, count: n)
        for i in 0..<n {
            let a = max(0, i - half)
            let b = min(n, i + half + 1)
            out[i] = (prefix[b] - prefix[a]) / Double(b - a)
        }
        return out
    }

    /// Detrended, smoothed signal used for counting breaths
    static func filtered(_ sig: [Double], fs: Double) -> [Double] {
        let trend = movingAverage(sig, window: Int(fs * 10))
        let d = zip(sig, trend).map { $0 - $1 }
        return movingAverage(d, window: max(1, Int(fs * 0.8)))
    }

    /// Breaths per minute from a periodic signal, or nil if no regular breathing is visible.
    static func rate(_ sig: [Double], fs: Double) -> Double? {
        guard fs > 0, Double(sig.count) >= fs * 20 else { return nil }
        let d = filtered(sig, fs: fs)
        let mean = d.reduce(0, +) / Double(d.count)
        let sd = (d.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(d.count)).squareRoot()
        guard sd > 1e-9 else { return nil }
        let hi = 0.3 * sd, lo = -0.3 * sd
        var up = false, down = false
        var ups: [Double] = []
        for (i, x) in d.enumerated() {
            if x > hi && !up {
                if down {
                    let t = Double(i) / fs
                    if ups.isEmpty || t - ups[ups.count - 1] >= 1.5 { ups.append(t) }
                }
                up = true; down = false
            } else if x < lo {
                down = true; up = false
            }
        }
        guard ups.count >= 3 else { return nil }
        let iv = zip(ups.dropFirst(), ups).map { $0 - $1 }
        let mi = iv.reduce(0, +) / Double(iv.count)
        let cv = (iv.reduce(0) { $0 + ($1 - mi) * ($1 - mi) } / Double(iv.count)).squareRoot() / mi
        guard cv <= 0.5 else { return nil }
        let r = 60 / mi
        return (r >= 4 && r <= 40) ? r : nil
    }

    /// From one minute of accelerometer data (mG): uses the axis that moves the most.
    static func fromAcc(x: [Double], y: [Double], z: [Double], fs: Double) -> Double? {
        guard fs >= 5 else { return nil }
        // Downsample to ~5 Hz to save work
        let step = max(1, Int((fs / 5).rounded()))
        func down(_ v: [Double]) -> [Double] {
            stride(from: 0, to: v.count - step + 1, by: step).map { i in v[i..<(i + step)].reduce(0, +) / Double(step) }
        }
        let f2 = fs / Double(step)
        let axes = [down(x), down(y), down(z)]
        var best: [Double] = []
        var bestVar = -1.0
        for a in axes where a.count > 10 {
            let d = filtered(a, fs: f2)
            let m = d.reduce(0, +) / Double(d.count)
            let v = d.reduce(0) { $0 + ($1 - m) * ($1 - m) }
            if v > bestVar { bestVar = v; best = a }
        }
        guard !best.isEmpty else { return nil }
        return rate(best, fs: f2)
    }

    /// From heartbeats (time s, RR ms), resampled at 4 Hz.
    static func fromBeats(_ beats: [(t: Double, rr: Double)]) -> Double? {
        guard beats.count >= 20, let t0 = beats.first?.t, let t1 = beats.last?.t, t1 - t0 >= 30 else { return nil }
        let fs = 4.0
        var sig: [Double] = []
        var j = 0
        var tt = t0
        while tt <= t1 {
            while j < beats.count - 1 && beats[j + 1].t < tt { j += 1 }
            sig.append(beats[j].rr)
            tt += 1 / fs
        }
        return rate(sig, fs: fs)
    }
}
