import SwiftUI

private func lmix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }
private func lcol(_ v: SIMD3<Double>, _ a: Double = 1) -> Color { Color(red: v.x / 255, green: v.y / 255, blue: v.z / 255).opacity(a) }
private let lWhite = SIMD3<Double>(255, 255, 255)
private let lBlack = SIMD3<Double>(0, 0, 0)

/// A nectar held in a glass vessel. It follows gravity whatever you do with the phone (tilt it, turn it over),
/// sloshes, splashes when you shake it, and each heartbeat sends a ripple across its surface.
final class NectarOrb {
    let n = 64
    var hgt: [Double]
    var vel: [Double]
    private var acc: [Double]
    var ang = 0.0, angV = 0.0
    var lastPulse = 0.0
    var last: Double?
    var specks: [(x: Double, y: Double, p: Double)] = []
    private var splash = 0.0
    private var surfaceY = 0.0                  // in units of r, liquid frame
    struct Drop { var x, y, vx, vy, life, size: Double }
    private var drops: [Drop] = []
    private static var interiors: [String: [CGPoint]] = [:]

    init() {
        hgt = Array(repeating: 0, count: n)
        vel = Array(repeating: 0, count: n)
        acc = Array(repeating: 0, count: n)
        var r = IrisRandom(s: 51)
        for _ in 0..<30 { specks.append((x: r.next() * 2 - 1, y: r.next(), p: r.next() * 6)) }
    }

    func step(_ now: Double, tilt: Double, pulse: Double) {
        let dt = min(0.05, max(0.001, now - (last ?? now - 1.0 / 60)))
        last = now
        let hub = MotionHub.shared
        // the surface turns towards gravity, the short way round, with lag and overshoot
        var diff = (-hub.angle - ang).truncatingRemainder(dividingBy: 2 * .pi)
        if diff > .pi { diff -= 2 * .pi }
        if diff < -.pi { diff += 2 * .pi }
        let pull = 4 + 36 * hub.inPlane
        let aa = diff * pull - angV * 6.0
        angV += aa * dt
        ang += angV * dt
        // shakes, seen from the liquid: along the surface they push it sideways, across it they make it jump
        let along = hub.accX * cos(ang) + hub.accY * sin(ang)
        let across = -hub.accX * sin(ang) + hub.accY * cos(ang)
        for i in 0..<n {
            let x = Double(i) / Double(n - 1) * 2 - 1
            vel[i] += (-aa * x * 0.05 - along * x * 2.2) * dt * 60 * 0.06
            vel[i] += across * sin(x * 4 + now * 9) * 0.04 * dt * 60
        }
        let jolt = hypot(hub.accX, hub.accY)
        if jolt > 0.55 { splash = min(1.5, splash + (jolt - 0.55) * 1.8) }
        if pulse > 0.75 && lastPulse < 0.5 {
            for i in 0..<n {
                let x = Double(i) / Double(n - 1) * 2 - 1
                vel[i] -= 0.22 * exp(-x * x * 20)
            }
        }
        lastPulse = pulse
        let dxi = 2.0 / Double(n - 1)
        let c2 = pow(1.15 / dxi, 2)
        let subs = 6
        let sdt = dt / Double(subs)
        for _ in 0..<subs {
            for i in 0..<n {
                let l = hgt[max(0, i - 1)], r = hgt[min(n - 1, i + 1)]
                acc[i] = c2 * (l + r - 2 * hgt[i]) - 2.2 * vel[i] - 3 * hgt[i]
            }
            for i in 0..<n {
                vel[i] += acc[i] * sdt
                hgt[i] = max(-0.35, min(0.35, hgt[i] + vel[i] * sdt))
            }
        }
        // drops thrown out of the surface fall back (gravity is always "down" in the liquid's frame)
        for i in drops.indices {
            drops[i].vy += 3.2 * dt
            drops[i].x += drops[i].vx * dt
            drops[i].y += drops[i].vy * dt
            drops[i].life -= dt * 0.6
            if drops[i].vy > 0 && drops[i].y > surfaceY { drops[i].life = 0 }
            if hypot(drops[i].x, drops[i].y) > 1.15 { drops[i].life = 0 }
        }
        drops.removeAll { $0.life <= 0 }
    }

