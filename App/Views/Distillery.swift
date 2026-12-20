import SwiftUI
import SceneKit

private func dmix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }
private func dcol(_ v: SIMD3<Double>, _ a: Double = 1) -> Color { Color(red: v.x / 255, green: v.y / 255, blue: v.z / 255).opacity(a) }
private func ucolor(_ v: SIMD3<Double>, _ a: CGFloat = 1) -> UIColor { UIColor(red: v.x / 255, green: v.y / 255, blue: v.z / 255, alpha: a) }

// MARK: - Geometry made by hand: turned glass and copper, swept tubes

enum Forge {
    /// Turns a profile (radius, height) around the vertical axis
    static func lathe(_ prof: [(Float, Float)], segments: Int = 64) -> SCNGeometry {
        var v: [SCNVector3] = [], n: [SCNVector3] = [], t: [CGPoint] = []
        var idx: [Int32] = []
        let m = prof.count
        for i in 0..<m {
            let (r, y) = prof[i]
            let a = prof[max(0, i - 1)], b = prof[min(m - 1, i + 1)]
            var dr = b.0 - a.0, dy = b.1 - a.1
            let l = max(1e-6, (dr * dr + dy * dy).squareRoot()); dr /= l; dy /= l
            for s in 0...segments {
                let th = Float(s) / Float(segments) * 2 * .pi
                let c = cos(th), sn = sin(th)
                v.append(SCNVector3(r * c, y, r * sn))
                n.append(SCNVector3(dy * c, -dr, dy * sn))
                t.append(CGPoint(x: Double(s) / Double(segments), y: Double(i) / Double(m - 1)))
            }
        }
        let w = Int32(segments + 1)
        for i in 0..<Int32(m - 1) {
            for s in 0..<Int32(segments) {
                let a = i * w + s, b = a + 1, c = a + w, d = c + 1
                idx += [a, c, b, b, c, d]
            }
        }
        let geo = SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(normals: n), SCNGeometrySource(textureCoordinates: t)],
                              elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
        return geo
    }

    /// A tube of round section along a path
    static func tube(_ pts: [SCNVector3], radius: Float, sides: Int = 18) -> SCNGeometry {
        var v: [SCNVector3] = [], n: [SCNVector3] = []
        var idx: [Int32] = []
        func sub(_ a: SCNVector3, _ b: SCNVector3) -> SIMD3<Float> { SIMD3(a.x - b.x, a.y - b.y, a.z - b.z) }
        var prevN = SIMD3<Float>(0, 0, 1)
        for i in pts.indices {
            let tg = simd_normalize(sub(pts[min(pts.count - 1, i + 1)], pts[max(0, i - 1)]))
            var nn = simd_cross(tg, simd_cross(prevN, tg))
            if simd_length(nn) < 1e-4 { nn = simd_cross(tg, SIMD3(0, 1, 0)) }
            nn = simd_normalize(nn); prevN = nn
            let bb = simd_cross(tg, nn)
            for s in 0...sides {
                let th = Float(s) / Float(sides) * 2 * .pi
                let d = nn * cos(th) + bb * sin(th)
                v.append(SCNVector3(pts[i].x + d.x * radius, pts[i].y + d.y * radius, pts[i].z + d.z * radius))
                n.append(SCNVector3(d.x, d.y, d.z))
            }
        }
        let w = Int32(sides + 1)
        for i in 0..<Int32(pts.count - 1) {
            for s in 0..<Int32(sides) {
                let a = i * w + s, b = a + 1, c = a + w, d = c + 1
                idx += [a, b, c, b, d, c]
            }
        }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(normals: n)],
                           elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
    }

    static func copper(_ tone: Double = 1) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(red: 0.78 * tone, green: 0.42 * tone, blue: 0.24 * tone, alpha: 1)
        m.metalness.contents = 1.0
        m.roughness.contents = 0.26
        return m
    }

    static func gold() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(red: 1, green: 0.8, blue: 0.48, alpha: 1)
        m.metalness.contents = 1.0
        m.roughness.contents = 0.18
        return m
    }

    static func glass() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(white: 1, alpha: 0.1)
        m.metalness.contents = 0.0
        m.roughness.contents = 0.02
        m.transparencyMode = .dualLayer
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        m.fresnelExponent = 2.5
        m.blendMode = .alpha
        return m
    }

    static func liquid(_ c: SIMD3<Double>) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = ucolor(c, 0.88)
        m.emission.contents = ucolor(c, 1)
        m.emission.intensity = 0.55
        m.roughness.contents = 0.08
        m.metalness.contents = 0.0
        m.transparencyMode = .dualLayer
        return m
    }

    /// A studio for the reflections: warm light from above, two soft boxes, deep black below
    static let environment: UIImage = {
        let size = CGSize(width: 1024, height: 512)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let g = ctx.cgContext
            let space = CGColorSpaceCreateDeviceRGB()
            let grad = CGGradient(colorsSpace: space, colors: [UIColor(red: 1, green: 0.82, blue: 0.6, alpha: 1).cgColor,
                                                               UIColor(red: 0.25, green: 0.16, blue: 0.14, alpha: 1).cgColor,
                                                               UIColor.black.cgColor, UIColor.black.cgColor] as CFArray, locations: [0, 0.3, 0.55, 1])!
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            for (x, w, c) in [(160.0, 150.0, UIColor(white: 1, alpha: 0.95)), (620.0, 220.0, UIColor(red: 1, green: 0.85, blue: 0.7, alpha: 0.9)), (880.0, 90.0, UIColor(red: 0.6, green: 0.8, blue: 1, alpha: 0.7))] {
                g.setFillColor(c.cgColor)
                g.fill(CGRect(x: x, y: 90, width: w, height: 70))
            }
        }
    }()

    static func label(_ title: String, _ value: String, tint: SIMD3<Double>) -> UIImage {
        let size = CGSize(width: 320, height: 120)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let p = NSMutableParagraphStyle(); p.alignment = .center
            let t = NSAttributedString(string: title.uppercased(), attributes: [.font: UIFont.systemFont(ofSize: 26, weight: .semibold), .kern: 4,
                                                                                 .foregroundColor: ucolor(dmix(tint, SIMD3(255, 255, 255), 0.5)), .paragraphStyle: p])
            let v = NSAttributedString(string: value, attributes: [.font: UIFont(name: "Georgia", size: 44) ?? UIFont.systemFont(ofSize: 44),
                                                                    .foregroundColor: UIColor.white, .paragraphStyle: p])
            t.draw(in: CGRect(x: 0, y: 6, width: size.width, height: 36))
            v.draw(in: CGRect(x: 0, y: 46, width: size.width, height: 60))
        }
    }

    static func spark() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { ctx in
            let g = ctx.cgContext
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
            g.drawRadialGradient(grad, startCenter: CGPoint(x: 16, y: 16), startRadius: 0, endCenter: CGPoint(x: 16, y: 16), endRadius: 16, options: [])
        }
    }
}

