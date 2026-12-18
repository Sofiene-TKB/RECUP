import Foundation

/// Detects jumps from the chest accelerometer of the H10 (200 Hz).
/// In the air the body is in free fall, so the measured acceleration drops close to 0 g.
final class JumpDetector {
    struct Jump: Identifiable {
        let id = UUID()
        let flight: Double        // s
        let contact: Double?      // s, ground contact before this jump (rebound jumps)
        var height: Double { Biomech.heightFromFlight(flight) }   // m
    }

    var onJump: ((Jump) -> Void)?

    private enum State { case ground, air }
    private var state: State = .ground
    private var lowCount = 0
    private var airStart: Double = 0
    private var lastLanding: Double?
    private var firstLowT: Double = 0

    private let freeFall = 400.0     // mG
    private let landing = 900.0      // mG

    func reset() {
        state = .ground
        lowCount = 0
        lastLanding = nil
    }

    /// t in seconds (sensor clock), x/y/z in mG
    func add(t: Double, x: Double, y: Double, z: Double) {
        let mag = (x * x + y * y + z * z).squareRoot()
        switch state {
        case .ground:
            if mag < freeFall {
                if lowCount == 0 { firstLowT = t }
                lowCount += 1
                if lowCount >= 6 {          // 30 ms of free fall = take-off
                    state = .air
                    airStart = firstLowT
                }
            } else {
                lowCount = 0
            }
        case .air:
            if mag > landing {
                let flight = t - airStart
                state = .ground
                lowCount = 0
                if flight > 0.12 && flight < 1.3 {
                    var contact: Double?
                    if let l = lastLanding, airStart - l < 1.0 { contact = airStart - l }
                    onJump?(Jump(flight: flight, contact: contact))
                }
                lastLanding = t
            } else if t - airStart > 1.5 {
                state = .ground      // phone/belt fell or bad data
                lowCount = 0
            }
        }
    }
}