    /// Interior points of a vessel, to find where the surface sits for a given fill whatever the angle
    private static func interior(_ key: String, _ unit: Path) -> [CGPoint] {
        if let p = interiors[key] { return p }
        var pts: [CGPoint] = []
        let steps = 34
        for i in 0..<steps {
            for j in 0..<steps {
                let p = CGPoint(x: -1.6 + 3.2 * (Double(i) + 0.5) / Double(steps), y: -1.6 + 3.2 * (Double(j) + 0.5) / Double(steps))
                if unit.contains(p) { pts.append(p) }
            }
        }
        if pts.isEmpty { pts = [.zero] }
        interiors[key] = pts
        return pts
    }

    /// level 0…1; pal = deep, main, light, accent; shape = vessel outline in −1…1 (a sphere when nil); key = cache name of the shape
    func draw(_ ctx: inout GraphicsContext, c: CGPoint, r: CGFloat, level: Double, pal: [SIMD3<Double>], now: Double, glow: Double,
              shape: Path? = nil, key: String = "sphere") {
        let unit = shape ?? Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2))
        let local = unit.applying(CGAffineTransform(scaleX: r, y: r))
        let outline = local.applying(CGAffineTransform(translationX: c.x, y: c.y))
        // where the surface sits: the fill is shared out over the vessel's inside, measured along gravity
        let pts = NectarOrb.interior(key, unit)
        let ca = cos(ang), sa = sin(ang)
        var ys = pts.map { -sa * Double($0.x) + ca * Double($0.y) }
        ys.sort()
        let lv = max(0.06, min(0.95, level))
        let idx = max(0, min(ys.count - 1, Int(Double(ys.count) * (1 - lv))))
        surfaceY = ys[idx]
        let y0 = surfaceY * Double(r)
        if splash > 0.05 {
            let count = Int(splash * 10)
            for _ in 0..<count {
                drops.append(Drop(x: Double.random(in: -0.7...0.7), y: surfaceY - 0.02, vx: Double.random(in: -0.6...0.6),
                                  vy: -Double.random(in: 0.6...1.6) * min(1.2, splash), life: 1, size: Double.random(in: 0.025...0.06)))
            }
            splash *= 0.5
        }
        ctx.drawLayer { g in
            g.addFilter(.shadow(color: lcol(pal[1], 0.55 * glow), radius: r * 0.45))
            g.fill(outline, with: .color(lcol(lmix(pal[0], lBlack, 0.7))))
        }
        ctx.fill(outline, with: .radialGradient(Gradient(colors: [lcol(lmix(pal[0], lBlack, 0.45)), lcol(lmix(pal[0], lBlack, 0.88))]),
                                                center: c, startRadius: 0, endRadius: r * 1.2))
        var surf: [CGPoint] = []
        for i in 0..<n {
            let x = (Double(i) / Double(n - 1) * 2 - 1) * Double(r) * 1.7
            surf.append(CGPoint(x: x, y: y0 + hgt[i] * Double(r) * 0.6))
        }
        var body = Path()
        body.move(to: CGPoint(x: -r * 1.8, y: r * 1.8))
        body.addLine(to: CGPoint(x: -r * 1.8, y: surf[0].y))
        for i in 0..<(n - 1) {
            body.addQuadCurve(to: CGPoint(x: (surf[i].x + surf[i + 1].x) / 2, y: (surf[i].y + surf[i + 1].y) / 2), control: surf[i])
        }
        body.addLine(to: CGPoint(x: r * 1.8, y: surf[n - 1].y))
        body.addLine(to: CGPoint(x: r * 1.8, y: r * 1.8))
        body.closeSubpath()
        var top = Path()
        for (i, p) in surf.enumerated() { if i == 0 { top.move(to: p) } else { top.addLine(to: p) } }

        ctx.drawLayer { lq in
            lq.translateBy(x: c.x, y: c.y)
            lq.clip(to: local)
            lq.rotate(by: .radians(ang))
            let depthEnd = CGPoint(x: 0, y: y0 + Double(r) * 1.4)
            lq.fill(body, with: .radialGradient(Gradient(colors: [lcol(lmix(pal[2], lWhite, 0.35)), lcol(pal[1]), lcol(lmix(pal[0], lBlack, 0.3))]),
                                                center: CGPoint(x: 0, y: y0 + Double(r) * 0.7), startRadius: 0, endRadius: r * 1.3))
            lq.fill(body, with: .linearGradient(Gradient(colors: [.white.opacity(0.3), .white.opacity(0), lcol(lBlack, 0.25)]),
                                                startPoint: CGPoint(x: 0, y: y0 - 2), endPoint: depthEnd))
            var cs = lq
            cs.blendMode = .plusLighter
            let wob = sin(now * 1.3) * 0.08
            cs.fill(Path(ellipseIn: CGRect(x: -r * (0.45 + wob), y: y0 + Double(r) * 0.55, width: r * (0.9 + wob * 2), height: r * 0.3)),
                    with: .radialGradient(Gradient(colors: [lcol(lmix(pal[3], lWhite, 0.5), 0.45), lcol(pal[3], 0)]),
                                          center: CGPoint(x: 0, y: y0 + Double(r) * 0.7), startRadius: 0, endRadius: r * 0.5))
            for s in specks {
                let px = s.x * Double(r) * 0.9
                let py = y0 + 6 + s.y * Double(r) * 1.2
                let tw = 0.3 + 0.7 * pow(0.5 + 0.5 * sin(now * 1.7 + s.p), 4)
                let sz = (0.6 + 0.9 * tw) * Double(r) / 60
                cs.fill(Path(ellipseIn: CGRect(x: px - sz, y: py - sz, width: sz * 2, height: sz * 2)),
                        with: .color(Color(red: 1, green: 0.86, blue: 0.56).opacity(tw)))
            }
            lq.stroke(top, with: .color(.white.opacity(0.95)), lineWidth: max(1.2, r / 40))
            lq.stroke(top.applying(CGAffineTransform(translationX: 0, y: r / 14)), with: .color(.white.opacity(0.22)), lineWidth: r / 10)
            // drops in flight: little lenses of nectar
            for d in drops {
                let p = CGPoint(x: d.x * Double(r), y: d.y * Double(r))
                let s = d.size * Double(r)
                lq.fill(Path(ellipseIn: CGRect(x: p.x - s, y: p.y - s, width: s * 2, height: s * 2)),
                        with: .radialGradient(Gradient(colors: [lcol(lmix(pal[2], lWhite, 0.6)), lcol(pal[1]), lcol(lmix(pal[0], lBlack, 0.2))]),
                                              center: CGPoint(x: p.x - s * 0.3, y: p.y - s * 0.3), startRadius: 0, endRadius: s))
                lq.fill(Path(ellipseIn: CGRect(x: p.x - s * 0.5, y: p.y - s * 0.6, width: s * 0.4, height: s * 0.3)), with: .color(.white.opacity(0.85)))
            }
        }
        // the glass: a bright sheen clipped to the vessel, a hard spark of light, a rim lit from behind
        var hl = ctx
        hl.clip(to: outline)
        hl.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.8, y: c.y - r * 0.85, width: r * 0.7, height: r * 0.3)), with: .color(.white.opacity(0.26)))
        hl.stroke(outline.applying(CGAffineTransform(translationX: -r * 0.035, y: -r * 0.035)), with: .color(.white.opacity(0.16)), lineWidth: r / 16)
        ctx.fill(Path(ellipseIn: CGRect(x: c.x + r * 0.3, y: c.y - r * 0.55, width: r * 0.08, height: r * 0.08)), with: .color(.white.opacity(0.85)))
        ctx.stroke(outline, with: .linearGradient(Gradient(colors: [.white.opacity(0.85), .white.opacity(0.05), lcol(lmix(pal[2], lWhite, 0.3), 0.6)]),
                                                  startPoint: CGPoint(x: c.x - r, y: c.y - r), endPoint: CGPoint(x: c.x + r, y: c.y + r)), lineWidth: max(1.2, r / 30))
    }
}

