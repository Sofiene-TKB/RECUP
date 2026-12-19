import CoreMotion

/// One motion manager for the whole app: tilt for the nectars, lean for the depth of the backgrounds
final class MotionHub {
    static let shared = MotionHub()
    private let m = CMMotionManager()
    private var users = 0
    /// angle of gravity in the screen plane (0 when the phone is held straight)
    private(set) var tilt = 0.0
    /// how much the phone leans left/right and forward/back, −1…1
    private(set) var leanX = 0.0
    private(set) var leanY = 0.0

    func start() {
        users += 1
        guard m.isDeviceMotionAvailable, !m.isDeviceMotionActive else { return }
        m.deviceMotionUpdateInterval = 1.0 / 60
        m.startDeviceMotionUpdates(to: .main) { [weak self] d, _ in
            guard let self = self, let g = d?.gravity else { return }
            self.tilt = max(-0.9, min(0.9, atan2(g.x, -g.y)))
            self.leanX = max(-1, min(1, g.x * 1.6))
            self.leanY = max(-1, min(1, (g.z + 0.55) * 1.6))
        }
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 { m.stopDeviceMotionUpdates() }
    }
}
