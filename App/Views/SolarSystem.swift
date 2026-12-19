import SwiftUI
import SceneKit
import CoreMotion

// MARK: - Phone attitude for the 3D space (read by the render loop, no SwiftUI redraw)

final class SpaceMotion {
    static let shared = SpaceMotion()
    private let manager = CMMotionManager()
    private let queue = OperationQueue()
    private var users = 0
    private var reference: CMAttitude?
    private(set) var pitch: Double = 0
    private(set) var roll: Double = 0
    private(set) var yaw: Double = 0

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        reference = nil
        manager.deviceMotionUpdateInterval = 1 / 60
        manager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: queue) { [weak self] m, _ in
            guard let self, let a = m?.attitude else { return }
            if self.reference == nil { self.reference = a.copy() as? CMAttitude }
            if let r = self.reference { a.multiply(byInverseOf: r) }
            self.pitch = a.pitch
            self.roll = a.roll
            self.yaw = a.yaw
        }
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 { manager.stopDeviceMotionUpdates() }
    }

    /// The way you hold the phone now becomes the centre
    func recenter() { reference = nil }
}

// MARK: - Scene building blocks

enum SpaceBuilder {
    static func sphere(_ kind: ThemeKind, radius: CGFloat) -> SCNNode {
        let s = SCNSphere(radius: radius)
        s.segmentCount = 72
        let mat = SCNMaterial()
        mat.diffuse.contents = SpaceTextures.surface(kind)
        mat.diffuse.wrapS = .repeat
        if kind == .recovery {
            mat.lightingModel = .constant
            mat.emission.contents = SpaceTextures.surface(kind)
        } else {
            mat.lightingModel = .blinn
            mat.specular.contents = UIColor(white: kind == .breath ? 0.45 : 0.12, alpha: 1)
            mat.shininess = kind == .breath ? 40 : 10
            if let e = SpaceTextures.emission(kind) {
                mat.emission.contents = e
                mat.emission.intensity = 0.9
            }
        }
        s.materials = [mat]
        let n = SCNNode(geometry: s)
        n.name = kind.rawValue
        return n
    }

    /// Soft glow behind a body (atmosphere, corona), always facing the camera
    static func halo(_ kind: ThemeKind, size: CGFloat, strength: CGFloat) -> SCNNode {
        let plane = SCNPlane(width: size, height: size)
        let mat = SCNMaterial()
        mat.diffuse.contents = SpaceTextures.halo(SpaceTextures.uiColor(kind.palette.mid, 1.2), key: kind.rawValue)
        mat.lightingModel = .constant
        mat.blendMode = .add
        mat.writesToDepthBuffer = false
        mat.transparency = strength
        plane.materials = [mat]
        let n = SCNNode(geometry: plane)
        n.constraints = [SCNBillboardConstraint()]
        n.renderingOrder = -1
        return n
    }

    static func ring(_ kind: ThemeKind, radius: CGFloat) -> SCNNode {
        let plane = SCNPlane(width: radius * 2.6, height: radius * 2.6)
        let mat = SCNMaterial()
        mat.diffuse.contents = SpaceTextures.ring(kind)
        mat.lightingModel = .constant
        mat.isDoubleSided = true
        mat.writesToDepthBuffer = false
        plane.materials = [mat]
        let n = SCNNode(geometry: plane)
        n.eulerAngles = SCNVector3(-Float.pi / 2 + 0.35, 0, 0.2)
        return n
    }

    static func label(_ title: String, _ value: String, color: UIColor, width: CGFloat) -> SCNNode {
        let plane = SCNPlane(width: width, height: width * 140 / 480)
        let mat = SCNMaterial()
        mat.diffuse.contents = SpaceTextures.label(title: title, value: value, color: color)
        mat.lightingModel = .constant
        mat.writesToDepthBuffer = false
        mat.readsFromDepthBuffer = false
        plane.materials = [mat]
        let n = SCNNode(geometry: plane)
        n.constraints = [SCNBillboardConstraint()]
        n.renderingOrder = 10
        return n
    }

    static func spin(_ node: SCNNode, seconds: Double) {
        node.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: seconds)))
    }

    static func camera() -> SCNCamera {
        let c = SCNCamera()
        c.fieldOfView = 52
        c.zNear = 0.1
        c.zFar = 1000
        c.wantsHDR = true
        c.bloomIntensity = 1.1
        c.bloomThreshold = 0.75
        c.bloomBlurRadius = 14
        c.wantsExposureAdaptation = false
        c.vignettingIntensity = 0.6
        c.vignettingPower = 0.8
        return c
    }
}

