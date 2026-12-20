import SwiftUI

private func lmix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }
private func lcol(_ v: SIMD3<Double>, _ a: Double = 1) -> Color { Color(red: v.x / 255, green: v.y / 255, blue: v.z / 255).opacity(a) }
private let lWhite = SIMD3<Double>(255, 255, 255)
private let lBlack = SIMD3<Double>(0, 0, 0)

/// Signed distance to the walls of a vessel, sampled once on a grid (positive inside)
final class VesselField {
    static let lo = -1.25, span = 2.5
    let g = 84
    var d: [Double]
    var gx: [Double], gy: [Double]
    let area: Double
    var lattice: [(Double, Double)] = []
    private static var cache: [String: VesselField] = [:]

    static func get(_ key: String, _ unit: Path) -> VesselField {
        if let f = cache[key] { return f }
        let f = VesselField(unit)
        cache[key] = f
        return f
    }

    private init(_ unit: Path) {
        let n = g, cell = VesselField.span / Double(n)
        var inside = [Bool](repeating: false, count: n * n)
        var count = 0
        for j in 0..<n {
            for i in 0..<n {
                let p = CGPoint(x: VesselField.lo + (Double(i) + 0.5) * cell, y: VesselField.lo + (Double(j) + 0.5) * cell)
                if unit.contains(p) { inside[j * n + i] = true; count += 1 }
            }
        }
        area = Double(count) * cell * cell
        var border: [(Int, Int)] = []
        for j in 0..<n {
            for i in 0..<n {
                let v = inside[j * n + i]
                var edge = false
                for (di, dj) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let ii = i + di, jj = j + dj
                    let o = (ii < 0 || jj < 0 || ii >= n || jj >= n) ? false : inside[jj * n + ii]
                    if o != v { edge = true; break }
                }
                if edge { border.append((i, j)) }
            }
        }
        d = [Double](repeating: -1, count: n * n)
        for j in 0..<n {
            for i in 0..<n {
                var best = Double.greatestFiniteMagnitude
                for (bi, bj) in border {
                    let dx = Double(bi - i), dy = Double(bj - j)
                    let q = dx * dx + dy * dy
                    if q < best { best = q }
                }
                let dist = (best.squareRoot() + 0.5) * cell
                d[j * n + i] = inside[j * n + i] ? dist : -dist
            }
        }
        gx = [Double](repeating: 0, count: n * n)
        gy = [Double](repeating: 0, count: n * n)
        for j in 0..<n {
            for i in 0..<n {
                let x0 = d[j * n + max(0, i - 1)], x1 = d[j * n + min(n - 1, i + 1)]
                let y0 = d[max(0, j - 1) * n + i], y1 = d[min(n - 1, j + 1) * n + i]
                let ax = x1 - x0, ay = y1 - y0
                let l = max(1e-9, (ax * ax + ay * ay).squareRoot())
                gx[j * n + i] = ax / l; gy[j * n + i] = ay / l
            }
        }
    }

    /// distance and direction towards the inside, at a point of the vessel (bilinear)
    @inline(__always) func sample(_ x: Double, _ y: Double) -> (Double, Double, Double) {
        let n = g
        let fx = (x - VesselField.lo) / VesselField.span * Double(n) - 0.5
        let fy = (y - VesselField.lo) / VesselField.span * Double(n) - 0.5
        let i0 = max(0, min(n - 2, Int(fx.rounded(.down)))), j0 = max(0, min(n - 2, Int(fy.rounded(.down))))
        let tx = max(0, min(1, fx - Double(i0))), ty = max(0, min(1, fy - Double(j0)))
        func lerp(_ a: [Double]) -> Double {
            let a00 = a[j0 * n + i0], a10 = a[j0 * n + i0 + 1], a01 = a[(j0 + 1) * n + i0], a11 = a[(j0 + 1) * n + i0 + 1]
            return (a00 * (1 - tx) + a10 * tx) * (1 - ty) + (a01 * (1 - tx) + a11 * tx) * ty
        }
        var dist = lerp(d)
        // outside the grid: far outside, pointing back to the middle
        if x < VesselField.lo || y < VesselField.lo || x > VesselField.lo + VesselField.span || y > VesselField.lo + VesselField.span {
            dist = -1; let l = max(1e-9, (x * x + y * y).squareRoot()); return (dist, -x / l, -y / l)
        }
        let ax = lerp(gx), ay = lerp(gy)
        let l = max(1e-9, (ax * ax + ay * ay).squareRoot())
        return (dist, ax / l, ay / l)
    }
}