// MARK: - The scene

final class DistilleryScene: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let camera = SCNNode()
    private var flasks: [ThemeKind: SCNNode] = [:]
    private var liquids: [ThemeKind: SCNNode] = [:]
    private var levels: [ThemeKind: Double] = [:]
    private var mixLiquid = SCNNode()
    private var selected: Set<ThemeKind> = []
    var zoom: Float = 1
    private let target = SCNVector3(0, 0.42, 0)
    static let order: [ThemeKind] = IrisThemes.all.map { $0.kind }

    // round-bottom flask: profile of the glass, and of the liquid up to a level
    private static func flaskProfile(_ h: Float) -> [(Float, Float)] {
        var p: [(Float, Float)] = [(0.001, 0)]
        let rb = h * 0.42
        for i in 1...16 {
            let a = Float(i) / 16 * .pi * 0.86
            p.append((rb * sin(a), rb - rb * cos(a)))
        }
        let top = p.last!.1
        p.append((h * 0.1, top + h * 0.06)); p.append((h * 0.085, top + h * 0.28)); p.append((h * 0.11, top + h * 0.31))
        return p
    }
    private static func liquidProfile(_ h: Float, level: Double) -> [(Float, Float)] {
        let rb = h * 0.42 * 0.94
        let fill = Float(max(0.08, min(0.95, level))) * rb * 1.85
        var p: [(Float, Float)] = [(0.001, 0.008)]
        for i in 1...16 {
            let a = Float(i) / 16 * .pi
            let y = rb - rb * cos(a) + 0.008
            if y >= fill { p.append((rb * sin(acos(max(-1, min(1, (rb - fill) / rb)))), fill)); break }
            p.append((rb * sin(a), y))
        }
        p.append((0.001, p.last!.1))
        return p
    }

    override init() {
        super.init()
        scene.background.contents = UIColor.black
        scene.lightingEnvironment.contents = Forge.environment
        scene.lightingEnvironment.intensity = 1.6
        // camera with bloom and a shallow depth of field
        let cam = SCNCamera()
        cam.fieldOfView = 48
        cam.wantsHDR = true
        cam.bloomIntensity = 1.1
        cam.bloomThreshold = 0.75
        cam.bloomBlurRadius = 14
        cam.wantsDepthOfField = true
        cam.focusDistance = 3.4
        cam.fStop = 3.2
        cam.vignettingIntensity = 0.6
        cam.vignettingPower = 0.8
        cam.wantsExposureAdaptation = false
        cam.zNear = 0.05
        camera.camera = cam
        scene.rootNode.addChildNode(camera)
        buildRoom()
        buildStill()
        buildRing()
        buildDust()
    }

    private func buildRoom() {
        // a black marble table edged with gold
        let table = SCNCylinder(radius: 1.75, height: 0.06)
        let marble = SCNMaterial()
        marble.lightingModel = .physicallyBased
        marble.diffuse.contents = UIColor(white: 0.04, alpha: 1)
        marble.roughness.contents = 0.12
        marble.metalness.contents = 0.0
        table.materials = [marble]
        let tn = SCNNode(geometry: table); tn.position = SCNVector3(0, -0.03, 0)
        scene.rootNode.addChildNode(tn)
        let rim = SCNTorus(ringRadius: 1.75, pipeRadius: 0.018); rim.materials = [Forge.gold()]
        let rn = SCNNode(geometry: rim); rn.position = SCNVector3(0, 0, 0)
        scene.rootNode.addChildNode(rn)
        let floor = SCNFloor(); floor.reflectivity = 0.08
        let fm = SCNMaterial(); fm.diffuse.contents = UIColor.black; fm.lightingModel = .physicallyBased; fm.roughness.contents = 0.6
        floor.materials = [fm]
        let fn = SCNNode(geometry: floor); fn.position = SCNVector3(0, -0.06, 0)
        scene.rootNode.addChildNode(fn)
        // lights: key from above with shadows, warm fire under the still, cold rim from behind
        let key = SCNNode(); key.light = SCNLight(); key.light!.type = .spot
        key.light!.intensity = 1400; key.light!.spotOuterAngle = 70; key.light!.castsShadow = true
        key.light!.shadowRadius = 8; key.light!.shadowSampleCount = 8; key.light!.color = UIColor(red: 1, green: 0.95, blue: 0.88, alpha: 1)
        key.position = SCNVector3(0.6, 3.2, 1.2); key.look(at: SCNVector3(0, 0.3, 0))
        scene.rootNode.addChildNode(key)
        let rimL = SCNNode(); rimL.light = SCNLight(); rimL.light!.type = .directional; rimL.light!.intensity = 500
        rimL.light!.color = UIColor(red: 0.55, green: 0.7, blue: 1, alpha: 1)
        rimL.position = SCNVector3(-1, 2, -3); rimL.look(at: SCNVector3(0, 0.5, 0))
        scene.rootNode.addChildNode(rimL)
        let amb = SCNNode(); amb.light = SCNLight(); amb.light!.type = .ambient; amb.light!.intensity = 60
        scene.rootNode.addChildNode(amb)
    }

    private func buildStill() {
        // the pot of hammered copper, its helmet and the swan neck that runs to the receiving flask
        let potProf: [(Float, Float)] = [(0.001, 0.12), (0.2, 0.13), (0.3, 0.2), (0.34, 0.32), (0.33, 0.45), (0.27, 0.56), (0.16, 0.62), (0.12, 0.66), (0.13, 0.68)]
        let pot = SCNNode(geometry: Forge.lathe(potProf)); pot.geometry!.materials = [Forge.copper()]
        scene.rootNode.addChildNode(pot)
        let bandGeo = SCNTorus(ringRadius: 0.335, pipeRadius: 0.012); bandGeo.materials = [Forge.gold()]
        for y: Float in [0.3, 0.42] { let b = SCNNode(geometry: bandGeo); b.position = SCNVector3(0, y, 0); scene.rootNode.addChildNode(b) }
        let helmProf: [(Float, Float)] = [(0.13, 0.68), (0.2, 0.72), (0.23, 0.82), (0.2, 0.92), (0.12, 0.98), (0.06, 1.0), (0.001, 1.0)]
        let helm = SCNNode(geometry: Forge.lathe(helmProf)); helm.geometry!.materials = [Forge.copper(1.08)]
        scene.rootNode.addChildNode(helm)
        let knob = SCNNode(geometry: SCNSphere(radius: 0.035)); knob.geometry!.materials = [Forge.gold()]; knob.position = SCNVector3(0, 1.02, 0)
        scene.rootNode.addChildNode(knob)
        // swan neck: up from the helmet, then down and forward to the receiver in front
        var neck: [SCNVector3] = []
        for i in 0...40 {
            let t = Float(i) / 40
            let x = 0.18 + 0.05 * sin(t * .pi)
            let y = 0.88 + 0.12 * sin(t * .pi * 0.9) - 0.55 * t * t
            let z = 0.08 + 0.95 * t
            neck.append(SCNVector3(x * (1 - t), y, z))
        }
        let nn = SCNNode(geometry: Forge.tube(neck, radius: 0.028)); nn.geometry!.materials = [Forge.copper(1.05)]
        scene.rootNode.addChildNode(nn)
        // a copper coil cooling the vapour on the way
        var coil: [SCNVector3] = []
        for i in 0...160 {
            let t = Float(i) / 160
            let a = t * .pi * 2 * 5
            coil.append(SCNVector3(-0.62 + 0.11 * cos(a), 0.16 + 0.5 * t, -0.2 + 0.11 * sin(a)))
        }
        let cn = SCNNode(geometry: Forge.tube(coil, radius: 0.012)); cn.geometry!.materials = [Forge.copper(0.95)]
        scene.rootNode.addChildNode(cn)
        let jacket = SCNNode(geometry: Forge.lathe([(0.15, 0.1), (0.16, 0.12), (0.16, 0.72), (0.15, 0.74)])); jacket.geometry!.materials = [Forge.glass()]
        jacket.position = SCNVector3(-0.62, 0, -0.2)
        scene.rootNode.addChildNode(jacket)
        var link: [SCNVector3] = []
        for i in 0...20 { let t = Float(i) / 20; link.append(SCNVector3(-0.2 - 0.42 * t, 0.86 - 0.2 * t + 0.08 * sin(t * .pi), -0.05 - 0.15 * t)) }
        let ln = SCNNode(geometry: Forge.tube(link, radius: 0.02)); ln.geometry!.materials = [Forge.copper()]
        scene.rootNode.addChildNode(ln)
        // the fire under the pot
        let brazier = SCNNode(geometry: Forge.lathe([(0.24, 0.0), (0.26, 0.02), (0.22, 0.1), (0.2, 0.11)])); brazier.geometry!.materials = [Forge.gold()]
        scene.rootNode.addChildNode(brazier)
        let fire = SCNNode(); fire.light = SCNLight(); fire.light!.type = .omni; fire.light!.intensity = 900
        fire.light!.color = UIColor(red: 1, green: 0.55, blue: 0.2, alpha: 1); fire.light!.attenuationEndDistance = 1.6
        fire.position = SCNVector3(0, 0.1, 0.1)
        scene.rootNode.addChildNode(fire)
        let flames = SCNParticleSystem()
        flames.particleImage = Forge.spark()
        flames.birthRate = 120; flames.particleLifeSpan = 0.6; flames.particleLifeSpanVariation = 0.2
        flames.particleVelocity = 0.25; flames.spreadingAngle = 12; flames.emittingDirection = SCNVector3(0, 1, 0)
        flames.particleSize = 0.05; flames.particleSizeVariation = 0.02
        flames.particleColor = UIColor(red: 1, green: 0.6, blue: 0.2, alpha: 0.9); flames.blendMode = .additive
        flames.emitterShape = SCNCylinder(radius: 0.14, height: 0.01)
        let fe = SCNNode(); fe.position = SCNVector3(0, 0.1, 0); fe.addParticleSystem(flames)
        scene.rootNode.addChildNode(fe)
        let o = SCNAction.sequence([.customAction(duration: 0.4) { n, t in n.light?.intensity = 800 + 250 * sin(t * 18) }])
        fire.runAction(.repeatForever(o))
    }

    private func buildRing() {
        let all = DistilleryScene.order
        // the receiving flask, in front, where the mix collects
        let mixH: Float = 0.62
        let mix = SCNNode(geometry: Forge.lathe(DistilleryScene.flaskProfile(mixH))); mix.geometry!.materials = [Forge.glass()]
        mix.position = SCNVector3(0, 0, 1.1)
        scene.rootNode.addChildNode(mix)
        mixLiquid = SCNNode(geometry: Forge.lathe(DistilleryScene.liquidProfile(mixH, level: 0.5)))
        mixLiquid.geometry!.materials = [Forge.liquid(IrisThemes.nectar.pal[1])]
        mix.addChildNode(mixLiquid)
        let collar = SCNNode(geometry: SCNTorus(ringRadius: CGFloat(mixH * 0.11), pipeRadius: 0.01)); collar.geometry!.materials = [Forge.gold()]
        collar.position = SCNVector3(0, mixH * 0.42 * 1.86 + mixH * 0.3, 0)
        mix.addChildNode(collar)
        // the seven nectars, each in its flask around the still
        for (i, k) in all.enumerated() {
            let phi = Float.pi / 2 + Float(i + 1) * (2 * .pi / 8)
            let R: Float = 1.18
            let h: Float = 0.44
            let node = SCNNode(geometry: Forge.lathe(DistilleryScene.flaskProfile(h)))
            node.geometry!.materials = [Forge.glass()]
            node.name = "flask-\(k.rawValue)"
            node.position = SCNVector3(R * cos(phi), 0, R * sin(phi))
            let liq = SCNNode(geometry: Forge.lathe(DistilleryScene.liquidProfile(h, level: 0.5)))
            liq.geometry!.materials = [Forge.liquid(IrisThemes.theme(k).pal[1])]
            liq.name = node.name
            node.addChildNode(liq)
            let base = SCNNode(geometry: SCNCylinder(radius: 0.13, height: 0.02)); base.geometry!.materials = [Forge.gold()]
            base.position = SCNVector3(0, 0.0, 0)
            node.addChildNode(base)
            let glow = SCNNode(); glow.light = SCNLight(); glow.light!.type = .omni; glow.light!.intensity = 120
            glow.light!.color = ucolor(IrisThemes.theme(k).pal[1]); glow.light!.attenuationEndDistance = 0.6
            glow.position = SCNVector3(0, 0.12, 0); glow.name = "glow"
            node.addChildNode(glow)
            let plane = SCNPlane(width: 0.36, height: 0.135)
            let pm = SCNMaterial(); pm.diffuse.contents = Forge.label(IrisThemes.theme(k).name, "—", tint: IrisThemes.theme(k).pal[1])
            pm.lightingModel = .constant; pm.isDoubleSided = true; pm.writesToDepthBuffer = false
            plane.materials = [pm]
            let lab = SCNNode(geometry: plane); lab.position = SCNVector3(0, h * 1.12 + 0.09, 0); lab.name = "label"
            lab.constraints = [SCNBillboardConstraint()]
            node.addChildNode(lab)
            scene.rootNode.addChildNode(node)
            flasks[k] = node; liquids[k] = liq
            node.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.012, z: 0, duration: 1.6 + Double(i) * 0.1), .moveBy(x: 0, y: -0.012, z: 0, duration: 1.6 + Double(i) * 0.1)])))
        }
    }

    private func buildDust() {
        let dust = SCNParticleSystem()
        dust.particleImage = Forge.spark()
        dust.birthRate = 40; dust.particleLifeSpan = 9
        dust.particleVelocity = 0.04; dust.particleVelocityVariation = 0.03; dust.spreadingAngle = 180
        dust.particleSize = 0.012; dust.particleSizeVariation = 0.008
        dust.particleColor = UIColor(red: 1, green: 0.86, blue: 0.6, alpha: 0.8); dust.blendMode = .additive
        dust.emitterShape = SCNBox(width: 3.4, height: 1.8, length: 3.4, chamferRadius: 0)
        let n = SCNNode(); n.position = SCNVector3(0, 0.9, 0); n.addParticleSystem(dust)
        scene.rootNode.addChildNode(n)
        let steam = SCNParticleSystem()
        steam.particleImage = Forge.spark()
        steam.birthRate = 18; steam.particleLifeSpan = 2.5; steam.particleVelocity = 0.12; steam.spreadingAngle = 14
        steam.emittingDirection = SCNVector3(0, 1, 0)
        steam.particleSize = 0.05; steam.particleSizeVariation = 0.03
        steam.particleColor = UIColor(white: 1, alpha: 0.12); steam.blendMode = .additive
        let s = SCNNode(); s.position = SCNVector3(0, 0.62 * 1.1, 1.1); s.addParticleSystem(steam)
        scene.rootNode.addChildNode(s)
    }

    /// Fill each flask with today's nectar and write its value
    func update(levels: [ThemeKind: (Double, String)], mix: Double, mixColor: SIMD3<Double>) {
        for (k, v) in levels {
            self.levels[k] = v.0
            if let liq = liquids[k] {
                liq.geometry = Forge.lathe(DistilleryScene.liquidProfile(0.44, level: v.0))
                liq.geometry!.materials = [Forge.liquid(IrisThemes.theme(k).pal[1])]
            }
            if let lab = flasks[k]?.childNode(withName: "label", recursively: false), let plane = lab.geometry as? SCNPlane {
                plane.materials.first?.diffuse.contents = Forge.label(IrisThemes.theme(k).name, v.1, tint: IrisThemes.theme(k).pal[1])
            }
        }
        setMix(mix, mixColor)
    }

    func setMix(_ level: Double, _ c: SIMD3<Double>) {
        mixLiquid.geometry = Forge.lathe(DistilleryScene.liquidProfile(0.62, level: level))
        mixLiquid.geometry!.materials = [Forge.liquid(c)]
    }

    func select(_ k: ThemeKind, on: Bool) {
        guard let n = flasks[k] else { return }
        n.removeAction(forKey: "lift")
        n.runAction(.move(to: SCNVector3(n.position.x, on ? 0.12 : 0, n.position.z), duration: 0.35), forKey: "lift")
        n.childNode(withName: "glow", recursively: false)?.light?.intensity = on ? 600 : 120
        liquids[k]?.geometry?.materials.first?.emission.intensity = on ? 1.4 : 0.55
    }

    /// The selected nectars drain, the receiving flask fills with their blend
    func distill(_ kinds: [ThemeKind], to level: Double, color: SIMD3<Double>, done: @escaping () -> Void) {
        for k in kinds {
            guard let liq = liquids[k] else { continue }
            liq.runAction(.sequence([.scale(to: 0.35, duration: 1.0), .wait(duration: 0.8), .scale(to: 1, duration: 0.8)]))
        }
        mixLiquid.runAction(.sequence([.scale(to: 0.2, duration: 0.5), .run { [weak self] _ in DispatchQueue.main.async { self?.setMix(level, color) } },
                                       .scale(to: 1, duration: 1.2), .run { _ in DispatchQueue.main.async { done() } }]))
    }

    func hit(_ view: SCNView, _ p: CGPoint) -> ThemeKind? {
        for r in view.hitTest(p, options: [.searchMode: SCNHitTestSearchMode.all.rawValue]) {
            var n: SCNNode? = r.node
            while let x = n {
                if let name = x.name, name.hasPrefix("flask-"), let k = ThemeKind(rawValue: String(name.dropFirst(6))) { return k }
                n = x.parent
            }
        }
        return nil
    }

    // the camera floats with the phone: lean it to look around the still
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let hub = MotionHub.shared
        let yaw = Float(hub.leanX) * 0.55 + Float(sin(time * 0.08)) * 0.12
        let pitch = 0.62 + Float(hub.leanY) * 0.12
        let dist: Float = 3.6 / zoom
        let x = target.x + dist * sin(yaw) * cos(pitch)
        let y = target.y + dist * sin(pitch)
        let z = target.z + dist * cos(yaw) * cos(pitch)
        camera.position = SCNVector3(x, y, z)
        camera.look(at: target)
        camera.camera?.focusDistance = CGFloat(dist * 0.86)
    }
}