/// Depth of field behind a page: a blurred world far away, soft lights in between, fine dust close to you.
/// The three planes slide at different speeds when you lean the phone.
struct DepthBackdrop: View {
    let theme: IrisTheme
    var focus: CGFloat = 170
    private static var orbs: [(x: Double, y: Double, r: Double, c: Int, z: Double)] = {
        var r = IrisRandom(s: 77)
        return (0..<26).map { _ in (x: r.next(), y: r.next(), r: 12 + r.next() * 60, c: Int(r.next() * 4), z: r.next()) }
    }()
    private static var dust: [(x: Double, y: Double, s: Double, p: Double)] = {
        var r = IrisRandom(s: 78)
        return (0..<70).map { _ in (x: r.next(), y: r.next(), s: 0.5 + r.next() * 1.4, p: r.next() * 6) }
    }()

    var body: some View {
        GeometryReader { geo in
            let far = WorldBackdrop.image(theme, size: geo.size, focus: CGPoint(x: geo.size.width / 2, y: focus), blurred: true)
            TimelineView(.animation) { tl in
                Canvas { ctx, size in
                    let now = tl.date.timeIntervalSinceReferenceDate
                    let hub = MotionHub.shared
                    let px = hub.leanX, py = hub.leanY
                    let P = theme.pal
                    ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
                    let s: CGFloat = 1.12
                    ctx.draw(Image(uiImage: far), in: CGRect(x: -size.width * (s - 1) / 2 - px * 16, y: -size.height * (s - 1) / 2 - py * 12,
                                                              width: size.width * s, height: size.height * s))
                    var g = ctx
                    g.blendMode = .plusLighter
                    for o in Self.orbs {
                        let depth = 0.4 + o.z
                        let x = o.x * size.width - px * 40 * depth
                        let y = o.y * size.height - py * 30 * depth + sin(now * 0.15 + o.x * 6) * 8
                        let rr = o.r * (0.7 + o.z * 0.6)
                        g.fill(Path(ellipseIn: CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2)),
                               with: .radialGradient(Gradient(colors: [lcol(P[o.c], 0.16), lcol(P[o.c], 0.07), lcol(P[o.c], 0)]),
                                                     center: CGPoint(x: x, y: y), startRadius: 0, endRadius: rr))
                    }
                    for d in Self.dust {
                        let x = d.x * size.width - px * 85
                        let y = (d.y * size.height - py * 60 - now * 6 * d.s).truncatingRemainder(dividingBy: size.height + 20)
                        let yy = y < -10 ? y + size.height + 20 : y
                        let tw = 0.3 + 0.7 * pow(0.5 + 0.5 * sin(now * 1.4 + d.p), 3)
                        g.fill(Path(ellipseIn: CGRect(x: x - d.s, y: yy - d.s, width: d.s * 2, height: d.s * 2)),
                               with: .color(Color(red: 1, green: 0.88, blue: 0.7).opacity(0.5 * tw)))
                    }
                }
            }
        }
        .ignoresSafeArea()
        .onAppear { MotionHub.shared.start() }
        .onDisappear { MotionHub.shared.stop() }
    }
}