/// A nectar held in a glass vessel, simulated as a real liquid: a few hundred droplets that press on each other,
/// pour towards gravity whatever you do with the phone, slosh, climb the walls, splash when you shake it.
final class NectarOrb {
    static let full = 240.0
    private let quota: Double
    private var capCount = 240
    private var sAngle: Double?
    private var sPlane = 1.0
    init(capacity: Double = 260) { quota = capacity }
    private var px: [Double] = [], py: [Double] = []
    private var vx: [Double] = [], vy: [Double] = []
    private var key = ""
    private var field: VesselField?
    private var s = 0.1, h = 0.22
    private var lastT: Double?
    private var pulse = 0.0, lastPulse = 0.0
    private var seeds: [Double] = []
    // neighbour pairs, rebuilt every sub-step
    private var pi: [Int] = [], pj: [Int] = []
    private var rho: [Double] = [], rhoN: [Double] = []

    func step(_ now: Double, tilt: Double, pulse: Double) { self.pulse = pulse }

    /// gravity in screen space, smoothed so the sensor's small trembles don't stir the liquid
    private func gravity() -> (Double, Double) {
        let a = sAngle ?? MotionHub.shared.angle
        let m = 9.0 * max(0.3, sPlane)
        return (sin(a) * m, cos(a) * m)
    }

    private func smoothGravity(_ dt: Double) {
        let hub = MotionHub.shared
        guard let a = sAngle else { sAngle = hub.angle; sPlane = hub.inPlane; return }
        let k = min(1, dt * 7)
        var d = hub.angle - a
        if abs(d) < 0.02 { d = 0 }            // dead zone: a phone held still keeps the surface still
        sAngle = a + d * k
        sPlane += (hub.inPlane - sPlane) * k
    }

    private func setUp(_ key: String, _ unit: Path, count: Int) {
        let f = VesselField.get(key, unit)
        field = f; self.key = key
        s = (f.area / quota).squareRoot(); h = 2.2 * s
        let (gx, gy) = gravity()
        var pts: [(Double, Double)] = []
        var row = 0
        var y = VesselField.lo
        while y < VesselField.lo + VesselField.span {
            var x = VesselField.lo + (row % 2 == 1 ? s / 2 : 0)
            while x < VesselField.lo + VesselField.span {
                if f.sample(x, y).0 > s * 0.35 { pts.append((x, y)) }
                x += s
            }
            y += s * 0.87; row += 1
        }
        pts.sort { $0.0 * gx + $0.1 * gy > $1.0 * gx + $1.1 * gy }
        capCount = max(10, pts.count)
        let take = pts.prefix(Int((Double(count) / NectarOrb.full * Double(capCount)).rounded()))
        px = take.map { $0.0 }; py = take.map { $0.1 }
        vx = Array(repeating: 0, count: px.count); vy = vx
        seeds = (0..<px.count).map { _ in Double.random(in: 0..<6.28) }
    }