struct DistilleryView: UIViewRepresentable {
    let model: DistilleryScene
    let onTap: (ThemeKind) -> Void

    func makeCoordinator() -> Coord { Coord(model: model, onTap: onTap) }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = model.scene
        v.pointOfView = model.camera
        v.delegate = model
        v.isPlaying = true
        v.rendersContinuously = true
        v.antialiasingMode = .multisampling4X
        v.backgroundColor = .black
        v.preferredFramesPerSecond = 60
        v.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coord.tap(_:))))
        v.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coord.pinch(_:))))
        return v
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}

    final class Coord: NSObject {
        let model: DistilleryScene
        let onTap: (ThemeKind) -> Void
        private var startZoom: Float = 1
        init(model: DistilleryScene, onTap: @escaping (ThemeKind) -> Void) { self.model = model; self.onTap = onTap }
        @objc func tap(_ g: UITapGestureRecognizer) {
            guard let v = g.view as? SCNView, let k = model.hit(v, g.location(in: v)) else { return }
            onTap(k)
        }
        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            if g.state == .began { startZoom = model.zoom }
            model.zoom = max(0.75, min(2.2, startZoom * Float(g.scale)))
        }
    }
}

// MARK: - The page

struct DistilleryPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    @State private var model = DistilleryScene()
    @State private var selected: [ThemeKind] = []
    @State private var report: DistillReport?
    @State private var working = false
    @State private var page = 0

    var body: some View {
        TabView(selection: $page) {
            ZStack {
                DistilleryView(model: model) { k in toggle(k) }
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    VStack(spacing: 4) {
                        Text("Distillerie").font(.system(size: 26, weight: .light, design: .serif)).foregroundStyle(.white)
                        Text(selected.isEmpty ? "Touche les fioles des nectars à mélanger" : selected.map { IrisThemes.theme($0).name }.joined(separator: " + "))
                            .font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
                    }
                    .padding(.top, 54).shadow(color: .black, radius: 8)
                    Spacer()
                    if let r = report {
                        DistillReportCard(report: r) { withAnimation(.spring) { report = nil } }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        HStack(spacing: 12) {
                            if !selected.isEmpty {
                                Button { clear() } label: {
                                    Text("Vider").font(.system(size: 15)).foregroundStyle(.white).padding(.horizontal, 22).padding(.vertical, 14)
                                        .background(Capsule().fill(.white.opacity(0.08))).overlay(Capsule().strokeBorder(.white.opacity(0.3)))
                                }
                            }
                            Button { distill() } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "flame.fill")
                                    Text(working ? "Distillation…" : selected.isEmpty ? "Distiller tout" : "Distiller \(selected.count) nectar\(selected.count > 1 ? "s" : "")")
                                }
                                .font(.system(size: 16, weight: .medium)).foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 15)
                                .background(Capsule().fill(LinearGradient(colors: [Color(red: 0.86, green: 0.5, blue: 0.26), Color(red: 1, green: 0.78, blue: 0.45)], startPoint: .leading, endPoint: .trailing)))
                                .shadow(color: Color(red: 1, green: 0.6, blue: 0.3).opacity(0.6), radius: 14)
                            }
                            .disabled(working)
                        }
                        .padding(.horizontal, 20)
                        Text("penche le téléphone pour tourner autour · pince pour zoomer · glisse à gauche : récupération →")
                            .font(.system(size: 10, weight: .light)).foregroundStyle(.white.opacity(0.55)).padding(.top, 10)
                    }
                }
                .padding(.bottom, 24)
            }
            .tag(0)
            RecoveryPage().tag(1)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .sensoryFeedback(.selection, trigger: selected)
        .onAppear { MotionHub.shared.start(); refresh() }
        .onDisappear { MotionHub.shared.stop() }
    }

    private func reading(_ k: ThemeKind) -> NectarReading? { NectarLab.reading(k, engine: engine, tests: tests, logs: logs, polar: polar) }

    private func refresh() {
        var lv: [ThemeKind: (Double, String)] = [:]
        for k in DistilleryScene.order { let r = reading(k); lv[k] = (r?.level ?? 0.2, r?.value ?? "—") }
        let score = (engine.todayCharge?.score ?? 40) / 100
        model.update(levels: lv, mix: score, mixColor: dmix(IrisThemes.nectar.pal[1], SIMD3(255, 206, 120), score * 0.5))
    }

    private func toggle(_ k: ThemeKind) {
        let on = !selected.contains(k)
        if on { selected.append(k) } else { selected.removeAll { $0 == k } }
        model.select(k, on: on)
        report = nil
    }

    private func clear() {
        for k in selected { model.select(k, on: false) }
        selected = []; report = nil
    }

    private func distill() {
        let kinds = selected.isEmpty ? DistilleryScene.order : selected
        var color = SIMD3<Double>(0, 0, 0), total = 0.0, lsum = 0.0
        for k in kinds {
            let l = reading(k)?.level ?? 0.2
            color += IrisThemes.theme(k).pal[1] * (0.3 + l); total += 0.3 + l; lsum += l
        }
        color /= max(total, 0.001)
        let level = lsum / Double(kinds.count)
        working = true
        BodyHaptics.shared.start(.heart)
        let e = engine, t = tests, l = logs, p = polar
        model.distill(kinds, to: level, color: color) {
            MainActor.assumeIsolated {
                BodyHaptics.shared.stop()
                let r = DistillReport.make(kinds, level: level, color: color, engine: e, tests: t, logs: l, polar: p)
                withAnimation(.spring(response: 0.5)) { report = r; working = false }
            }
        }
    }
}