/// Outlines of the vessels that hold each nectar, drawn in −1…1
enum NectarVessel {
    static func shape(_ k: ThemeKind) -> Path {
        switch k {
        case .heart: return heart
        case .breath: return lungs
        case .sleep: return moon
        case .recovery: return neuron
        case .effort: return muscle
        case .nutrition: return apple
        case .performance: return bolt
        case .coach: return flask
        }
    }
    static func key(_ k: ThemeKind) -> String { "vessel-\(k.rawValue)" }

    /// A real heart: two ventricles, the apex leaning left, the aortic arch, the pulmonary trunk, the vena cava
    static let heart: Path = {
        var body = Path()
        body.move(to: CGPoint(x: -0.52, y: -0.3))
        body.addCurve(to: CGPoint(x: -0.78, y: 0.22), control1: CGPoint(x: -0.82, y: -0.22), control2: CGPoint(x: -0.86, y: 0.02))
        body.addCurve(to: CGPoint(x: 0.1, y: 0.95), control1: CGPoint(x: -0.66, y: 0.55), control2: CGPoint(x: -0.2, y: 0.82))
        body.addCurve(to: CGPoint(x: 0.8, y: 0.05), control1: CGPoint(x: 0.52, y: 0.82), control2: CGPoint(x: 0.86, y: 0.45))
        body.addCurve(to: CGPoint(x: 0.28, y: -0.4), control1: CGPoint(x: 0.76, y: -0.3), control2: CGPoint(x: 0.55, y: -0.46))
        body.addCurve(to: CGPoint(x: -0.04, y: -0.3), control1: CGPoint(x: 0.14, y: -0.36), control2: CGPoint(x: 0.04, y: -0.32))
        body.addCurve(to: CGPoint(x: -0.52, y: -0.3), control1: CGPoint(x: -0.22, y: -0.4), control2: CGPoint(x: -0.4, y: -0.38))
        body.closeSubpath()
        var aorta = Path()
        aorta.move(to: CGPoint(x: 0.02, y: -0.32))
        aorta.addCurve(to: CGPoint(x: -0.3, y: -0.84), control1: CGPoint(x: 0.04, y: -0.78), control2: CGPoint(x: -0.12, y: -0.9))
        aorta.addCurve(to: CGPoint(x: -0.46, y: -0.5), control1: CGPoint(x: -0.44, y: -0.8), control2: CGPoint(x: -0.48, y: -0.66))
        var pulm = Path()
        pulm.move(to: CGPoint(x: 0.2, y: -0.36))
        pulm.addCurve(to: CGPoint(x: 0.58, y: -0.62), control1: CGPoint(x: 0.28, y: -0.6), control2: CGPoint(x: 0.42, y: -0.66))
        var cava = Path()
        cava.move(to: CGPoint(x: -0.56, y: -0.25))
        cava.addLine(to: CGPoint(x: -0.6, y: -0.74))
        var branches = Path()
        for (x0, y0, x1, y1) in [(-0.2, -0.84, -0.18, -0.98), (-0.3, -0.85, -0.34, -0.99), (-0.4, -0.8, -0.5, -0.94)] {
            branches.move(to: CGPoint(x: x0, y: y0)); branches.addLine(to: CGPoint(x: x1, y: y1))
        }
        return body
            .union(aorta.strokedPath(StrokeStyle(lineWidth: 0.2, lineCap: .round, lineJoin: .round)))
            .union(pulm.strokedPath(StrokeStyle(lineWidth: 0.17, lineCap: .round)))
            .union(cava.strokedPath(StrokeStyle(lineWidth: 0.14, lineCap: .round)))
            .union(branches.strokedPath(StrokeStyle(lineWidth: 0.07, lineCap: .round)))
    }()