// MARK: - The solar system (home)

final class SolarController: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let rig = SCNNode()
    let cameraNode = SCNNode()
    var planets: [ThemeKind: SCNNode] = [:]
    var labels: [ThemeKind: SCNNode] = [:]
    var labelTexts: [ThemeKind: String] = [:]
    private var tilt = SIMD2<Double>(0, 0)
    private var breathShown = 0.0

    override init() {
        super.init()
        build()
    }

    private func build() {
        scene.background.contents = SpaceTextures.sky(.recovery)
        scene.background.wrapS = .repeat
        scene.background.wrapT = .clamp

        rig.addChildNode(cameraNode)
        cameraNode.camera = SpaceBuilder.camera()
        cameraNode.position = SCNVector3(0, 40, 140)          // starts far away: the intro flight brings it in
        cameraNode.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(rig)

        // the Sun (your charge)
        let sun = SpaceBuilder.sphere(.recovery, radius: 2.4)
        SpaceBuilder.spin(sun, seconds: 60)
        scene.rootNode.addChildNode(sun)
        planets[.recovery] = sun
        let corona = SpaceBuilder.halo(.recovery, size: 13, strength: 0.9)
        corona.name = ThemeKind.recovery.rawValue
        scene.rootNode.addChildNode(corona)
        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .omni
        light.light?.intensity = 1600
        light.light?.color = UIColor(red: 1, green: 0.93, blue: 0.82, alpha: 1)
        light.light?.attenuationStartDistance = 30
        light.light?.attenuationEndDistance = 120
        scene.rootNode.addChildNode(light)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 90
        scene.rootNode.addChildNode(ambient)
        let sunLabel = SpaceBuilder.label("Charge", "—", color: UIColor(Theme.goldLight), width: 4.4)
        sunLabel.position = SCNVector3(0, 3.6, 0)
        sunLabel.name = ThemeKind.recovery.rawValue
        scene.rootNode.addChildNode(sunLabel)
        labels[.recovery] = sunLabel

        // six planets on inclined orbits, each turning on itself
        let sizes: [ThemeKind: CGFloat] = [.heart: 0.75, .breath: 0.9, .sleep: 0.65, .effort: 1.15, .performance: 1.0, .coach: 0.8]
        for (i, k) in ThemeKind.orbit.enumerated() {
            let r: CGFloat = sizes[k] ?? 0.8
            let orbitR: Float = 6 + Float(i) * 2.7
            let plane = SCNNode()                                   // orbital plane, slightly inclined
            plane.eulerAngles = SCNVector3(Float(i % 2 == 0 ? 0.07 : -0.05) * Float(i + 1) * 0.6, 0, Float(i) * 0.04)
            scene.rootNode.addChildNode(plane)
            let pivot = SCNNode()
            pivot.eulerAngles.y = Float(i) * 1.05
            plane.addChildNode(pivot)
            pivot.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 70 + Double(i) * 28)))
            // faint orbit trace
            let torus = SCNTorus(ringRadius: CGFloat(orbitR), pipeRadius: 0.012)
            let tm = SCNMaterial()
            tm.lightingModel = .constant
            tm.diffuse.contents = UIColor(Theme.gold).withAlphaComponent(0.35)
            tm.emission.contents = UIColor(Theme.gold).withAlphaComponent(0.35)
            torus.materials = [tm]
            plane.addChildNode(SCNNode(geometry: torus))

            let holder = SCNNode()
            holder.position = SCNVector3(orbitR, 0, 0)
            holder.name = k.rawValue
            pivot.addChildNode(holder)
            let body = SpaceBuilder.sphere(k, radius: r)
            body.eulerAngles.z = 0.35                               // axial tilt
            SpaceBuilder.spin(body, seconds: 10 + Double(i) * 4)
            holder.addChildNode(body)
            planets[k] = body
            if k != .sleep { holder.addChildNode(SpaceBuilder.halo(k, size: r * 3.2, strength: 0.55)) }
            if k == .effort || k == .performance || k == .coach { holder.addChildNode(SpaceBuilder.ring(k, radius: r)) }
            let label = SpaceBuilder.label(k.title, "", color: UIColor(k.metal.glowLight), width: 3.4)
            label.position = SCNVector3(0, Float(r) + 1.1, 0)
            holder.addChildNode(label)
            labels[k] = label
        }
    }

    /// Flight from deep space to the system when the app opens
    func intro() {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 3.2
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.0, 0.0, 1.0)
        cameraNode.position = SCNVector3(0, 10, 30)
        cameraNode.look(at: SCNVector3(0, 0, 0))
        SCNTransaction.commit()
    }

    func setLabel(_ k: ThemeKind, value: String) {
        guard labelTexts[k] != value, let node = labels[k] else { return }
        labelTexts[k] = value
        let color: UIColor = k == .recovery ? UIColor(Theme.goldLight) : UIColor(k.metal.glowLight)
        node.geometry?.firstMaterial?.diffuse.contents = SpaceTextures.label(title: k == .recovery ? "Charge" : k.title, value: value, color: color)
    }

    func kind(of node: SCNNode?) -> ThemeKind? {
        var n = node
        while let cur = n {
            if let name = cur.name, let k = ThemeKind(rawValue: name) { return k }
            n = cur.parent
        }
        return nil
    }

    // MARK: render loop (runs on the graphics thread, every image)

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let m = SpaceMotion.shared
        // smooth the tilt; the whole space leans with the phone, the sky slides much more
        tilt.x += (max(-0.8, min(0.8, m.roll)) - tilt.x) * 0.12
        tilt.y += (max(-0.8, min(0.8, m.pitch)) - tilt.y) * 0.12
        rig.eulerAngles = SCNVector3(Float(-tilt.y * 0.45), Float(-tilt.x * 0.55), 0)
        scene.background.contentsTransform = SCNMatrix4MakeTranslation(Float(tilt.x * 0.12 + m.yaw * 0.08), Float(tilt.y * 0.08), 0)

        let now = Date()
        if let h = planets[.heart] {
            let s = Float(1 + 0.14 * LiveBody.shared.pulse(at: now))
            h.scale = SCNVector3(s, s, s)
        }
        if let b = planets[.breath] {
            let target = LiveBody.shared.breathTarget()
            breathShown += (target - breathShown) * 0.1
            let s = Float(1 + 0.12 * breathShown)
            b.scale = SCNVector3(s, s, s)
        }
    }
}