// MARK: - What the blend says

struct DistillReport {
    var kinds: [ThemeKind]
    var level: Double
    var color: SIMD3<Double>
    var lines: [(String, String)]          // nectar, value + grade
    var links: [String]
    var verdict: String
    var facts: String

    @MainActor
    static func make(_ kinds: [ThemeKind], level: Double, color: SIMD3<Double>, engine: AnalysisEngine, tests: TestStore, logs: LogStore, polar: PolarService) -> DistillReport {
        var lines: [(String, String)] = []
        var scored: [(ThemeKind, Double)] = []
        for k in kinds {
            let r = NectarLab.reading(k, engine: engine, tests: tests, logs: logs, polar: polar)
            lines.append((IrisThemes.theme(k).name, (r?.value ?? "—") + " · " + NectarGrade.names[NectarGrade.grade(r?.level ?? 0.2)]))
            scored.append((k, r?.level ?? 0.2))
        }
        var links: [String] = []
        if kinds.count >= 2 {
            let since = DayKey.key(Date().addingTimeInterval(-90 * 86400))
            var found: [(Double, String)] = []
            for i in 0..<kinds.count {
                for j in (i + 1)..<kinds.count {
                    let a = NectarSeries.daily(kinds[i], engine: engine, tests: tests, logs: logs)
                    let b = NectarSeries.daily(kinds[j], engine: engine, tests: tests, logs: logs)
                    let keys = a.keys.filter { $0 >= since && b[$0] != nil }.sorted()
                    guard let r = NectarSeries.pearson(keys.map { a[$0]! }, keys.map { b[$0]! }), abs(r) >= 0.2 else { continue }
                    let na = IrisThemes.theme(kinds[i]).name.lowercased(), nb = IrisThemes.theme(kinds[j]).name.lowercased()
                    let strength = abs(r) >= 0.5 ? "fort" : abs(r) >= 0.3 ? "net" : "léger"
                    found.append((abs(r), "Lien \(strength) entre \(na) et \(nb) : quand l'un monte, l'autre a tendance à \(r > 0 ? "monter" : "baisser") (\(keys.count) jours)."))
                }
            }
            links = found.sorted { $0.0 > $1.0 }.prefix(3).map { $0.1 }
            if links.isEmpty { links = ["Pas de lien net entre ces nectars sur tes 90 derniers jours : ils évoluent chacun de leur côté."] }
        }
        let best = scored.max { $0.1 < $1.1 }, worst = scored.min { $0.1 < $1.1 }
        var verdict = "Mélange \(NectarGrade.names[NectarGrade.grade(level)].lowercased()) (\(Int(level * 100)) %). "
        if let b = best, let w = worst, b.0 != w.0 {
            verdict += "\(IrisThemes.theme(b.0).name) porte le mélange ; \(IrisThemes.theme(w.0).name.lowercased()) le tire vers le bas : c'est lui à soigner en priorité aujourd'hui."
        } else if let b = best {
            verdict += level > 0.6 ? "\(IrisThemes.theme(b.0).name) est en bonne forme aujourd'hui." : "\(IrisThemes.theme(b.0).name) mérite ton attention aujourd'hui."
        }
        let facts = lines.map { "\($0.0) : \($0.1)" }.joined(separator: "\n") + "\n" + links.joined(separator: "\n")
        return DistillReport(kinds: kinds, level: level, color: color, lines: lines, links: links, verdict: verdict, facts: facts)
    }
}