    static let coronaries: Path = {
        var p = Path()
        p.move(to: CGPoint(x: -0.05, y: -0.22))
        p.addCurve(to: CGPoint(x: 0.2, y: 0.8), control1: CGPoint(x: 0.12, y: 0.1), control2: CGPoint(x: 0.05, y: 0.5))
        p.move(to: CGPoint(x: 0.06, y: 0.05))
        p.addCurve(to: CGPoint(x: 0.62, y: 0.35), control1: CGPoint(x: 0.3, y: 0.08), control2: CGPoint(x: 0.5, y: 0.18))
        p.move(to: CGPoint(x: -0.4, y: -0.2))
        p.addCurve(to: CGPoint(x: -0.55, y: 0.45), control1: CGPoint(x: -0.62, y: 0.0), control2: CGPoint(x: -0.6, y: 0.25))
        return p
    }()

    /// Two lungs, the trachea and the bronchi, the notch of the heart on the left lung
    static let lungs: Path = {
        var right = Path()
        right.move(to: CGPoint(x: -0.16, y: -0.5))
        right.addCurve(to: CGPoint(x: -0.84, y: 0.15), control1: CGPoint(x: -0.4, y: -0.72), control2: CGPoint(x: -0.86, y: -0.38))
        right.addCurve(to: CGPoint(x: -0.62, y: 0.88), control1: CGPoint(x: -0.84, y: 0.55), control2: CGPoint(x: -0.8, y: 0.82))
        right.addCurve(to: CGPoint(x: -0.1, y: 0.7), control1: CGPoint(x: -0.42, y: 0.95), control2: CGPoint(x: -0.12, y: 0.9))
        right.addCurve(to: CGPoint(x: -0.16, y: -0.5), control1: CGPoint(x: -0.08, y: 0.3), control2: CGPoint(x: -0.06, y: -0.2))
        right.closeSubpath()
        var left = Path()
        left.move(to: CGPoint(x: 0.16, y: -0.5))
        left.addCurve(to: CGPoint(x: 0.84, y: 0.15), control1: CGPoint(x: 0.4, y: -0.72), control2: CGPoint(x: 0.86, y: -0.38))
        left.addCurve(to: CGPoint(x: 0.62, y: 0.88), control1: CGPoint(x: 0.84, y: 0.55), control2: CGPoint(x: 0.8, y: 0.82))
        left.addCurve(to: CGPoint(x: 0.14, y: 0.74), control1: CGPoint(x: 0.42, y: 0.95), control2: CGPoint(x: 0.2, y: 0.9))
        left.addCurve(to: CGPoint(x: 0.24, y: 0.36), control1: CGPoint(x: 0.3, y: 0.62), control2: CGPoint(x: 0.32, y: 0.44))
        left.addCurve(to: CGPoint(x: 0.16, y: -0.5), control1: CGPoint(x: 0.1, y: 0.2), control2: CGPoint(x: 0.08, y: -0.2))
        left.closeSubpath()
        var airway = Path()
        airway.move(to: CGPoint(x: 0, y: -0.98))
        airway.addLine(to: CGPoint(x: 0, y: -0.42))
        airway.move(to: CGPoint(x: 0, y: -0.44))
        airway.addQuadCurve(to: CGPoint(x: -0.3, y: -0.2), control: CGPoint(x: -0.12, y: -0.38))
        airway.move(to: CGPoint(x: 0, y: -0.44))
        airway.addQuadCurve(to: CGPoint(x: 0.3, y: -0.2), control: CGPoint(x: 0.12, y: -0.38))
        return right.union(left).union(airway.strokedPath(StrokeStyle(lineWidth: 0.15, lineCap: .round, lineJoin: .round)))
    }()