struct SolarSystemView: UIViewRepresentable {
    var active: Bool
    var values: [ThemeKind: String]
    var onOpen: (ThemeKind) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onOpen: onOpen) }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero, options: [SCNView.Option.preferredRenderingAPI.rawValue: SCNRenderingAPI.metal.rawValue])
        v.backgroundColor = .black
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 120
        v.rendersContinuously = true
        v.isPlaying = true
        v.allowsCameraControl = true
        v.defaultCameraController.interactionMode = .orbitArcball      // turn it in every direction, 360°
        v.defaultCameraController.inertiaEnabled = true
        v.defaultCameraController.inertiaFriction = 0.06
        v.defaultCameraController.target = SCNVector3(0, 0, 0)
        let c = context.coordinator
        c.view = v
        DispatchQueue.global(qos: .userInitiated).async {
            let controller = SolarController()          // textures and scene built off the screen's thread
            DispatchQueue.main.async {
                c.controller = controller
                v.scene = controller.scene
                v.pointOfView = controller.cameraNode
                v.delegate = controller
                for (k, val) in c.pendingValues { controller.setLabel(k, value: val) }
                controller.intro()
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
        }
        let tap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.tapped(_:)))
        v.addGestureRecognizer(tap)
        SpaceMotion.shared.start()
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        let c = context.coordinator
        c.onOpen = onOpen
        c.pendingValues = values
        if let ctrl = c.controller { for (k, val) in values { ctrl.setLabel(k, value: val) } }
        // nothing is computed while another screen covers the system
        if v.isPlaying != active {
            v.isPlaying = active
            v.rendersContinuously = active
            if active { SpaceMotion.shared.recenter() }
        }
    }

    static func dismantleUIView(_ v: SCNView, coordinator: Coordinator) {
        SpaceMotion.shared.stop()
    }

    final class Coordinator: NSObject {
        var onOpen: (ThemeKind) -> Void
        weak var view: SCNView?
        var controller: SolarController?
        var pendingValues: [ThemeKind: String] = [:]
        init(onOpen: @escaping (ThemeKind) -> Void) { self.onOpen = onOpen }

        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard let v = view, let ctrl = controller else { return }
            let hits = v.hitTest(g.location(in: v), options: [SCNHitTestOption.searchMode: SCNHitTestSearchMode.all.rawValue,
                                                             SCNHitTestOption.ignoreHiddenNodes: true])
            for h in hits {
                if let k = ctrl.kind(of: h.node) {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    onOpen(k)
                    return
                }
            }
        }
    }
}

