import SwiftUI

private func dmix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }
private func dcol(_ v: SIMD3<Double>, _ a: Double = 1) -> Color { Color(red: v.x / 255, green: v.y / 255, blue: v.z / 255).opacity(a) }

// MARK: - The distillery: a copper still, its condenser, the receiving flask, and the seven nectars in their own vessels

final class DistillModel {
    var orbs: [ThemeKind: NectarOrb] = [:]
    let mixOrb = NectarOrb(capacity: 280)
    var base: [ThemeKind: Double] = [:]
    var values: [ThemeKind: String] = [:]
    var selected: [ThemeKind] = []
    var mixLevel = 0.4
    var mixFrom = 0.4
    var mixTo = 0.4
    var mixPal: [SIMD3<Double>] = IrisThemes.nectar.pal
    var mixPalFrom: [SIMD3<Double>] = IrisThemes.nectar.pal
    var mixPalTo: [SIMD3<Double>] = IrisThemes.nectar.pal
    var start: Double?          // time the distillation began
    var running: [ThemeKind] = []
    var lift: [ThemeKind: Double] = [:]
    let hammer: [(Double, Double, Double)] = (0..<90).map { _ in (Double.random(in: -1...1), Double.random(in: -1...1), Double.random(in: 0.3...1)) }
    static let duration = 4.2

    init() { for k in DistilleryScene.order { orbs[k] = NectarOrb(capacity: 130) } }
}

enum DistilleryScene { static let order: [ThemeKind] = IrisThemes.all.map { $0.kind } }

struct DistillLayout {
    let w: CGFloat, h: CGFloat, k: CGFloat
    let pot: CGPoint, potR: CGFloat
    let cond: CGRect
    let recv: CGPoint, recvR: CGFloat
    let flaskR: CGFloat
    let flasks: [CGPoint]
    let table: CGRect

    init(_ size: CGSize, lean: CGPoint) {
        w = size.width; h = size.height
        k = min(w / 390, h / 844)
        let far = CGPoint(x: lean.x * 6 * k, y: lean.y * 4 * k), near = CGPoint(x: lean.x * 16 * k, y: lean.y * 10 * k)
        pot = CGPoint(x: w * 0.33 + far.x, y: h * 0.31 + far.y); potR = 74 * k
        cond = CGRect(x: w * 0.7 - 22 * k + far.x, y: h * 0.2 + far.y, width: 44 * k, height: h * 0.15)
        recv = CGPoint(x: w * 0.62 + far.x * 1.5, y: h * 0.505 + far.y * 1.5); recvR = 66 * k
        flaskR = 31 * k
        let cx = size.width / 2 + near.x, cy = size.height * 0.6 + near.y
        let ww = size.width, hh = size.height
        flasks = (0..<7).map { i in
            let a = (162.0 - Double(i) * 24.0) * .pi / 180
            return CGPoint(x: cx + CGFloat(cos(a)) * ww * 0.41, y: cy + CGFloat(sin(a)) * hh * 0.19)
        }
        table = CGRect(x: -w * 0.16 + near.x, y: h * 0.4 + near.y, width: w * 1.32, height: h * 0.56)
    }

    /// the swan neck: from the top of the helmet, up and over, into the condenser, then down into the receiving flask
    var neck: Path {
        var p = Path()
        let top = CGPoint(x: pot.x, y: pot.y - potR * 1.42)
        p.move(to: top)
        p.addCurve(to: CGPoint(x: cond.midX, y: cond.minY - 6 * k), control1: CGPoint(x: pot.x + 10 * k, y: top.y - 70 * k), control2: CGPoint(x: cond.midX, y: cond.minY - 60 * k))
        p.addLine(to: CGPoint(x: cond.midX, y: cond.maxY + 6 * k))
        p.addCurve(to: CGPoint(x: recv.x + 6 * k, y: recv.y - recvR * 1.02), control1: CGPoint(x: cond.midX, y: cond.maxY + 30 * k), control2: CGPoint(x: recv.x + 6 * k, y: recv.y - recvR * 1.3))
        return p
    }
}

/// The receiving flask: a round belly and a long neck
private let receiverShape: Path = {
    let belly = Path(ellipseIn: CGRect(x: -0.86, y: -0.62, width: 1.72, height: 1.62))
    let neck = Path(roundedRect: CGRect(x: -0.17, y: -1.0, width: 0.34, height: 0.6), cornerRadius: 0.08)
    return belly.union(neck)
}()