struct DistillReportCard: View {
    let report: DistillReport
    let close: () -> Void
    @State private var ai: String?
    @State private var thinking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Circle().fill(dcol(report.color)).frame(width: 14, height: 14).shadow(color: dcol(report.color), radius: 8)
                    Text("Ton nectar distillé").font(.system(size: 18, weight: .light, design: .serif)).foregroundStyle(.white)
                    Spacer()
                    Button(action: close) { Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.7)).frame(width: 30, height: 30).background(Circle().fill(.white.opacity(0.1))) }
                }
                Text(report.verdict).font(.system(size: 14, weight: .light)).foregroundStyle(.white.opacity(0.9)).fixedSize(horizontal: false, vertical: true)
                ForEach(report.lines, id: \.0) { l in
                    HStack { Text(l.0).font(.system(size: 13, design: .serif)).foregroundStyle(.white); Spacer(); Text(l.1).font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.75)) }
                }
                ForEach(report.links, id: \.self) { Text($0).font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true) }
                if let ai {
                    Text(ai).font(.system(size: 13, weight: .light)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                } else {
                    Button { ask() } label: {
                        HStack { if thinking { ProgressView().tint(.white) } else { Image(systemName: "sparkles") }; Text(thinking ? "Analyse…" : "Analyse approfondie par l'IA") }
                            .font(.system(size: 14, weight: .medium)).foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(Capsule().fill(dcol(report.color, 0.45))).overlay(Capsule().strokeBorder(.white.opacity(0.3)))
                    }
                    .disabled(thinking)
                }
            }
            .padding(18)
        }
        .frame(maxHeight: 380)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.ultraThinMaterial).overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.black.opacity(0.5))))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.5), dcol(report.color, 0.4)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        .padding(.horizontal, 14)
    }

    private func ask() {
        thinking = true
        Task {
            let prompt = "Voici le mélange de nectars d'un sportif aujourd'hui (chaque nectar = un système du corps, niveau et qualité) et les liens mesurés sur 90 jours :\n\(report.facts)\nEn 4 phrases maximum, en français et en tutoyant : ce que ce mélange dit de son état, et une action concrète pour aujourd'hui."
            let text: String
            do {
                let c = try await GeminiClient.shared.generateFast(system: "Tu es le coach de l'app Nectar. Réponds court, concret, sans diagnostic médical.", contents: [["role": "user", "parts": [["text": prompt]]]], json: false)
                text = GeminiClient.text(of: c)
            } catch { text = error.localizedDescription }
            await MainActor.run { ai = text; thinking = false }
        }
    }
}
