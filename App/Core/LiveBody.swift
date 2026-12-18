import Foundation

/// Your body, live, for the animations.
/// - Heart: the H10 sends a packet right after each beat with the last RR interval(s),
///   so the moment of the beat and the time to the next one are known. Between packets the
///   rhythm is continued with the last interval.
/// - Breath: the chest strap moves with the rib cage. The accelerometer axis that moves the most
///   is slowly filtered (0.1–0.7 Hz) and normalised to −1 (end of exhale) … +1 (end of inhale).
///   Heart rate rises when you breathe in (sinus arrhythmia): this tells which way is "inhale".
/// Not published: views read it every frame inside a TimelineView, which keeps SwiftUI light.
final class LiveBody {
    static let shared = LiveBody()

    // MARK: heart

    private(set) var lastBeat: Date?
    private(set) var beatPeriod: Double = 1.0      // s
    private(set) var bpm: Double?

    func beat(hr: Int, rrs: [Int]) {
        let now = Date()
        if let rr = rrs.last, rr > 250, rr < 2500 {
            beatPeriod = Double(rr) / 1000
            lastBeat = now
        } else if hr > 25 {
            beatPeriod = 60 / Double(hr)
            if lastBeat == nil || now.timeIntervalSince(lastBeat!) > 3 { lastBeat = now }
        }
        if hr > 25 { bpm = Double(hr) }
        // instantaneous heart rate for the breath polarity
        if let rr = rrs.last, rr > 250 { pushHR(t: now.timeIntervalSince1970, hr: 60000 / Double(rr)) }
    }

    /// 0…1, 1 right on the beat, decaying fast (systole) with a small second bump (dicrotic notch)
    func pulse(at date: Date) -> Double {
        guard let lb = lastBeat, date.timeIntervalSince(lb) < 6 else { return 0 }
        let since = date.timeIntervalSince(lb)
        let phase = since.truncatingRemainder(dividingBy: beatPeriod) / beatPeriod
        let main = exp(-phase * 9)
        let notch = 0.25 * exp(-pow((phase - 0.32) * 14, 2))
        return min(1, main + notch)
    }

    var heartLive: Bool { lastBeat.map { Date().timeIntervalSince($0) < 6 } ?? false }

    // MARK: breath

    private var lp = [0.0, 0.0, 0.0]          // fast low-pass per axis (cuts > ~0.7 Hz)
    private var base = [0.0, 0.0, 0.0]        // slow baseline per axis (removes < ~0.1 Hz)
    private var energy = [0.0, 0.0, 0.0]      // running variance per axis
    private var lastT: Double?
    private var started = false
    private var sig = 0.0
    private var sigVar = 1.0
    private(set) var breathValue = 0.0         // −1 … 1
    private var lastSample = Date.distantPast
    private var polarity = 1.0
    // breathing rate from upward crossings
    private var lastUp: Double?
    private var wasPositive = false
    private(set) var breathRate: Double?       // breaths per minute
    // recent (time, signal) and (time, hr) to find the polarity
    private var sigHist: [(Double, Double)] = []
    private var hrHist: [(Double, Double)] = []
    private var lastPolarityCheck = 0.0
    private var accDecim = 0

    /// t in seconds (sensor clock), x/y/z in mG — called for every accelerometer sample
    func acc(t: Double, x: Double, y: Double, z: Double) {
        // work at ~12 Hz whatever the sensor rate
        if let lt = lastT, t - lt < 0.08 { return }
        let dt = min(0.5, max(0.02, lastT.map { t - $0 } ?? 0.08))
        lastT = t
        let v = [x, y, z]
        if !started {
            lp = v; base = v; started = true
            return
        }
        let aFast = 1 - exp(-dt * 2 * Double.pi * 0.7)
        let aSlow = 1 - exp(-dt * 2 * Double.pi * 0.08)
        let aVar = 1 - exp(-dt / 20)
        var best = 0
        for i in 0..<3 {
            lp[i] += (v[i] - lp[i]) * aFast
            base[i] += (lp[i] - base[i]) * aSlow
            let d = lp[i] - base[i]
            energy[i] += (d * d - energy[i]) * aVar
            if energy[i] > energy[best] { best = i }
        }
        let raw = lp[best] - base[best]
        // big movements (walking, sport) are not breathing: let the value relax to 0
        if abs(raw) > 120 {
            sig *= 0.9
        } else {
            sig = raw
        }
        sigVar += (sig * sig - sigVar) * aVar
        let sd = max(sigVar.squareRoot(), 0.8)
        let target = max(-1, min(1, polarity * sig / (1.6 * sd)))
        breathValue += (target - breathValue) * 0.5
        lastSample = Date()

        // rate
        let now = Date().timeIntervalSince1970
        let pos = breathValue > 0.15
        if pos && !wasPositive {
            if let lu = lastUp {
                let period = now - lu
                if period > 1.5 && period < 20 {
                    let r = 60 / period
                    breathRate = breathRate.map { $0 * 0.7 + r * 0.3 } ?? r
                }
            }
            lastUp = now
        }
        if breathValue < -0.15 { wasPositive = false } else if pos { wasPositive = true }

        // polarity: inhale = heart rate going up
        sigHist.append((now, polarity * sig))
        if sigHist.count > 400 { sigHist.removeFirst(sigHist.count - 400) }
        if now - lastPolarityCheck > 20 { lastPolarityCheck = now; checkPolarity() }
    }

    private func pushHR(t: Double, hr: Double) {
        hrHist.append((t, hr))
        if hrHist.count > 120 { hrHist.removeFirst(hrHist.count - 120) }
    }

    private func checkPolarity() {
        guard sigHist.count > 100, hrHist.count > 20 else { return }
        let hrMean = hrHist.map { $0.1 }.reduce(0, +) / Double(hrHist.count)
        var acc = 0.0
        var n = 0
        var j = 0
        for (t, h) in hrHist {
            while j < sigHist.count - 1 && sigHist[j].0 < t { j += 1 }
            if abs(sigHist[j].0 - t) < 0.5 {
                acc += (h - hrMean) * sigHist[j].1
                n += 1
            }
        }
        // the displayed signal should rise with the heart rate; if it falls, flip it
        if n > 15 && acc < 0 { polarity = -polarity }
    }

    var breathLive: Bool { Date().timeIntervalSince(lastSample) < 3 }

    /// −1 … 1; when the belt does not move with your chest, a calm guided rhythm takes over
    func breath(at date: Date) -> Double {
        if breathLive { return breathValue }
        let rate = breathRate ?? 6
        return sin(date.timeIntervalSinceReferenceDate * 2 * Double.pi * rate / 60)
    }
}
