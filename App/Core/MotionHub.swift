import CoreMotion

/// One motion manager for the whole app: gravity and shakes for the nectars, lean for the depth of the backgrounds
final class MotionHub {
    static let shared = MotionHub()
    private let m = CMMotionManager()
    private var users = 0
    /// angle of gravity in the screen plane, clamped (used by the thin films)
    private(set) var tilt = 0.0
    /// angle of gravity in the screen plane, continuous: keeps turning when the phone turns over
    private(set) var angle = 0.0
    private var rawPrev: Double?
    /// how much gravity lies in the screen plane (0 phone flat on a table … 1 upright)
    private(set) var inPlane = 1.0
    /// shake, in g, in screen directions (x right, y down)
    private(set) var accX = 0.0
    private(set) var accY = 0.0
    /// how much the phone leans left/right and forward/back, −1…1
    private(set) var leanX = 0.0
    private(set) var leanY = 0.0

    func start() {
        users += 1
        guard m.isDeviceMotionAvailable, !m.isDeviceMotionActive else { return }
        m.deviceMotionUpdateInterval = 1.0 / 100
        m.startDeviceMotionUpdates(to: .main) { [weak self] d, _ in
            guard let self = self, let d = d else { return }
            let g = d.gravity
            let raw = atan2(g.x, -g.y)
            if let p = self.rawPrev {
                var dl = raw - p
                if dl > .pi { dl -= 2 * .pi }
                if dl < -.pi { dl += 2 * .pi }
                self.angle += dl
            } else { self.angle = raw }
            self.rawPrev = raw
            self.tilt = max(-0.9, min(0.9, raw))
            self.inPlane = min(1, hypot(g.x, g.y))
            self.accX = d.userAcceleration.x
            self.accY = -d.userAcceleration.y
            self.leanX = max(-1, min(1, g.x * 1.6))
            self.leanY = max(-1, min(1, (g.z + 0.55) * 1.6))
        }
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 { m.stopDeviceMotionUpdates(); rawPrev = nil }
    }
}