    private func adjust(_ target: Int) {
        guard let f = field else { return }
        let (gx, gy) = gravity()
        let gl = max(1e-6, (gx * gx + gy * gy).squareRoot())
        let ux = gx / gl, uy = gy / gl
        var k = 0
        while px.count < target && k < 8 {
            k += 1
            var hi = 0, best = Double.greatestFiniteMagnitude
            for i in px.indices { let p = px[i] * ux + py[i] * uy; if p < best { best = p; hi = i } }
            var nx = (px.first == nil ? 0 : px[hi]) - ux * s * 0.9 + Double.random(in: -0.5...0.5) * s
            var ny = (py.first == nil ? 0 : py[hi]) - uy * s * 0.9 + Double.random(in: -0.5...0.5) * s
            if f.sample(nx, ny).0 < s * 0.4, !px.isEmpty { let r = Int.random(in: 0..<px.count); nx = px[r] + Double.random(in: -0.3...0.3) * s; ny = py[r] + Double.random(in: -0.3...0.3) * s }
            px.append(nx); py.append(ny); vx.append(0); vy.append(0); seeds.append(Double.random(in: 0..<6.28))
        }
        k = 0
        while px.count > target && px.count > 4 && k < 8 {
            k += 1
            var hi = 0, best = Double.greatestFiniteMagnitude
            for i in px.indices { let p = px[i] * ux + py[i] * uy; if p < best { best = p; hi = i } }
            px.remove(at: hi); py.remove(at: hi); vx.remove(at: hi); vy.remove(at: hi); seeds.remove(at: hi)
        }
    }

    private func buildPairs() {
        pi.removeAll(keepingCapacity: true); pj.removeAll(keepingCapacity: true)
        let n = px.count
        let cs = h, lo = VesselField.lo - 0.3
        let cells = Int((VesselField.span + 0.6) / cs) + 1
        var head = [Int](repeating: -1, count: cells * cells)
        var next = [Int](repeating: -1, count: n)
        var cx = [Int](repeating: 0, count: n), cy = [Int](repeating: 0, count: n)
        for i in 0..<n {
            let a = max(0, min(cells - 1, Int((px[i] - lo) / cs))), b = max(0, min(cells - 1, Int((py[i] - lo) / cs)))
            cx[i] = a; cy[i] = b
            next[i] = head[b * cells + a]; head[b * cells + a] = i
        }
        let h2 = h * h
        for i in 0..<n {
            for db in -1...1 {
                let b = cy[i] + db
                if b < 0 || b >= cells { continue }
                for da in -1...1 {
                    let a = cx[i] + da
                    if a < 0 || a >= cells { continue }
                    var j = head[b * cells + a]
                    while j >= 0 {
                        if j > i {
                            let dx = px[j] - px[i], dy = py[j] - py[i]
                            if dx * dx + dy * dy < h2 { pi.append(i); pj.append(j) }
                        }
                        j = next[j]
                    }
                }
            }
        }
    }

