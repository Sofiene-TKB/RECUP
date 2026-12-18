import UIKit

/// Feel your own body in your hand.
/// - Heart: a firm tap on each heartbeat ("lub") and a lighter one just after ("dub"), in time with the belt.
/// - Breath: soft taps that grow while you breathe in, a fuller one at the top of the breath, silence while you breathe out.
/// Runs on the screen's refresh clock, only while you hold.
final class BodyHaptics: NSObject {
    static let shared = BodyHaptics()
    enum Mode { case heart, breath }

    private var link: CADisplayLink?
    private var mode: Mode = .heart
    private let lub = UIImpactFeedbackGenerator(style: .heavy)
    private let dub = UIImpactFeedbackGenerator(style: .light)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let peak = UIImpactFeedbackGenerator(style: .medium)
    private var lastBeatID: Double?
    private var dubAt: Date?
    private var prevBreath = 0.0
    private var rising = false
    private var lastSoft = Date.distantPast

    func start(_ m: Mode) {
        stop()
        mode = m
        lastBeatID = LiveBody.shared.beatID(at: Date())
        prevBreath = LiveBody.shared.breath(at: Date())
        [lub, dub, soft, peak].forEach { $0.prepare() }
        let l = CADisplayLink(target: self, selector: #selector(tick))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        link = l
    }

    func stop() {
        link?.invalidate()
        link = nil
        dubAt = nil
    }

    @objc private func tick() {
        let now = Date()
        switch mode {
        case .heart:
            if let id = LiveBody.shared.beatID(at: now), id != lastBeatID {
                lastBeatID = id
                lub.impactOccurred(intensity: 1.0)
                dubAt = now.addingTimeInterval(0.15)
                lub.prepare()
            }
            if let d = dubAt, now >= d {
                dub.impactOccurred(intensity: 0.55)
                dubAt = nil
                dub.prepare()
            }
        case .breath:
            guard LiveBody.shared.breathLive else { return }
            let b = LiveBody.shared.breath(at: now)
            let delta = b - prevBreath
            prevBreath = b
            if delta > 0.0015 {
                rising = true
                if now.timeIntervalSince(lastSoft) > 0.13 {
                    soft.impactOccurred(intensity: CGFloat(0.2 + 0.6 * (b + 1) / 2))
                    lastSoft = now
                    soft.prepare()
                }
            } else if delta < -0.0015 {
                if rising && b > 0.2 {
                    peak.impactOccurred(intensity: 0.8)     // top of the breath
                    peak.prepare()
                }
                rising = false
            }
        }
    }
}