// MARK: - One planet behind a theme page

final class BackdropController: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let rig = SCNNode()
    let cameraNode = SCNNode()
    var body: SCNNode?
    let kind: ThemeKind
    let heart: Bool
    let breath: Bool
    private var tilt = SIMD2<Double>(0, 0)
    private var breathShown = 0.0

    init(kind: ThemeKind, heart: Bool, breath: Bool) {
        self.kind = kind
        self.heart = heart
        self.breath = breath
        super.init()
        scene.background.contents = SpaceTextures.sky(kind)
        scene.background.wrapS = .repeat
        rig.addChildNode(cameraNode)
        cameraNode.camera = SpaceBuilder.camera()
        cameraNode.position = SCNVector3(0, 0, 12)
        scene.rootNode.addChildNode(rig)

        let holder = SCNNode()
        holder.position = SCNVector3(2.6, -4.2, -2)                   // a huge body rising at the bottom of the screen
        scene.rootNode.addChildNode(holder)
        let b = SpaceBuilder.sphere(kind, radius: 4)
        b.eulerAngles.z = 0.3
        SpaceBuilder.spin(b, seconds: kind == .recovery ? 90 : 40)
        holder.addChildNode(b)
        body = b
        holder.addChildNode(SpaceBuilder.halo(kind, size: kind == .recovery ? 22 : 14, strength: kind == .recovery ? 0.9 : 0.5))
        if kind == .effort || kind == .performance || kind == .coach { holder.addChildNode(SpaceBuilder.ring(kind, radius: 4)) }

        if kind != .recovery {
            let sun = SCNNode()
            sun.light = SCNLight()
            sun.light?.type = .directional
            sun.light?.intensity = 1300
            sun.light?.color = UIColor(red: 1, green: 0.95, blue: 0.88, alpha: 1)
            sun.eulerAngles = SCNVector3(-0.7, -0.9, 0)               // light from the top left
            scene.rootNode.addChildNode(sun)
        }
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 70
        scene.rootNode.addChildNode(ambient)
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let m = SpaceMotion.shared
        tilt.x += (max(-0.8, min(0.8, m.roll)) - tilt.x) * 0.1
        tilt.y += (max(-0.8, min(0.8, m.pitch)) - tilt.y) * 0.1
        rig.eulerAngles = SCNVector3(Float(-tilt.y * 0.35), Float(-tilt.x * 0.45), 0)
        scene.background.contentsTransform = SCNMatrix4MakeTranslation(Float(tilt.x * 0.14 + m.yaw * 0.08), Float(tilt.y * 0.1), 0)
        guard let b = body else { return }
        if heart {
            let s = Float(1 + 0.05 * LiveBody.shared.pulse(at: Date()))
            b.scale = SCNVector3(s, s, s)
        } else if breath {
            breathShown += (LiveBody.shared.breathTarget() - breathShown) * 0.1
            let s = Float(1 + 0.06 * breathShown)
            b.scale = SCNVector3(s, s, s)
        }
    }
}

struct PlanetBackdrop: UIViewRepresentable {
    let kind: ThemeKind
    var heart = false
    var breath = false

    func makeCoordinator() -> Holder { Holder() }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero, options: [SCNView.Option.preferredRenderingAPI.rawValue: SCNRenderingAPI.metal.rawValue])
        v.backgroundColor = .black
        v.isUserInteractionEnabled = false
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 120
        v.rendersContinuously = true
        v.isPlaying = true
        let k = kind, h = heart, b = breath
        DispatchQueue.global(qos: .userInitiated).async {
            let ctrl = BackdropController(kind: k, heart: h, breath: b)
            DispatchQueue.main.async {
                context.coordinator.controller = ctrl
                v.scene = ctrl.scene
                v.pointOfView = ctrl.cameraNode
                v.delegate = ctrl
            }
        }
        SpaceMotion.shared.start()
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {}

    static func dismantleUIView(_ v: SCNView, coordinator: Holder) {
        v.isPlaying = false
        SpaceMotion.shared.stop()
    }

    final class Holder { var controller: BackdropController? }
}