    private func simulate(_ dt: Double, center: (Double, Double)) {
        guard let f = field, !px.isEmpty else { return }
        let n = px.count
        let (gx, gy) = gravity()
        let hub = MotionHub.shared
        let shaking = abs(hub.accX) + abs(hub.accY) > 0.08
        let shakeX = shaking ? -hub.accX * 9 : 0, shakeY = shaking ? -hub.accY * 9 : 0
        let damp = shaking ? 0.996 : 0.982
        let beat = pulse > 0.75 && lastPulse <= 0.75
        lastPulse = pulse
        for i in 0..<n {
            vx[i] = (vx[i] + (gx + shakeX) * dt) * damp; vy[i] = (vy[i] + (gy + shakeY) * dt) * damp
            if beat {
                let dx = px[i] - center.0, dy = py[i] - center.1
                let l = max(0.05, (dx * dx + dy * dy).squareRoot())
                vx[i] += dx / l * 0.55; vy[i] += dy / l * 0.55
            }
        }
        buildPairs()
        // viscosity: neighbours closing in on each other share their speed
        for k in pi.indices {
            let i = pi[k], j = pj[k]
            let dx = px[j] - px[i], dy = py[j] - py[i]
            let r = max(1e-9, (dx * dx + dy * dy).squareRoot())
            let q = 1 - r / h
            let ux = dx / r, uy = dy / r
            let u = (vx[i] - vx[j]) * ux + (vy[i] - vy[j]) * uy
            if u > 0 {
                let imp = dt * q * (6 * u + 0.8 * u * u)
                vx[i] -= imp * ux * 0.5; vy[i] -= imp * uy * 0.5
                vx[j] += imp * ux * 0.5; vy[j] += imp * uy * 0.5
            }
        }
        var ox = px, oy = py
        for i in 0..<n {
            let sp = (vx[i] * vx[i] + vy[i] * vy[i]).squareRoot()
            if sp > 7 { vx[i] *= 7 / sp; vy[i] *= 7 / sp }
            px[i] += vx[i] * dt; py[i] += vy[i] * dt
        }
        // double density relaxation: crowded droplets push apart, sparse ones pull together (surface tension)
        if rho.count != n { rho = [Double](repeating: 0, count: n); rhoN = rho }
        for i in 0..<n { rho[i] = 0; rhoN[i] = 0 }
        var qs = [Double](repeating: 0, count: pi.count)
        for k in pi.indices {
            let i = pi[k], j = pj[k]
            let dx = px[j] - px[i], dy = py[j] - py[i]
            let r = (dx * dx + dy * dy).squareRoot()
            let q = max(0, 1 - r / h)
            qs[k] = q
            let q2 = q * q, q3 = q2 * q
            rho[i] += q2; rho[j] += q2; rhoN[i] += q3; rhoN[j] += q3
        }
        let kk = 0.08, kn = 0.3, rest = 2.0
        for k in pi.indices {
            let q = qs[k]
            if q <= 0 { continue }
            let i = pi[k], j = pj[k]
            let dx = px[j] - px[i], dy = py[j] - py[i]
            let r = max(1e-9, (dx * dx + dy * dy).squareRoot())
            let P = kk * ((rho[i] + rho[j]) / 2 - rest), Pn = kn * (rhoN[i] + rhoN[j]) / 2
            let D = (P * q + Pn * q * q) * s * 0.5
            let mx = D * dx / r * 0.5, my = D * dy / r * 0.5
            px[i] -= mx; py[i] -= my; px[j] += mx; py[j] += my
        }
        // the glass
        let rad = s * 0.35
        for i in 0..<n {
            let (dd, nx, ny) = f.sample(px[i], py[i])
            if dd < rad {
                let push = rad - dd
                px[i] += nx * push; py[i] += ny * push
                // a little friction along the wall
                let tx = px[i] - ox[i], ty = py[i] - oy[i]
                let tn = tx * nx + ty * ny
                ox[i] += (tx - tn * nx) * 0.08; oy[i] += (ty - tn * ny) * 0.08
            }
            vx[i] = (px[i] - ox[i]) / dt; vy[i] = (py[i] - oy[i]) / dt
        }
        _ = ox; _ = oy
        ox.removeAll(); oy.removeAll()
    }

