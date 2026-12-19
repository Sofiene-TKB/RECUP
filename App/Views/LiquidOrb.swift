import SwiftUI

private func lmix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }
private func lcol(_ v: SIMD3<Double>, _ a: Double = 1) -> Color { Color(red: v.x / 255, green: v.y / 255, blue: v.z / 255).opacity(a) }
private let lWhite = SIMD3<Double>(255, 255, 255)
private let lBlack = SIMD3<Double>(0, 0, 0)

/// A nectar held in a glass sphere: it stays level with the world when you tilt the phone,
/// sloshes, and each heartbeat sends a ripple across its surface.
final class NectarOrb {
    let n = 56
    var hgt: [Double]
    var vel: [Double]
    private var acc: [Double]
    var ang = 0.0, angV = 0.0
    var lastPulse = 0.0
    var last: Double?
    var specks: [(x: Double, y: Double, p: Double)] = []

    init() {
        hgt = Array(repeating: 0, count: n)
        vel = Array(repeating: 0, count: n)
        acc = Array(repeating: 0, count: n)
        var r = IrisRandom(s: 51)
        for _ in 0..<26 { specks.append((x: r.next() * 2 - 1, y: r.next(), p: r.next() * 6)) }
    }

    func step(_ now: Double, tilt: Double, pulse: Double) {
        let dt = min(0.05, max(0.001, now - (last ?? now - 1.0 / 60)))
        last = now
        // the surface follows gravity, with a little lag and overshoot: that is what makes it read as liquid
        let target = -tilt
        let aa = (target - ang) * 38 - angV * 6.5
        angV += aa * dt
        ang += angV * dt
        for i in 0..<n {
            let x = Double(i) / Double(n - 1) * 2 - 1
            vel[i] += -aa * x * 0.05 * dt * 60
        }
        if pulse > 0.75 && lastPulse < 0.5 {
            for i in 0..<n {
                let x = Double(i) / Double(n - 1) * 2 - 1
                vel[i] -= 0.22 * exp(-x * x * 20)
            }
        }
        lastPulse = pulse
        let dxi = 2.0 / Double(n - 1)
        let c2 = pow(1.1 / dxi, 2)
        let subs = 6
        let sdt = dt / Double(subs)
        for _ in 0..<subs {
            for i in 0..<n {
                let l = hgt[max(0, i - 1)], r = hgt[min(n - 1, i + 1)]
                acc[i] = c2 * (l + r - 2 * hgt[i]) - 2.6 * vel[i] - 3 * hgt[i]
            }
            for i in 0..<n {
                vel[i] += acc[i] * sdt
                hgt[i] = max(-0.3, min(0.3, hgt[i] + vel[i] * sdt))
            }
        }
    }