private func copperGradient(_ rect: CGRect, bright: Double = 1) -> GraphicsContext.Shading {
    .linearGradient(Gradient(stops: [
        .init(color: Color(red: 0.32 * bright, green: 0.13 * bright, blue: 0.07 * bright), location: 0),
        .init(color: Color(red: 0.95, green: 0.62, blue: 0.4).opacity(bright), location: 0.22),
        .init(color: Color(red: 1, green: 0.86, blue: 0.7), location: 0.3),
        .init(color: Color(red: 0.74 * bright, green: 0.37 * bright, blue: 0.2 * bright), location: 0.5),
        .init(color: Color(red: 0.45, green: 0.2, blue: 0.1), location: 0.8),
        .init(color: Color(red: 0.24, green: 0.09, blue: 0.05), location: 1)]),
        startPoint: CGPoint(x: rect.minX, y: rect.minY), endPoint: CGPoint(x: rect.maxX, y: rect.maxY))
}

private let goldShade = Gradient(stops: [.init(color: Color(red: 0.55, green: 0.4, blue: 0.2), location: 0), .init(color: Color(red: 1, green: 0.93, blue: 0.75), location: 0.35),
                                         .init(color: Color(red: 0.84, green: 0.66, blue: 0.38), location: 0.6), .init(color: Color(red: 0.5, green: 0.36, blue: 0.18), location: 1)])