    /// The liquid as one smooth shape: a density field from the droplets, cut at a level (marching squares, filled cell by cell)
    private func surface(unit: Path, c: CGPoint, r: CGFloat) -> (fill: Path, edge: Path) {
        guard let f = field, !px.isEmpty else { return (Path(), Path()) }
        let ub = unit.boundingRect.insetBy(dx: -CGFloat(s), dy: -CGFloat(s))
        let cell = max(Double(ub.width), Double(ub.height)) / 56
        let nx = Int(Double(ub.width) / cell) + 2, ny = Int(Double(ub.height) / cell) + 2
        let x0 = Double(ub.minX), y0 = Double(ub.minY)
        var v = [Double](repeating: 0, count: nx * ny)
        let R = 1.9 * s, R2 = R * R
        let reach = Int(R / cell) + 1
        for i in px.indices {
            let gx = Int((px[i] - x0) / cell), gy = Int((py[i] - y0) / cell)
            for jy in max(0, gy - reach)...min(ny - 1, gy + reach) {
                let dy = y0 + Double(jy) * cell - py[i]
                for jx in max(0, gx - reach)...min(nx - 1, gx + reach) {
                    let dx = x0 + Double(jx) * cell - px[i]
                    let q = (dx * dx + dy * dy) / R2
                    if q < 1 { let w = 1 - q; v[jy * nx + jx] += w * w * w }
                }
            }
        }
        // close to the glass the liquid wets the wall: no gap between them
        for jy in 0..<ny {
            for jx in 0..<nx where v[jy * nx + jx] > 0.05 {
                let d = f.sample(x0 + Double(jx) * cell, y0 + Double(jy) * cell).0
                if d < 0.9 * s { v[jy * nx + jx] *= 1 + 1.2 * max(0, 1 - max(0, d) / (0.9 * s)) }
            }
        }
        let T = 0.9
        var path = Path()
        var edge = Path()
        func pt(_ gx: Double, _ gy: Double) -> CGPoint { CGPoint(x: c.x + CGFloat(x0 + gx * cell) * r, y: c.y + CGFloat(y0 + gy * cell) * r) }
        for jy in 0..<(ny - 1) {
            for jx in 0..<(nx - 1) {
                let corners: [(Double, Double, Double)] = [(Double(jx), Double(jy), v[jy * nx + jx]), (Double(jx + 1), Double(jy), v[jy * nx + jx + 1]),
                                                           (Double(jx + 1), Double(jy + 1), v[(jy + 1) * nx + jx + 1]), (Double(jx), Double(jy + 1), v[(jy + 1) * nx + jx])]
                var inside = 0
                for k in 0..<4 where corners[k].2 >= T { inside += 1 }
                if inside == 0 { continue }
                if inside == 4 { path.addRect(CGRect(origin: pt(Double(jx), Double(jy)), size: CGSize(width: CGFloat(cell) * r, height: CGFloat(cell) * r))); continue }
                var poly: [CGPoint] = []
                var cross: [CGPoint] = []
                for k in 0..<4 {
                    let a = corners[k], b = corners[(k + 1) % 4]
                    if a.2 >= T { poly.append(pt(a.0, a.1)) }
                    if (a.2 >= T) != (b.2 >= T) {
                        let t = (T - a.2) / (b.2 - a.2)
                        let q = pt(a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
                        poly.append(q); cross.append(q)
                    }
                }
                if poly.count >= 3 { path.addLines(poly); path.closeSubpath() }
                var k = 0
                while k + 1 < cross.count { edge.move(to: cross[k]); edge.addLine(to: cross[k + 1]); k += 2 }
            }
        }
        return (path, edge)
    }

    /// level 0…1; pal = deep, main, light, accent; shape = vessel outline in −1…1 (a sphere when nil); key = cache name of the shape
    func draw(_ ctx: inout GraphicsContext, c: CGPoint, r: CGFloat, level: Double, pal: [SIMD3<Double>], now: Double, glow: Double,
              shape: Path? = nil, key: String = "sphere", clearGlass: Bool = false) {
        let unit = shape ?? Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2))
        let local = unit.applying(CGAffineTransform(scaleX: r, y: r))
        let outline = local.applying(CGAffineTransform(translationX: c.x, y: c.y))
        let want = Int((NectarOrb.full * max(0.04, min(0.97, level))).rounded())
        if key != self.key || field == nil { setUp(key, unit, count: want) }
        // the level is a share of what the vessel really holds
        adjust(Int((Double(want) / NectarOrb.full * Double(capCount) * 0.97).rounded()))
        // physics, at a fixed small step whatever the frame rate
        let dt = min(0.05, max(0.0, now - (lastT ?? now - 1.0 / 60)))
        lastT = now
        smoothGravity(dt)
        let subs = max(1, min(4, Int((dt * 120).rounded())))
        var cxs = 0.0, cys = 0.0
        for i in px.indices { cxs += px[i]; cys += py[i] }
        let cen = px.isEmpty ? (0.0, 0.0) : (cxs / Double(px.count), cys / Double(px.count))
        for _ in 0..<subs { simulate(1.0 / 120, center: cen) }