    /// level 0…1; pal = deep, main, light, accent
    func draw(_ ctx: inout GraphicsContext, c: CGPoint, r: CGFloat, level: Double, pal: [SIMD3<Double>], now: Double, glow: Double) {
        let disk = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        // light the nectar gives off
        ctx.drawLayer { g in
            g.addFilter(.shadow(color: lcol(pal[1], 0.55 * glow), radius: r * 0.5))
            g.fill(disk, with: .color(lcol(lmix(pal[0], lBlack, 0.7))))
        }
        // dark glass behind
        ctx.fill(disk, with: .radialGradient(Gradient(colors: [lcol(lmix(pal[0], lBlack, 0.45)), lcol(lmix(pal[0], lBlack, 0.85))]),
                                             center: c, startRadius: 0, endRadius: r))
        let lv = max(0.08, min(0.94, level))
        let y0 = Double(r) - 2 * Double(r) * lv
        var surf: [CGPoint] = []
        for i in 0..<n {
            let x = (Double(i) / Double(n - 1) * 2 - 1) * Double(r) * 1.15
            surf.append(CGPoint(x: x, y: y0 + hgt[i] * Double(r)))
        }
        var body = Path()
        body.move(to: CGPoint(x: -r * 1.3, y: r * 1.3))
        body.addLine(to: CGPoint(x: -r * 1.3, y: surf[0].y))
        for i in 0..<(n - 1) {
            body.addQuadCurve(to: CGPoint(x: (surf[i].x + surf[i + 1].x) / 2, y: (surf[i].y + surf[i + 1].y) / 2), control: surf[i])
        }
        body.addLine(to: CGPoint(x: r * 1.3, y: surf[n - 1].y))
        body.addLine(to: CGPoint(x: r * 1.3, y: r * 1.3))
        body.closeSubpath()
        var top = Path()
        for (i, p) in surf.enumerated() { if i == 0 { top.move(to: p) } else { top.addLine(to: p) } }

        ctx.drawLayer { lq in
            lq.translateBy(x: c.x, y: c.y)
            lq.clip(to: Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)))
            lq.rotate(by: .radians(ang))
            // body of the liquid: bright where the light passes through, deep where it is thick
            lq.fill(body, with: .radialGradient(Gradient(colors: [lcol(lmix(pal[2], lWhite, 0.35)), lcol(pal[1]), lcol(lmix(pal[0], lBlack, 0.3))]),
                                                center: CGPoint(x: 0, y: r * 0.35), startRadius: 0, endRadius: r * 1.25))
            lq.fill(body, with: .linearGradient(Gradient(colors: [.white.opacity(0.28), .white.opacity(0)]),
                                                startPoint: CGPoint(x: 0, y: y0 - 2), endPoint: CGPoint(x: 0, y: y0 + Double(r) * 0.35)))
            // caustic: the light gathering at the bottom
            var cs = lq
            cs.blendMode = .plusLighter
            let wob = sin(now * 1.3) * 0.08
            cs.fill(Path(ellipseIn: CGRect(x: -r * (0.45 + wob), y: r * 0.5, width: r * (0.9 + wob * 2), height: r * 0.3)),
                    with: .radialGradient(Gradient(colors: [lcol(lmix(pal[3], lWhite, 0.5), 0.45), lcol(pal[3], 0)]),
                                          center: CGPoint(x: 0, y: r * 0.65), startRadius: 0, endRadius: r * 0.5))
            // gold dust suspended in it
            for s in specks {
                let px = s.x * Double(r) * 0.85
                let py = y0 + 6 + s.y * (Double(r) - y0 - 8)
                guard py > y0 + 4 else { continue }
                let tw = 0.3 + 0.7 * pow(0.5 + 0.5 * sin(now * 1.7 + s.p), 4)
                let sz = (0.6 + 0.9 * tw) * Double(r) / 60
                cs.fill(Path(ellipseIn: CGRect(x: px - sz, y: py - sz, width: sz * 2, height: sz * 2)),
                        with: .color(Color(red: 1, green: 0.86, blue: 0.56).opacity(tw)))
            }
            // the surface: a line of light and its soft reflection
            lq.stroke(top, with: .color(.white.opacity(0.95)), lineWidth: max(1.2, r / 40))
            var below = top
            below = below.applying(CGAffineTransform(translationX: 0, y: r / 14))
            lq.stroke(below, with: .color(.white.opacity(0.22)), lineWidth: r / 10)
        }
        // the glass: a bright crescent, a hard spark of light, a rim lit from behind
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.68, y: c.y - r * 0.78, width: r * 0.62, height: r * 0.24)), with: .color(.white.opacity(0.32)))
        ctx.fill(Path(ellipseIn: CGRect(x: c.x + r * 0.38, y: c.y - r * 0.58, width: r * 0.09, height: r * 0.09)), with: .color(.white.opacity(0.9)))
        ctx.stroke(disk, with: .linearGradient(Gradient(colors: [.white.opacity(0.85), .white.opacity(0.05), lcol(lmix(pal[2], lWhite, 0.3), 0.6)]),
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