struct DistilleryCanvas: View {
    let model: DistillModel
    let onTap: (ThemeKind) -> Void

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { tl in
                Canvas { ctx, size in
                    let now = tl.date.timeIntervalSinceReferenceDate
                    let hub = MotionHub.shared
                    let L = DistillLayout(size, lean: CGPoint(x: hub.leanX, y: hub.leanY))
                    draw(&ctx, L, now)
                }
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { v in
                let hub = MotionHub.shared
                let L = DistillLayout(geo.size, lean: CGPoint(x: hub.leanX, y: hub.leanY))
                for (i, p) in L.flasks.enumerated() where hypot(v.location.x - p.x, v.location.y - p.y) < L.flaskR * 1.5 {
                    onTap(DistilleryScene.order[i]); return
                }
            })
        }
    }

    private func phase(_ now: Double) -> Double? {
        guard let s = model.start else { return nil }
        let t = (now - s) / DistillModel.duration
        return t <= 1 ? t : nil
    }

    private func draw(_ ctx: inout GraphicsContext, _ L: DistillLayout, _ now: Double) {
        let k = L.k
        let t = phase(now)
        // progress of each stage: nectars rise into the still, vapour runs through the neck, the receiver fills
        let s1 = t.map { min(1, $0 / 0.32) } ?? 0
        let s2 = t.map { max(0, min(1, ($0 - 0.28) / 0.36)) } ?? 0
        let s3 = t.map { max(0, min(1, ($0 - 0.58) / 0.42)) } ?? 0
        if t != nil {
            model.mixLevel = model.mixFrom + (model.mixTo - model.mixFrom) * s3
            model.mixPal = zip(model.mixPalFrom, model.mixPalTo).map { $0 + ($1 - $0) * s3 }
        }
        let heat = 0.45 + (t != nil ? 0.55 * sin(.pi * min(1, (t ?? 0) * 1.4)) : 0)

        // the black marble table, seen in perspective, with its gold edge and the warm light of the fire on it
        let table = Path(ellipseIn: L.table)
        ctx.fill(table, with: .linearGradient(Gradient(colors: [Color(white: 0.09), Color(white: 0.01)]), startPoint: CGPoint(x: 0, y: L.table.minY), endPoint: CGPoint(x: 0, y: L.table.maxY)))
        ctx.stroke(table, with: .linearGradient(goldShade, startPoint: CGPoint(x: L.table.minX, y: 0), endPoint: CGPoint(x: L.table.maxX, y: 0)), lineWidth: 1.4)
        var warm = ctx
        warm.blendMode = .plusLighter
        warm.fill(Path(ellipseIn: CGRect(x: L.pot.x - 150 * k, y: L.table.minY - 10 * k, width: 300 * k, height: 70 * k)),
                  with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.5, blue: 0.2).opacity(0.22 * heat), .clear]), center: CGPoint(x: L.pot.x, y: L.table.minY + 20 * k), startRadius: 0, endRadius: 150 * k))

        drawStill(&ctx, L, now, heat: heat)
        drawCondenser(&ctx, L, now)
        // vapour travelling through the neck
        if s2 > 0 && s2 < 1 {
            var g = ctx
            g.blendMode = .plusLighter
            let pal = model.mixPalTo
            for i in 0..<14 {
                let u = (s2 * 1.4 - Double(i) * 0.045)
                guard u > 0, u < 1 else { continue }
                let p = L.neck.trimmedPath(from: 0, to: CGFloat(u)).currentPoint ?? L.pot
                let r = (3 + 2 * sin(Double(i))) * k
                g.fill(Path(ellipseIn: CGRect(x: p.x - r * 2, y: p.y - r * 2, width: r * 4, height: r * 4)),
                       with: .radialGradient(Gradient(colors: [dcol(dmix(pal[1], SIMD3(255, 255, 255), 0.5), 0.9), dcol(pal[1], 0)]), center: p, startRadius: 0, endRadius: r * 2))
            }
        }
        // the receiving flask, where the blend collects
        var rg = ctx
        rg.addFilter(.shadow(color: dcol(model.mixPal[1], 0.5), radius: 26 * k))
        rg.fill(Path(ellipseIn: CGRect(x: L.recv.x - L.recvR, y: L.recv.y - L.recvR * 0.5, width: L.recvR * 2, height: L.recvR * 1.6)), with: .color(.black.opacity(0.01)))
        model.mixOrb.draw(&ctx, c: L.recv, r: L.recvR, level: model.mixLevel, pal: model.mixPal, now: now, glow: 0.8, shape: receiverShape, key: "distill-receiver")
        ctx.stroke(Path(ellipseIn: CGRect(x: L.recv.x - 0.2 * L.recvR, y: L.recv.y - 1.02 * L.recvR, width: 0.4 * L.recvR, height: 0.1 * L.recvR)),
                   with: .linearGradient(goldShade, startPoint: CGPoint(x: L.recv.x - L.recvR * 0.2, y: 0), endPoint: CGPoint(x: L.recv.x + L.recvR * 0.2, y: 0)), lineWidth: 3 * k)
        // drops falling into it
        if s3 > 0 && s3 < 1 {
            for i in 0..<3 {
                let u = (now * 1.8 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                let p = CGPoint(x: L.recv.x + 6 * k, y: L.recv.y - L.recvR * 1.0 + CGFloat(u) * L.recvR * 0.9)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 2.5 * k, y: p.y - 3.5 * k, width: 5 * k, height: 7 * k)), with: .color(dcol(dmix(model.mixPalTo[1], SIMD3(255, 255, 255), 0.3))))
            }
        }
        drawSteam(&ctx, CGPoint(x: L.recv.x, y: L.recv.y - L.recvR * 1.05), now, k, strength: 0.4 + s3)

        // the seven nectars, each in its own vessel
        for (i, kind) in DistilleryScene.order.enumerated() {
            let th = IrisThemes.theme(kind)
            let sel = model.selected.contains(kind)
            let target = sel ? 1.0 : 0.0
            let cur = model.lift[kind] ?? 0
            let lf = cur + (target - cur) * 0.18
            model.lift[kind] = lf
            let p = CGPoint(x: L.flasks[i].x, y: L.flasks[i].y - CGFloat(lf) * 10 * k)
            let running = model.running.contains(kind)
            let drain = running ? (s1 < 1 ? s1 * 0.55 : 0.55 * (1 - s3)) : 0
            let level = max(0.06, (model.base[kind] ?? 0.3) * (1 - drain))
            // a soft pool of light on the table
            var pool = ctx
            pool.blendMode = .plusLighter
            pool.fill(Path(ellipseIn: CGRect(x: L.flasks[i].x - L.flaskR * 1.3, y: L.flasks[i].y + L.flaskR * 0.75, width: L.flaskR * 2.6, height: L.flaskR * 0.5)),
                      with: .radialGradient(Gradient(colors: [dcol(th.pal[1], 0.35 + 0.4 * lf), .clear]), center: CGPoint(x: L.flasks[i].x, y: L.flasks[i].y + L.flaskR), startRadius: 0, endRadius: L.flaskR * 1.3))
            if lf > 0.05 {
                var halo = ctx
                halo.blendMode = .plusLighter
                halo.fill(Path(ellipseIn: CGRect(x: p.x - L.flaskR * 1.7, y: p.y - L.flaskR * 1.7, width: L.flaskR * 3.4, height: L.flaskR * 3.4)),
                          with: .radialGradient(Gradient(colors: [dcol(th.pal[1], 0.4 * lf), .clear]), center: p, startRadius: L.flaskR * 0.6, endRadius: L.flaskR * 1.7))
            }
            model.orbs[kind]?.draw(&ctx, c: p, r: L.flaskR, level: level, pal: th.pal, now: now, glow: 0.5 + 0.5 * lf, shape: NectarVessel.shape(kind), key: NectarVessel.key(kind))
            ctx.draw(Text(th.name.uppercased()).font(.system(size: 8.5 * k, weight: .semibold)).kerning(1.6).foregroundColor(dcol(dmix(th.pal[1], SIMD3(255, 255, 255), sel ? 0.7 : 0.45), sel ? 1 : 0.8)),
                     at: CGPoint(x: p.x, y: L.flasks[i].y + L.flaskR * 1.28))
            ctx.draw(Text(model.values[kind] ?? "—").font(.system(size: 11 * k, weight: .light, design: .serif)).foregroundColor(.white.opacity(0.85)),
                     at: CGPoint(x: p.x, y: L.flasks[i].y + L.flaskR * 1.28 + 13 * k))
            // nectar flying up into the still
            if running && s1 > 0 && s1 < 1 {
                var g = ctx
                g.blendMode = .plusLighter
                let mouth = CGPoint(x: L.pot.x, y: L.pot.y - L.potR * 0.9)
                for j in 0..<6 {
                    let u = s1 * 1.3 - Double(j) * 0.06
                    guard u > 0, u < 1 else { continue }
                    let ctrl = CGPoint(x: (p.x + mouth.x) / 2, y: min(p.y, mouth.y) - 120 * k)
                    let a = 1 - u, b = u
                    let q = CGPoint(x: a * a * p.x + 2 * a * b * ctrl.x + b * b * mouth.x, y: a * a * p.y + 2 * a * b * ctrl.y + b * b * mouth.y)
                    let r = (4 - Double(j) * 0.4) * k
                    g.fill(Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2)), with: .color(dcol(dmix(th.pal[1], SIMD3(255, 255, 255), 0.3))))
                    g.fill(Path(ellipseIn: CGRect(x: q.x - r * 3, y: q.y - r * 3, width: r * 6, height: r * 6)),
                           with: .radialGradient(Gradient(colors: [dcol(th.pal[1], 0.5), .clear]), center: q, startRadius: 0, endRadius: r * 3))
                }
            }
        }
    }

    private func drawStill(_ ctx: inout GraphicsContext, _ L: DistillLayout, _ now: Double, heat: Double) {
        let k = L.k, c = L.pot, R = L.potR
        // the fire: a gold brazier and living flames
        let bz = CGRect(x: c.x - R * 0.62, y: c.y + R * 0.98, width: R * 1.24, height: R * 0.26)
        var glow = ctx
        glow.blendMode = .plusLighter
        glow.fill(Path(ellipseIn: CGRect(x: c.x - R * 1.6, y: c.y + R * 0.2, width: R * 3.2, height: R * 1.8)),
                  with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.45, blue: 0.12).opacity(0.35 * heat), .clear]), center: CGPoint(x: c.x, y: c.y + R * 1.05), startRadius: 0, endRadius: R * 1.6))
        for i in 0..<9 {
            let x = c.x + (CGFloat(i) - 4) * R * 0.12
            let fl = 0.6 + 0.4 * sin(now * (9 + Double(i)) + Double(i) * 2.1)
            let hgt = R * CGFloat(0.28 + 0.22 * fl * heat)
            var f = Path()
            f.move(to: CGPoint(x: x - R * 0.07, y: bz.minY + 2 * k))
            f.addQuadCurve(to: CGPoint(x: x + CGFloat(sin(now * 5 + Double(i))) * 3 * k, y: bz.minY - hgt), control: CGPoint(x: x - R * 0.08, y: bz.minY - hgt * 0.5))
            f.addQuadCurve(to: CGPoint(x: x + R * 0.07, y: bz.minY + 2 * k), control: CGPoint(x: x + R * 0.08, y: bz.minY - hgt * 0.5))
            glow.fill(f, with: .linearGradient(Gradient(colors: [Color(red: 1, green: 0.95, blue: 0.6), Color(red: 1, green: 0.45, blue: 0.1).opacity(0.8), Color(red: 0.9, green: 0.2, blue: 0.05).opacity(0)]),
                                               startPoint: CGPoint(x: x, y: bz.minY), endPoint: CGPoint(x: x, y: bz.minY - hgt)))
        }
        var b = Path()
        b.move(to: CGPoint(x: bz.minX, y: bz.minY)); b.addLine(to: CGPoint(x: bz.maxX, y: bz.minY))
        b.addLine(to: CGPoint(x: bz.maxX - R * 0.12, y: bz.maxY)); b.addLine(to: CGPoint(x: bz.minX + R * 0.12, y: bz.maxY)); b.closeSubpath()
        ctx.fill(b, with: .linearGradient(goldShade, startPoint: CGPoint(x: bz.minX, y: 0), endPoint: CGPoint(x: bz.maxX, y: 0)))
        // the pot of hammered copper
        var pot = Path()
        pot.move(to: CGPoint(x: c.x - R * 0.42, y: c.y - R * 0.95))
        pot.addCurve(to: CGPoint(x: c.x - R, y: c.y + R * 0.1), control1: CGPoint(x: c.x - R * 0.9, y: c.y - R * 0.85), control2: CGPoint(x: c.x - R * 1.04, y: c.y - R * 0.4))
        pot.addCurve(to: CGPoint(x: c.x, y: c.y + R), control1: CGPoint(x: c.x - R * 0.96, y: c.y + R * 0.7), control2: CGPoint(x: c.x - R * 0.5, y: c.y + R))
        pot.addCurve(to: CGPoint(x: c.x + R, y: c.y + R * 0.1), control1: CGPoint(x: c.x + R * 0.5, y: c.y + R), control2: CGPoint(x: c.x + R * 0.96, y: c.y + R * 0.7))
        pot.addCurve(to: CGPoint(x: c.x + R * 0.42, y: c.y - R * 0.95), control1: CGPoint(x: c.x + R * 1.04, y: c.y - R * 0.4), control2: CGPoint(x: c.x + R * 0.9, y: c.y - R * 0.85))
        pot.closeSubpath()
        let box = CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2)
        var pg = ctx
        pg.addFilter(.shadow(color: Color(red: 1, green: 0.5, blue: 0.2).opacity(0.35), radius: 18 * k))
        pg.fill(pot, with: copperGradient(box))
        var hm = ctx
        hm.clip(to: pot)
        for d in model.hammer {
            let p = CGPoint(x: c.x + CGFloat(d.0) * R, y: c.y + CGFloat(d.1) * R)
            let rr = CGFloat(d.2) * 5 * k
            hm.fill(Path(ellipseIn: CGRect(x: p.x - rr, y: p.y - rr * 0.7, width: rr * 2, height: rr * 1.4)),
                    with: .radialGradient(Gradient(colors: [.white.opacity(0.16), .black.opacity(0.12)]), center: CGPoint(x: p.x - rr * 0.3, y: p.y - rr * 0.3), startRadius: 0, endRadius: rr))
        }
        hm.fill(Path(ellipseIn: CGRect(x: c.x - R * 0.7, y: c.y - R * 0.6, width: R * 0.35, height: R * 1.1)), with: .color(.white.opacity(0.12)))
        // gold bands and rivets
        for (y, wf) in [(c.y - R * 0.25, 0.99), (c.y + R * 0.35, 0.93)] {
            let half = R * CGFloat(wf)
            var band = Path()
            band.move(to: CGPoint(x: c.x - half, y: y)); band.addQuadCurve(to: CGPoint(x: c.x + half, y: y), control: CGPoint(x: c.x, y: y + 12 * k))
            hm.stroke(band, with: .linearGradient(goldShade, startPoint: CGPoint(x: c.x - half, y: 0), endPoint: CGPoint(x: c.x + half, y: 0)), lineWidth: 4 * k)
            for i in 0..<7 {
                let u = CGFloat(i) / 6
                let x = c.x - half * 0.85 + half * 1.7 * u
                let yy = y + 12 * k * 4 * u * (1 - u) * 0.5
                hm.fill(Path(ellipseIn: CGRect(x: x - 1.6 * k, y: yy - 1.6 * k, width: 3.2 * k, height: 3.2 * k)), with: .color(Color(red: 1, green: 0.9, blue: 0.7)))
            }
        }
        // a sight glass: the nectar boiling inside
        let sg = CGRect(x: c.x + R * 0.18, y: c.y - R * 0.05, width: R * 0.46, height: R * 0.46)
        ctx.fill(Path(ellipseIn: sg.insetBy(dx: -3 * k, dy: -3 * k)), with: .linearGradient(goldShade, startPoint: CGPoint(x: sg.minX, y: sg.minY), endPoint: CGPoint(x: sg.maxX, y: sg.maxY)))
        ctx.drawLayer { w in
            w.clip(to: Path(ellipseIn: sg))
            w.fill(Path(sg), with: .color(.black))
            let pal = model.mixPalTo
            w.fill(Path(CGRect(x: sg.minX, y: sg.minY + sg.height * 0.35 + CGFloat(sin(now * 3)) * 2 * k, width: sg.width, height: sg.height)),
                   with: .linearGradient(Gradient(colors: [dcol(dmix(pal[2], SIMD3(255, 255, 255), 0.3)), dcol(pal[1]), dcol(pal[0])]), startPoint: CGPoint(x: 0, y: sg.minY + sg.height * 0.35), endPoint: CGPoint(x: 0, y: sg.maxY)))
            for i in 0..<10 {
                let u = (now * (0.6 + 0.5 * heat) + Double(i) * 0.137).truncatingRemainder(dividingBy: 1)
                let x = sg.minX + sg.width * CGFloat(0.15 + 0.7 * ((Double(i) * 0.618).truncatingRemainder(dividingBy: 1)))
                let y = sg.maxY - CGFloat(u) * sg.height * 0.62
                let r = (1 + 1.5 * u) * k
                w.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.7 * (1 - u))), lineWidth: 0.8)
            }
            w.fill(Path(ellipseIn: CGRect(x: sg.minX + sg.width * 0.15, y: sg.minY + sg.height * 0.1, width: sg.width * 0.4, height: sg.height * 0.22)), with: .color(.white.opacity(0.35)))
        }
        // the helmet and its knob
        var helm = Path()
        helm.move(to: CGPoint(x: c.x - R * 0.42, y: c.y - R * 0.95))
        helm.addCurve(to: CGPoint(x: c.x, y: c.y - R * 1.45), control1: CGPoint(x: c.x - R * 0.5, y: c.y - R * 1.3), control2: CGPoint(x: c.x - R * 0.22, y: c.y - R * 1.45))
        helm.addCurve(to: CGPoint(x: c.x + R * 0.42, y: c.y - R * 0.95), control1: CGPoint(x: c.x + R * 0.22, y: c.y - R * 1.45), control2: CGPoint(x: c.x + R * 0.5, y: c.y - R * 1.3))
        helm.closeSubpath()
        ctx.fill(helm, with: copperGradient(CGRect(x: c.x - R * 0.5, y: c.y - R * 1.5, width: R, height: R * 0.6), bright: 1.05))
        ctx.stroke(Path(CGRect(x: c.x - R * 0.44, y: c.y - R * 0.97, width: R * 0.88, height: 3 * k)), with: .linearGradient(goldShade, startPoint: CGPoint(x: c.x - R * 0.44, y: 0), endPoint: CGPoint(x: c.x + R * 0.44, y: 0)), lineWidth: 3 * k)
        // the swan neck in copper, lit along its top
        let neck = L.neck
        ctx.stroke(neck, with: .color(Color(red: 0.3, green: 0.12, blue: 0.06)), style: StrokeStyle(lineWidth: 11 * k, lineCap: .round, lineJoin: .round))
        ctx.stroke(neck, with: .color(Color(red: 0.8, green: 0.42, blue: 0.22)), style: StrokeStyle(lineWidth: 8 * k, lineCap: .round, lineJoin: .round))
        ctx.stroke(neck.applying(CGAffineTransform(translationX: -1.5 * k, y: -2 * k)), with: .color(Color(red: 1, green: 0.85, blue: 0.68).opacity(0.75)), style: StrokeStyle(lineWidth: 2 * k, lineCap: .round, lineJoin: .round))
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 6 * k, y: c.y - R * 1.45 - 10 * k, width: 12 * k, height: 12 * k)), with: .radialGradient(goldShade, center: CGPoint(x: c.x - 2 * k, y: c.y - R * 1.45 - 6 * k), startRadius: 0, endRadius: 8 * k))
        drawSteam(&ctx, CGPoint(x: c.x + R * 0.3, y: c.y - R * 1.2), now, k, strength: heat)
    }

    private func drawCondenser(_ ctx: inout GraphicsContext, _ L: DistillLayout, _ now: Double) {
        let r = L.cond, k = L.k
        let jar = Path(roundedRect: r, cornerRadius: r.width * 0.3)
        // back half of the coil, then the glass, then the front half
        var back = Path(), front = Path()
        let turns = 6
        for i in 0..<(turns * 24) {
            let u = Double(i) / Double(turns * 24)
            let a = u * Double(turns) * 2 * .pi
            let p = CGPoint(x: r.midX + CGFloat(cos(a)) * r.width * 0.34, y: r.minY + 10 * k + CGFloat(u) * (r.height - 20 * k) + CGFloat(sin(a)) * 3 * k)
            if sin(a) < 0 { if back.isEmpty || i % 24 == 12 { back.move(to: p) } else { back.addLine(to: p) } }
            else { if front.isEmpty || i % 24 == 0 { front.move(to: p) } else { front.addLine(to: p) } }
        }
        ctx.stroke(back, with: .color(Color(red: 0.45, green: 0.2, blue: 0.1)), lineWidth: 3.5 * k)
        ctx.fill(jar, with: .linearGradient(Gradient(colors: [.white.opacity(0.14), .white.opacity(0.04), .white.opacity(0.12)]), startPoint: CGPoint(x: r.minX, y: 0), endPoint: CGPoint(x: r.maxX, y: 0)))
        ctx.stroke(front, with: .color(Color(red: 0.92, green: 0.55, blue: 0.32)), lineWidth: 3.5 * k)
        ctx.stroke(front.applying(CGAffineTransform(translationX: 0, y: -1 * k)), with: .color(Color(red: 1, green: 0.85, blue: 0.7).opacity(0.6)), lineWidth: 1 * k)
        ctx.stroke(jar, with: .linearGradient(Gradient(colors: [.white.opacity(0.7), .white.opacity(0.15)]), startPoint: CGPoint(x: r.minX, y: r.minY), endPoint: CGPoint(x: r.maxX, y: r.maxY)), lineWidth: 1)
        for y in [r.minY, r.maxY - 4 * k] {
            ctx.fill(Path(roundedRect: CGRect(x: r.minX - 3 * k, y: y, width: r.width + 6 * k, height: 4 * k), cornerRadius: 2 * k),
                     with: .linearGradient(goldShade, startPoint: CGPoint(x: r.minX, y: 0), endPoint: CGPoint(x: r.maxX, y: 0)))
        }
        ctx.fill(Path(CGRect(x: r.minX + r.width * 0.18, y: r.minY + 8 * k, width: 3 * k, height: r.height - 16 * k)), with: .color(.white.opacity(0.35)))
    }

    private func drawSteam(_ ctx: inout GraphicsContext, _ at: CGPoint, _ now: Double, _ k: CGFloat, strength: Double) {
        var g = ctx
        g.blendMode = .plusLighter
        for i in 0..<6 {
            let u = (now * 0.25 + Double(i) / 6).truncatingRemainder(dividingBy: 1)
            let p = CGPoint(x: at.x + CGFloat(sin(now * 0.8 + Double(i) * 1.7)) * 8 * k * CGFloat(u), y: at.y - CGFloat(u) * 60 * k)
            let r = (6 + 14 * u) * k
            g.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                   with: .radialGradient(Gradient(colors: [.white.opacity(0.09 * strength * (1 - u)), .clear]), center: p, startRadius: 0, endRadius: r))
        }
    }
}