        let (gx, gy) = gravity()
        let gl = max(1e-6, (gx * gx + gy * gy).squareRoot())
        let ux = gx / gl, uy = gy / gl
        var top = Double.greatestFiniteMagnitude, bottom = -Double.greatestFiniteMagnitude
        for i in px.indices { let p = px[i] * ux + py[i] * uy; top = min(top, p); bottom = max(bottom, p) }
        if px.isEmpty { top = 0; bottom = 1 }
        let pts = px.indices.map { CGPoint(x: c.x + CGFloat(px[$0]) * r, y: c.y + CGFloat(py[$0]) * r) }
        let surf = surface(unit: unit, c: c, r: r)
        let liquid = surf.fill
        // the empty glass
        if clearGlass {
            ctx.fill(outline, with: .linearGradient(Gradient(colors: [.white.opacity(0.55), .white.opacity(0.18), lcol(lmix(pal[2], lWhite, 0.5), 0.35)]),
                                                    startPoint: CGPoint(x: c.x, y: outline.boundingRect.minY), endPoint: CGPoint(x: c.x, y: outline.boundingRect.maxY)))
        } else {
            ctx.drawLayer { g in
                g.addFilter(.shadow(color: lcol(pal[1], 0.55 * glow), radius: r * 0.45))
                g.fill(outline, with: .color(lcol(lmix(pal[0], lBlack, 0.7))))
            }
            ctx.fill(outline, with: .radialGradient(Gradient(colors: [lcol(lmix(pal[0], lBlack, 0.45)), lcol(lmix(pal[0], lBlack, 0.88))]),
                                                    center: c, startRadius: 0, endRadius: r * 1.2))
        }
        // the liquid: one continuous body, smoothed from the droplets
        ctx.drawLayer { lq in
            lq.clip(to: outline)
            let lift = max(1.2, r / 50)
            lq.fill(liquid.applying(CGAffineTransform(translationX: -ux * lift, y: -uy * lift)), with: .color(.white.opacity(0.85)))
            let a = CGPoint(x: c.x + CGFloat(ux * top) * r, y: c.y + CGFloat(uy * top) * r)
            let b = CGPoint(x: c.x + CGFloat(ux * bottom) * r, y: c.y + CGFloat(uy * bottom) * r)
            lq.fill(liquid, with: .linearGradient(Gradient(stops: [
                .init(color: lcol(lmix(pal[2], lWhite, 0.4)), location: 0),
                .init(color: lcol(lmix(pal[2], pal[1], 0.45)), location: 0.1),
                .init(color: lcol(pal[1]), location: 0.45),
                .init(color: lcol(lmix(pal[0], lBlack, 0.25)), location: 1)]), startPoint: a, endPoint: b))
            var inner = lq
            inner.clip(to: liquid)
            // light caught deep inside, slowly moving
            let wob = sin(now * 1.3) * 0.1
            let cc = CGPoint(x: (a.x + b.x) / 2 + CGFloat(wob) * r * 0.4, y: (a.y + b.y) / 2)
            inner.blendMode = .plusLighter
            inner.fill(Path(ellipseIn: CGRect(x: cc.x - r * 0.55, y: cc.y - r * 0.2, width: r * 1.1, height: r * 0.4)),
                       with: .radialGradient(Gradient(colors: [lcol(lmix(pal[3], lWhite, 0.5), 0.35), lcol(pal[3], 0)]), center: cc, startRadius: 0, endRadius: r * 0.55))
            // a few golden flecks carried by the flow
            for i in stride(from: 0, to: pts.count, by: 14) {
                let p = pts[i]
                let tw = 0.2 + 0.8 * pow(0.5 + 0.5 * sin(now * 1.7 + seeds[i]), 6)
                let sz = (0.4 + 0.6 * tw) * max(0.7, r / 90)
                inner.fill(Path(ellipseIn: CGRect(x: p.x - sz, y: p.y - sz, width: sz * 2, height: sz * 2)),
                           with: .color(Color(red: 1, green: 0.9, blue: 0.66).opacity(0.7 * tw)))
            }
            // the surface itself catches the light
            inner.blendMode = .normal
            inner.stroke(surf.edge, with: .linearGradient(Gradient(colors: [.white.opacity(0.5), .white.opacity(0)]), startPoint: a,
                                                      endPoint: CGPoint(x: a.x + CGFloat(ux) * r * 0.25, y: a.y + CGFloat(uy) * r * 0.25)), lineWidth: max(1.5, r / 22))
        }
        if clearGlass { return }
        // the glass: a bright sheen clipped to the vessel, a hard spark of light, a rim lit from behind
        var hl = ctx
        hl.clip(to: outline)
        hl.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.8, y: c.y - r * 0.85, width: r * 0.7, height: r * 0.3)), with: .color(.white.opacity(0.22)))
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

    /// A quadriceps, front view: rectus femoris in the middle, vastus lateralis and vastus medialis (the teardrop) on each side,
    /// the quadriceps tendon, the kneecap and the patellar ligament, with the sartorius crossing over
    static let rectus: Path = {
        var p = Path()
        p.move(to: CGPoint(x: -0.06, y: -0.8))
        p.addCurve(to: CGPoint(x: 0.17, y: 0.02), control1: CGPoint(x: 0.08, y: -0.62), control2: CGPoint(x: 0.19, y: -0.32))
        p.addCurve(to: CGPoint(x: 0.05, y: 0.56), control1: CGPoint(x: 0.15, y: 0.28), control2: CGPoint(x: 0.09, y: 0.46))
        p.addLine(to: CGPoint(x: -0.09, y: 0.56))
        p.addCurve(to: CGPoint(x: -0.2, y: 0.02), control1: CGPoint(x: -0.14, y: 0.46), control2: CGPoint(x: -0.21, y: 0.28))
        p.addCurve(to: CGPoint(x: -0.06, y: -0.8), control1: CGPoint(x: -0.2, y: -0.32), control2: CGPoint(x: -0.14, y: -0.62))
        p.closeSubpath()
        return p
    }()
    static let lateralis: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 0.16, y: -0.88))
        p.addCurve(to: CGPoint(x: 0.57, y: -0.24), control1: CGPoint(x: 0.42, y: -0.82), control2: CGPoint(x: 0.6, y: -0.56))
        p.addCurve(to: CGPoint(x: 0.4, y: 0.42), control1: CGPoint(x: 0.56, y: 0.06), control2: CGPoint(x: 0.5, y: 0.28))
        p.addCurve(to: CGPoint(x: 0.12, y: 0.66), control1: CGPoint(x: 0.3, y: 0.55), control2: CGPoint(x: 0.2, y: 0.64))
        p.addLine(to: CGPoint(x: 0.1, y: 0.5))
        p.addCurve(to: CGPoint(x: 0.15, y: -0.5), control1: CGPoint(x: 0.18, y: 0.1), control2: CGPoint(x: 0.19, y: -0.24))
        p.addCurve(to: CGPoint(x: 0.16, y: -0.88), control1: CGPoint(x: 0.1, y: -0.66), control2: CGPoint(x: 0.1, y: -0.8))
        p.closeSubpath()
        return p
    }()
    static let medialis: Path = {
        var p = Path()
        p.move(to: CGPoint(x: -0.17, y: -0.3))
        p.addCurve(to: CGPoint(x: -0.5, y: 0.38), control1: CGPoint(x: -0.36, y: -0.08), control2: CGPoint(x: -0.53, y: 0.16))
        p.addCurve(to: CGPoint(x: -0.12, y: 0.69), control1: CGPoint(x: -0.47, y: 0.6), control2: CGPoint(x: -0.28, y: 0.71))
        p.addLine(to: CGPoint(x: -0.07, y: 0.5))
        p.addCurve(to: CGPoint(x: -0.17, y: -0.3), control1: CGPoint(x: -0.16, y: 0.24), control2: CGPoint(x: -0.21, y: 0.0))
        p.closeSubpath()
        return p
    }()
    static let sartorius: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 0.12, y: -0.97))
        p.addCurve(to: CGPoint(x: -0.47, y: 0.64), control1: CGPoint(x: -0.12, y: -0.6), control2: CGPoint(x: -0.42, y: -0.1))
        return p.strokedPath(StrokeStyle(lineWidth: 0.075, lineCap: .round))
    }()
    static let muscle: Path = {
        var tendon = Path()
        tendon.addRoundedRect(in: CGRect(x: -0.12, y: 0.48, width: 0.25, height: 0.22), cornerSize: CGSize(width: 0.06, height: 0.06))
        let patella = Path(ellipseIn: CGRect(x: -0.14, y: 0.6, width: 0.28, height: 0.25))
        var lig = Path()
        lig.move(to: CGPoint(x: 0, y: 0.8)); lig.addLine(to: CGPoint(x: 0.02, y: 0.98))
        var top = Path()
        top.move(to: CGPoint(x: -0.06, y: -0.78)); top.addLine(to: CGPoint(x: -0.05, y: -0.98))
        return rectus.union(lateralis).union(medialis).union(sartorius).union(tendon).union(patella)
            .union(lig.strokedPath(StrokeStyle(lineWidth: 0.13, lineCap: .round)))
            .union(top.strokedPath(StrokeStyle(lineWidth: 0.08, lineCap: .round)))
    }()

    /// The lines that make the quadriceps read: borders between the heads, feathered fibres, the kneecap
    static let fibres: Path = {
        var p = Path()
        p.addPath(rectus); p.addPath(lateralis); p.addPath(medialis)
        p.addPath(Path(ellipseIn: CGRect(x: -0.14, y: 0.6, width: 0.28, height: 0.25)))
        // rectus femoris: bipennate, fibres in chevrons on a central tendon
        var y = -0.6
        while y < 0.48 {
            let w = 0.15 * sin(.pi * (y + 0.8) / 1.36)
            p.move(to: CGPoint(x: -0.02 - w, y: y + 0.07)); p.addLine(to: CGPoint(x: -0.02, y: y)); p.addLine(to: CGPoint(x: -0.02 + w, y: y + 0.07))
            y += 0.065
        }
        p.move(to: CGPoint(x: -0.02, y: -0.72)); p.addLine(to: CGPoint(x: -0.02, y: 0.5))
        // vastus lateralis: long oblique fibres running down and in
        y = -0.7
        while y < 0.34 {
            p.move(to: CGPoint(x: 0.5 - 0.12 * abs(y + 0.2), y: y)); p.addQuadCurve(to: CGPoint(x: 0.17, y: y + 0.2), control: CGPoint(x: 0.33, y: y + 0.13))
            y += 0.075
        }
        // vastus medialis: short fibres sweeping to the kneecap
        y = 0.0
        while y < 0.6 {
            p.move(to: CGPoint(x: -0.44 + 0.2 * max(0, y - 0.4), y: y + 0.02)); p.addQuadCurve(to: CGPoint(x: -0.1, y: y + 0.12), control: CGPoint(x: -0.28, y: y + 0.12))
            y += 0.06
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