    /// A crescent moon
    static let moon: Path = {
        let full = Path(ellipseIn: CGRect(x: -0.92, y: -0.92, width: 1.84, height: 1.84))
        let bite = Path(ellipseIn: CGRect(x: -0.32, y: -1.05, width: 1.6, height: 1.6))
        return full.subtracting(bite)
    }()

    /// A neuron: its body, its dendrites, its axon and the endings
    static let neuron: Path = {
        let soma = Path(ellipseIn: CGRect(x: -0.4, y: -0.48, width: 0.8, height: 0.8))
        var den = Path()
        for i in 0..<6 {
            let a = -Double.pi / 2 + Double(i - 2) * 0.55 + (i > 2 ? 0.9 : 0)
            guard i != 5 else { continue }
            let p0 = CGPoint(x: cos(a) * 0.3, y: -0.08 + sin(a) * 0.3)
            let p1 = CGPoint(x: cos(a) * 0.72, y: -0.08 + sin(a) * 0.72)
            den.move(to: p0); den.addLine(to: p1)
            for s in [-0.45, 0.45] {
                den.move(to: CGPoint(x: (p0.x + p1.x) / 2 * 1.3, y: -0.08 + ((p0.y + 0.08) + (p1.y + 0.08)) / 2 * 1.3))
                den.addLine(to: CGPoint(x: cos(a + s) * 0.95, y: -0.08 + sin(a + s) * 0.95))
            }
        }
        var axon = Path()
        axon.move(to: CGPoint(x: 0, y: 0.25))
        axon.addCurve(to: CGPoint(x: 0.06, y: 0.82), control1: CGPoint(x: 0.12, y: 0.45), control2: CGPoint(x: -0.1, y: 0.62))
        for dx in [-0.22, 0.0, 0.24] {
            axon.move(to: CGPoint(x: 0.06, y: 0.82)); axon.addLine(to: CGPoint(x: 0.06 + dx, y: 0.97))
        }
        return soma.union(den.strokedPath(StrokeStyle(lineWidth: 0.11, lineCap: .round, lineJoin: .round)))
            .union(axon.strokedPath(StrokeStyle(lineWidth: 0.13, lineCap: .round, lineJoin: .round)))
    }()