// MARK: - The page

struct DistilleryPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    @State private var model = DistillModel()
    @State private var selected: [ThemeKind] = []
    @State private var report: DistillReport?
    @State private var working = false
    @State private var page = 0

    var body: some View {
        TabView(selection: $page) {
            ZStack {
                DepthBackdrop(theme: IrisThemes.nectar, focus: 140)
                DistilleryCanvas(model: model) { k in toggle(k) }
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    VStack(spacing: 4) {
                        Text("Distillerie").font(.system(size: 28, weight: .light, design: .serif)).foregroundStyle(.white)
                        Text(selected.isEmpty ? "Touche les nectars à mélanger" : selected.map { IrisThemes.theme($0).name }.joined(separator: " + "))
                            .font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
                    }
                    .padding(.top, 50).shadow(color: .black, radius: 8)
                    .allowsHitTesting(false)
                    Spacer()
                    if let r = report {
                        DistillReportCard(report: r) { withAnimation(.spring) { report = nil } }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        HStack(spacing: 12) {
                            if !selected.isEmpty && !working {
                                Button { clear() } label: {
                                    Text("Vider").font(.system(size: 15)).foregroundStyle(.white).padding(.horizontal, 22).padding(.vertical, 14)
                                        .background(Capsule().fill(.white.opacity(0.08))).overlay(Capsule().strokeBorder(.white.opacity(0.3)))
                                }
                            }
                            Button { distill() } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "flame.fill")
                                    Text(working ? "Distillation…" : selected.isEmpty ? "Distiller les 7 nectars" : "Distiller \(selected.count) nectar\(selected.count > 1 ? "s" : "")")
                                }
                                .font(.system(size: 16, weight: .medium)).foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 15)
                                .background(Capsule().fill(LinearGradient(colors: [Color(red: 0.78, green: 0.4, blue: 0.2), Color(red: 1, green: 0.76, blue: 0.45)], startPoint: .leading, endPoint: .trailing)))
                                .shadow(color: Color(red: 1, green: 0.6, blue: 0.3).opacity(0.55), radius: 14)
                            }
                            .disabled(working)
                        }
                        .padding(.horizontal, 20)
                        Text("glisse à gauche : récupération →").font(.system(size: 10, weight: .light)).foregroundStyle(.white.opacity(0.5)).padding(.top, 10)
                    }
                }
                .padding(.bottom, 26)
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
        for k in DistilleryScene.order {
            let r = reading(k)
            model.base[k] = max(0.12, min(0.9, r?.level ?? 0.25))
            model.values[k] = r?.value ?? "—"
        }
        let score = (engine.todayCharge?.score ?? 40) / 100
        model.mixLevel = max(0.15, min(0.85, score)); model.mixFrom = model.mixLevel; model.mixTo = model.mixLevel
        let gold = SIMD3<Double>(255, 206, 120)
        let pal = IrisThemes.nectar.pal.map { dmix($0, gold, score * 0.35) }
        model.mixPal = pal; model.mixPalFrom = pal; model.mixPalTo = pal
    }

    private func toggle(_ k: ThemeKind) {
        guard !working else { return }
        if selected.contains(k) { selected.removeAll { $0 == k } } else { selected.append(k) }
        model.selected = selected
        report = nil
    }

    private func clear() { selected = []; model.selected = []; report = nil }

    private func distill() {
        let kinds = selected.isEmpty ? DistilleryScene.order : selected
        var pal = [SIMD3<Double>](repeating: SIMD3(0, 0, 0), count: 4)
        var total = 0.0, lsum = 0.0
        for k in kinds {
            let l = model.base[k] ?? 0.25
            let w = 0.3 + l
            for i in 0..<4 { pal[i] += IrisThemes.theme(k).pal[i] * w }
            total += w; lsum += l
        }
        pal = pal.map { $0 / max(total, 0.001) }
        let level = lsum / Double(kinds.count)
        model.mixPalFrom = model.mixPal; model.mixPalTo = pal
        model.mixFrom = model.mixLevel; model.mixTo = max(0.12, min(0.9, level))
        model.running = kinds
        model.start = Date().timeIntervalSinceReferenceDate
        working = true
        BodyHaptics.shared.start(.heart)
        let e = engine, t = tests, l = logs, p = polar
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(DistillModel.duration * 1_000_000_000))
            BodyHaptics.shared.stop()
            model.start = nil; model.running = []
            model.mixLevel = model.mixTo; model.mixPal = model.mixPalTo
            let r = DistillReport.make(kinds, level: level, color: pal[1], engine: e, tests: t, logs: l, polar: p)
            withAnimation(.spring(response: 0.5)) { report = r; working = false }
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
