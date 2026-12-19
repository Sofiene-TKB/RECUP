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
        // every beat of the packet, back-dated from now, feeds the breathing seen through the heart
        let valid = rrs.filter { $0 > 250 && $0 < 2500 }
        var tBeat = now.timeIntervalSince1970
        var stamps: [(Double, Double)] = []
        for rr in valid.reversed() {
            stamps.append((tBeat, 60000 / Double(rr)))
            tBeat -= Double(rr) / 1000
        }
        for (t, ihr) in stamps.reversed() {
            pushHR(t: t, hr: ihr)
            rsaStep(t: t, hr: ihr)
            rrHist.append((t, 60000 / ihr))
        }
        let cut = now.timeIntervalSince1970 - 300
        if let i = rrHist.firstIndex(where: { $0.0 >= cut }), i > 0 { rrHist.removeFirst(i) }
    }

    // MARK: live HRV (for the balance sympathetic / parasympathetic)
    private(set) var rrHist: [(Double, Double)] = []      // (time s, RR ms), last 5 minutes

    /// RMSSD of the last `window` seconds of beats, nil if too few clean beats
    func rmssd(window: Double = 60) -> Double? {
        let cut = Date().timeIntervalSince1970 - window
        let rr = rrHist.filter { $0.0 >= cut }.map { $0.1 }
        guard rr.count >= 20 else { return nil }
        var s = 0.0, n = 0
        for i in 1..<rr.count {
            let d = rr[i] - rr[i - 1]
            if abs(d) < 200 { s += d * d; n += 1 }
        }
        return n >= 15 ? (s / Double(n)).squareRoot() : nil
    }

    // MARK: breath seen through the heart (respiratory sinus arrhythmia)
    // The heart speeds up when you breathe in and slows down when you breathe out:
    // the beat-to-beat heart rate, filtered to the breathing band (≈ 0.1–0.5 Hz), follows your breath.
    private var rsaLast: Double?
    private var rsaFast = 0.0
    private var rsaBase = 0.0
    private var rsaVar = 4.0
    private var rsaStarted = false
    private(set) var rsaValue = 0.0
    private var rsaSlope = 0.0
    private var rsaWall = 0.0
    private var rsaTime = Date.distantPast
    private var rsaLastUp: Double?
    private var rsaWasUp = false

    private func rsaStep(t: Double, hr: Double) {
        guard !rsaStarted || abs(hr - rsaFast) < 40 else { return }      // ectopic beat or artefact
        if !rsaStarted { rsaFast = hr; rsaBase = hr; rsaStarted = true; rsaLast = t; return }
        let dt = min(3, max(0.25, t - (rsaLast ?? t)))
        rsaLast = t
        let aFast = 1 - exp(-dt * 2 * Double.pi * 0.5)
        let aSlow = 1 - exp(-dt * 2 * Double.pi * 0.07)
        let aVar = 1 - exp(-dt / 25)
        rsaFast += (hr - rsaFast) * aFast
        rsaBase += (rsaFast - rsaBase) * aSlow
        let d = rsaFast - rsaBase
        rsaVar += (d * d - rsaVar) * aVar
        let sd = max(rsaVar.squareRoot(), 0.6)
        let newRsa = max(-1, min(1, d / (1.5 * sd)))
        rsaSlope += ((newRsa - rsaValue) / dt - rsaSlope) * 0.6
        rsaValue = newRsa
        rsaWall = t
        rsaTime = Date()
        // rate from the heart when the chest is not readable
        if rsaValue > 0.2 && !rsaWasUp {
            if let lu = rsaLastUp {
                let period = t - lu
                if period > 1.5 && period < 20 && !chestLive {
                    let r = 60 / period
                    breathRate = breathRate.map { $0 * 0.7 + r * 0.3 } ?? r
                }
            }
            rsaLastUp = t
            rsaWasUp = true
        } else if rsaValue < -0.2 {
            rsaWasUp = false
        }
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

    /// Identifies the current beat (real or continued between two packets); changes exactly when the visual pulse fires
    func beatID(at date: Date) -> Double? {
        guard let lb = lastBeat, date.timeIntervalSince(lb) < 6 else { return nil }
        let n = floor(date.timeIntervalSince(lb) / beatPeriod)
        return lb.timeIntervalSince1970 + n * beatPeriod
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
    private var lastChestMotion = Date.distantPast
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
    // latency compensation: sensor clock -> phone clock, and the slope of the signal
    private var clockOffset: Double?          // wall − sensor, the smallest seen (freshest sample)
    private var lastSensorT = 0.0
    private(set) var breathSlope = 0.0         // d(breathValue)/dt, per second
    private var prevValue = 0.0

    /// t in seconds (sensor clock), x/y/z in mG — called for every accelerometer sample
    func acc(t: Double, x: Double, y: Double, z: Double) {
        // work at ~12 Hz whatever the sensor rate
        if let lt = lastT, t < lt - 1 { lastT = nil; clockOffset = nil }   // the stream restarted: clock went back
        let wall = Date().timeIntervalSince1970
        let off = wall - t
        // keep the smallest offset (the sample that arrived fastest); let it creep up slowly for clock drift
        clockOffset = clockOffset.map { min($0 + 0.0005, off) } ?? off
        lastSensorT = t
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
            lastChestMotion = Date()
        } else {
            sig = raw
        }
        sigVar += (sig * sig - sigVar) * aVar
        let sd = max(sigVar.squareRoot(), 0.8)
        let target = max(-1, min(1, polarity * sig / (1.6 * sd)))
        prevValue = breathValue
        breathValue = target
        let inst = (breathValue - prevValue) / dt
        breathSlope += (inst - breathSlope) * 0.6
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

    /// The chest movement is readable right now
    var chestLive: Bool { Date().timeIntervalSince(lastSample) < 3 && Date().timeIntervalSince(lastChestMotion) > 2 }
    /// The breathing is followed live, by the chest or by the heart
    var breathLive: Bool { chestLive || Date().timeIntervalSince(rsaTime) < 5 }

    enum Source { case chest, heart, none }
    var source: Source {
        if chestLive { return .chest }
        if Date().timeIntervalSince(rsaTime) < 5 { return .heart }
        return .none
    }

    /// Where the breath is NOW, not when the last sample was taken.
    /// The sensor arrives in packets and the filters add a small delay: the breath being almost a sine,
    /// it is pushed forward by that delay with its slope (v·cos ωL + v′/ω · sin ωL).
    private func predicted(at date: Date) -> Double {
        let f = max(0.08, min(0.6, (breathRate ?? 15) / 60))        // breathing frequency, Hz
        let w = 2 * Double.pi * f
        let now = date.timeIntervalSince1970
        var v: Double, dv: Double, age: Double, filterPhase: Double
        switch source {
        case .chest:
            v = breathValue; dv = breathSlope
            age = now - (lastSensorT + (clockOffset ?? 0))
            // low-pass 0.7 Hz delays, baseline 0.08 Hz advances
            filterPhase = atan(f / 0.7) - atan(0.08 / f)
        case .heart:
            v = rsaValue; dv = rsaSlope
            age = now - rsaWall
            filterPhase = atan(f / 0.5) - atan(0.07 / f)
        case .none:
            return 0
        }
        age = max(0, min(2.5, age))
        let phase = w * age + max(0, filterPhase)
        let p = v * cos(phase) + dv / w * sin(phase)
        return max(-1, min(1, p))
    }

    /// Current breath position without smoothing state (safe to read from the 3D render loop)
    func breathTarget() -> Double { predicted(at: Date()) }

    private var shown = 0.0
    private var shownAt = Date.distantPast

    /// −1 (end of exhale) … 1 (end of inhale), always from your own body; 0 and still when nothing is received
    func breath(at date: Date) -> Double {
        let target = predicted(at: date)
        // the prediction already moves between packets; only a light touch against jitter
        let dt = min(0.1, max(0, date.timeIntervalSince(shownAt)))
        shownAt = date
        shown += (target - shown) * min(1, dt * 20)
        return shown
    }
}