    /// A muscle: a spindle-shaped belly between two tendons
    static let muscle: Path = {
        var belly = Path()
        belly.move(to: CGPoint(x: 0, y: -0.78))
        belly.addCurve(to: CGPoint(x: 0.52, y: 0.0), control1: CGPoint(x: 0.3, y: -0.62), control2: CGPoint(x: 0.58, y: -0.32))
        belly.addCurve(to: CGPoint(x: 0, y: 0.78), control1: CGPoint(x: 0.48, y: 0.34), control2: CGPoint(x: 0.28, y: 0.62))
        belly.addCurve(to: CGPoint(x: -0.52, y: 0.0), control1: CGPoint(x: -0.28, y: 0.62), control2: CGPoint(x: -0.48, y: 0.34))
        belly.addCurve(to: CGPoint(x: 0, y: -0.78), control1: CGPoint(x: -0.58, y: -0.32), control2: CGPoint(x: -0.3, y: -0.62))
        belly.closeSubpath()
        var tendons = Path()
        tendons.move(to: CGPoint(x: 0, y: -0.7)); tendons.addLine(to: CGPoint(x: 0, y: -0.98))
        tendons.move(to: CGPoint(x: 0, y: 0.7)); tendons.addLine(to: CGPoint(x: 0, y: 0.98))
        return belly.union(tendons.strokedPath(StrokeStyle(lineWidth: 0.14, lineCap: .round)))
    }()

    /// Striations drawn on the muscle
    static let fibres: Path = {
        var p = Path()
        for x in stride(from: -0.36, through: 0.36, by: 0.12) {
            p.move(to: CGPoint(x: x * 0.3, y: -0.6))
            p.addQuadCurve(to: CGPoint(x: x * 0.3, y: 0.6), control: CGPoint(x: x * 1.6, y: 0))
        }
        return p
    }()

    /// An apple with its stem and leaf
    static let apple: Path = {
        var a = Path()
        a.move(to: CGPoint(x: 0, y: -0.42))
        a.addCurve(to: CGPoint(x: 0.82, y: 0.0), control1: CGPoint(x: 0.3, y: -0.7), control2: CGPoint(x: 0.86, y: -0.5))
        a.addCurve(to: CGPoint(x: 0.12, y: 0.88), control1: CGPoint(x: 0.8, y: 0.5), control2: CGPoint(x: 0.42, y: 0.92))
        a.addQuadCurve(to: CGPoint(x: -0.12, y: 0.88), control: CGPoint(x: 0, y: 0.8))
        a.addCurve(to: CGPoint(x: -0.82, y: 0.0), control1: CGPoint(x: -0.42, y: 0.92), control2: CGPoint(x: -0.8, y: 0.5))
        a.addCurve(to: CGPoint(x: 0, y: -0.42), control1: CGPoint(x: -0.86, y: -0.5), control2: CGPoint(x: -0.3, y: -0.7))
        a.closeSubpath()
        var stem = Path()
        stem.move(to: CGPoint(x: 0, y: -0.4)); stem.addQuadCurve(to: CGPoint(x: 0.08, y: -0.82), control: CGPoint(x: 0.02, y: -0.62))
        var leaf = Path()
        leaf.move(to: CGPoint(x: 0.08, y: -0.7))
        leaf.addQuadCurve(to: CGPoint(x: 0.56, y: -0.86), control: CGPoint(x: 0.3, y: -1.0))
        leaf.addQuadCurve(to: CGPoint(x: 0.08, y: -0.7), control: CGPoint(x: 0.36, y: -0.62))
        leaf.closeSubpath()
        return a.union(stem.strokedPath(StrokeStyle(lineWidth: 0.09, lineCap: .round))).union(leaf)
    }()

    /// A bolt of lightning
    static let bolt: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 0.18, y: -0.98))
        p.addLine(to: CGPoint(x: -0.52, y: 0.12))
        p.addLine(to: CGPoint(x: -0.04, y: 0.12))
        p.addLine(to: CGPoint(x: -0.2, y: 0.98))
        p.addLine(to: CGPoint(x: 0.56, y: -0.18))
        p.addLine(to: CGPoint(x: 0.06, y: -0.18))
        p.closeSubpath()
        return p.strokedPath(StrokeStyle(lineWidth: 0.08, lineJoin: .round)).union(p)
    }()

    /// The distiller's flask (the nectar of the day)
    static let flask: Path = {
        let ball = Path(ellipseIn: CGRect(x: -0.78, y: -0.5, width: 1.56, height: 1.48))
        let neck = Path(roundedRect: CGRect(x: -0.17, y: -0.98, width: 0.34, height: 0.62), cornerRadius: 0.06)
        return ball.union(neck)
    }()

    /// The glass capsule of the home screen
    static let capsule = Path(roundedRect: CGRect(x: -1, y: -0.34, width: 2, height: 0.68), cornerRadius: 0.34)
}
