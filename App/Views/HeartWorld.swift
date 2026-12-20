import SwiftUI
import CoreMotion
import CoreImage

// MARK: - Colours of a world (the iris of its theme, seen from the inside)

private func wmix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }
private func wcol(_ v: SIMD3<Double>, _ a: Double = 1) -> Color { Color(red: v.x / 255, green: v.y / 255, blue: v.z / 255).opacity(a) }
private func wucol(_ v: SIMD3<Double>, _ a: Double = 1) -> UIColor { UIColor(red: v.x / 255, green: v.y / 255, blue: v.z / 255, alpha: a) }
private let wWhite = SIMD3<Double>(255, 255, 255)
private let wBlack = SIMD3<Double>(0, 0, 0)

/// The inside of an iris: fibres the size of the screen, radiating from the top, fading into deep colour
enum WorldBackdrop {
    private static var cache: [String: UIImage] = [:]

    static func image(_ th: IrisTheme, size: CGSize, focus: CGPoint, blurred: Bool = false) -> UIImage {
        let key = "\(th.name)-\(Int(size.width))-\(Int(size.height))-\(blurred)"
        if let c = cache[key] { return c }
        if blurred {
            let sharp = image(th, size: size, focus: focus)
            guard size.width > 1, let cg = sharp.cgImage else { return sharp }
            let ci = CIImage(cgImage: cg)
            let out = ci.clampedToExtent().applyingGaussianBlur(sigma: 9 * Double(sharp.scale)).cropped(to: ci.extent)
            guard let res = CIContext().createCGImage(out, from: ci.extent) else { return sharp }
            let img = UIImage(cgImage: res, scale: sharp.scale, orientation: .up)
            cache[key] = img
            return img
        }
        let P = th.pal
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 2
        var r = IrisRandom(s: 4242)
        let img = UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            let g = ctx.cgContext
            let space = CGColorSpaceCreateDeviceRGB()
            let base = CGGradient(colorsSpace: space, colors: [wucol(wmix(P[0], wBlack, 0.55)).cgColor, wucol(wmix(P[0], wBlack, 0.92)).cgColor] as CFArray,
                                  locations: [0, 1])!
            g.drawLinearGradient(base, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            let reach = hypot(size.width, size.height) * 1.1
            g.setLineCap(.round)
            g.setBlendMode(.plusLighter)
            for _ in 0..<2600 {
                let a = r.next() * .pi * 2
                let r1 = 110 + r.next() * 60
                let r2 = r1 + Double(reach) * (0.25 + 0.75 * r.next())
                let m = 0.5 + 0.5 * sin(a * 3 + 1.3) * cos(a * 2 - 0.4)
                let c = wmix(wmix(P[1], P[2], m), P[3], pow(r.next(), 3))
                g.setStrokeColor(wucol(c, 0.03 + 0.05 * r.next()).cgColor)
                g.setLineWidth(0.4 + r.next() * 2.2)
                let wob = (r.next() - 0.5) * 0.05
                g.move(to: CGPoint(x: focus.x + cos(a) * r1, y: focus.y + sin(a) * r1))
                g.addQuadCurve(to: CGPoint(x: focus.x + cos(a) * r2, y: focus.y + sin(a) * r2),
                               control: CGPoint(x: focus.x + cos(a + wob) * (r1 + r2) / 2, y: focus.y + sin(a + wob) * (r1 + r2) / 2))
                g.strokePath()
            }
            g.setBlendMode(.normal)
            for _ in 0..<160 {
                let a = r.next() * .pi * 2
                let r1 = 120 + r.next() * 160, len = 30 + r.next() * 160
                g.setStrokeColor(wucol(wmix(P[0], wBlack, 0.4), 0.35).cgColor)
                g.setLineWidth(0.8 + r.next() * 2)
                g.move(to: CGPoint(x: focus.x + cos(a) * r1, y: focus.y + sin(a) * r1))
                g.addLine(to: CGPoint(x: focus.x + cos(a) * (r1 + len), y: focus.y + sin(a) * (r1 + len)))
                g.strokePath()
            }
            let glow = CGGradient(colorsSpace: space, colors: [wucol(P[1], 0.55).cgColor, wucol(P[1], 0).cgColor] as CFArray, locations: [0, 1])!
            g.drawRadialGradient(glow, startCenter: focus, startRadius: 60, endCenter: focus, endRadius: 330, options: [])
            let fade = CGGradient(colorsSpace: space, colors: [wucol(wmix(P[0], wBlack, 0.75), 0).cgColor, wucol(wmix(P[0], wBlack, 0.8), 0.85).cgColor] as CFArray,
                                  locations: [0, 1])!
            g.drawLinearGradient(fade, start: CGPoint(x: 0, y: size.height * 0.45), end: CGPoint(x: 0, y: size.height), options: [])
        }
        cache[key] = img
        return img
    }
}

/// Glass panel lit by the world's colour
struct WorldCard: ViewModifier {
    let tint: SIMD3<Double>
    func body(content: Content) -> some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.black.opacity(0.45)))
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.55), wcol(tint, 0.08), wcol(tint, 0.45)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
                    .shadow(color: wcol(tint, 0.25), radius: 18, y: 6)
            }
    }
}

extension View {
    func worldCard(_ tint: SIMD3<Double>) -> some View { modifier(WorldCard(tint: tint)) }
}

/// Title of a section, engraved in light
struct WorldTitle: View {
    let text: String
    let tint: SIMD3<Double>
    var body: some View {
        HStack(spacing: 10) {
            Capsule().fill(wcol(wmix(tint, wWhite, 0.3))).frame(width: 18, height: 2)
            Text(text).font(.system(size: 20, weight: .light, design: .serif)).foregroundStyle(.white)
            Spacer()
        }
        .padding(.top, 8)
    }
}

// MARK: - The living heart: a pupil of light that beats with you

struct HeartCore: View {
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var engine: AnalysisEngine
    let pal: [SIMD3<Double>]
    let level: Double
    let grade: String
    @State private var feeling = false
    @State private var orb = NectarOrb()

    var body: some View {
        let live = polar.currentHR
        let rest = engine.lastNight?.rhr ?? Prefs.lastRHR
        return VStack(spacing: 10) {
            TimelineView(.animation) { tl in
                Canvas { ctx, size in
                    drawCore(&ctx, size: size, now: tl.date, live: live != nil, rate: Double(live ?? Int(rest.rounded())))
                }
            }
            .frame(height: 320)
            .contentShape(Circle())
            .onLongPressGesture(minimumDuration: 0.3, maximumDistance: 40, perform: {}, onPressingChanged: { p in
                if p && live != nil { feeling = true; BodyHaptics.shared.start(.heart) } else if !p { feeling = false; BodyHaptics.shared.stop() }
            })
            .overlay {
                VStack(spacing: 0) {
                    Text(live.map { "\($0)" } ?? "\(Int(rest.rounded()))")
                        .font(.system(size: 58, weight: .thin, design: .serif)).foregroundStyle(.white)
                        .contentTransition(.numericText()).shadow(color: .black.opacity(0.55), radius: 10)
                    Text(live != nil ? "bpm en direct" : "bpm au repos cette nuit")
                        .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.85)).shadow(color: .black.opacity(0.5), radius: 4)
                    Text("nectar \(grade.lowercased())")
                        .font(.system(size: 12, design: .serif).italic()).foregroundStyle(Color(red: 1, green: 0.87, blue: 0.6))
                        .shadow(color: .black.opacity(0.6), radius: 4).padding(.top, 6)
                }
                .allowsHitTesting(false)
            }
            Text(feeling ? "Tu sens ton cœur : une vibration à chaque battement"
                 : (live != nil ? "Maintiens le cœur pour le sentir battre · penche pour faire couler son nectar" : "Mets la ceinture pour le direct · penche pour faire couler son nectar"))
                .font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
        }
        .onAppear { MotionHub.shared.start() }
        .onDisappear { BodyHaptics.shared.stop(); MotionHub.shared.stop() }
    }

    private func drawCore(_ ctx: inout GraphicsContext, size: CGSize, now: Date, live: Bool, rate: Double) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let t = now.timeIntervalSinceReferenceDate
        var pulse: Double
        if live {
            pulse = LiveBody.shared.pulse(at: now)
        } else {
            let per = 60 / max(30, rate)
            let ph = t.truncatingRemainder(dividingBy: per) / per
            pulse = 0.6 * (exp(-ph * 9) + 0.25 * exp(-pow((ph - 0.32) * 14, 2)))
        }
        pulse = min(1, pulse)
        orb.step(t, tilt: MotionHub.shared.tilt, pulse: pulse)
        let R = min(size.width, size.height) * 0.36
        let core = R * (0.7 + 0.045 * pulse)
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - R * 1.6, y: c.y - R * 1.6, width: R * 3.2, height: R * 3.2)),
                 with: .radialGradient(Gradient(colors: [wcol(pal[1], 0.4 + 0.35 * pulse), wcol(pal[1], 0)]), center: c, startRadius: core * 0.8, endRadius: R * 1.6))
        let per = 60 / max(30, rate)
        for j in 0..<3 {
            let k = (t / per + Double(j) / 3).truncatingRemainder(dividingBy: 1)
            let rr = core + k * R * 0.9
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)),
                       with: .color(wcol(wmix(pal[2], wWhite, 0.3), 0.4 * (1 - k))), lineWidth: 1.2)
        }
        // glitter drifting around the heart
        var gl = ctx
        gl.blendMode = .plusLighter
        for i in 0..<120 {
            let a = Double(i) * 2.399 + t * 0.03
            let rr = core * (1.15 + 0.35 * abs(sin(Double(i) * 3.1)))
            let tw = 0.3 + 0.7 * pow(0.5 + 0.5 * sin(t * (0.8 + Double(i % 7) * 0.3) + Double(i)), 3)
            let s = 0.6 + 1.1 * tw
            gl.fill(Path(ellipseIn: CGRect(x: c.x + cos(a) * rr - s, y: c.y + sin(a) * rr - s, width: s * 2, height: s * 2)),
                    with: .color(Color(red: 1, green: 0.85, blue: 0.55).opacity(tw * 0.8)))
        }
        // the nectar of the heart, held in a heart of glass that beats
        let hr = core * 1.18 * (1 + 0.06 * pulse)
        orb.draw(&ctx, c: c, r: hr, level: level, pal: pal, now: t, glow: 0.6 + 0.4 * pulse, shape: NectarVessel.heart, key: NectarVessel.key(.heart))
        var cor = ctx
        cor.blendMode = .plusLighter
        cor.addFilter(.shadow(color: wcol(pal[2]), radius: 4))
        cor.stroke(NectarVessel.coronaries.applying(CGAffineTransform(scaleX: hr, y: hr).concatenating(CGAffineTransform(translationX: c.x, y: c.y))),
                   with: .color(wcol(wmix(pal[2], wWhite, 0.4), 0.35 + 0.4 * pulse)), lineWidth: 1.2)
    }
}

/// Your heart through the day: turn the dial hour by hour
struct HourDial: View {
    let pal: [SIMD3<Double>]
    @State private var hour = Calendar.current.component(.hour, from: Date())
    @State private var hourly: [Int: (avg: Double, min: Double, max: Double)] = [:]

    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { geo in
                let side = min(geo.size.width, 280)
                let c = CGPoint(x: geo.size.width / 2, y: side / 2)
                ZStack {
                    Canvas { ctx, size in draw(&ctx, c: c, side: side) }
                    VStack(spacing: 2) {
                        Text(String(format: "%02d:00 – %02d:59", hour, hour)).font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.75))
                        Text(hourly[hour].map { "\(Int($0.avg.rounded()))" } ?? "—").font(.system(size: 44, weight: .thin, design: .serif)).foregroundStyle(.white)
                            .contentTransition(.numericText())
                        Text(hourly[hour].map { "bpm · de \(Int($0.min.rounded())) à \(Int($0.max.rounded()))" } ?? "pas de données")
                            .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.7))
                    }
                    .position(c)
                }
                .contentShape(Path(ellipseIn: CGRect(x: c.x - side / 2, y: c.y - side / 2, width: side, height: side)))
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    let a = atan2(Double(v.location.y - c.y), Double(v.location.x - c.x)) + .pi / 2
                    let aa = a < 0 ? a + .pi * 2 : a
                    let h = Int((aa / (.pi * 2) * 24).rounded()) % 24
                    if h != hour { withAnimation(.snappy) { hour = h } }
                })
            }
            .frame(height: 280)
            .sensoryFeedback(.selection, trigger: hour)
            Text("Fais tourner la molette pour parcourir ta journée heure par heure")
                .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
        }
        .task { load() }
    }

    private func draw(_ ctx: inout GraphicsContext, c: CGPoint, side: CGFloat) {
        let R = side / 2 - 8, r0 = R * 0.6
        let vals = hourly.values.map { $0.avg }
        let lo = (vals.min() ?? 50) - 5, hi = max((vals.max() ?? 100) + 5, lo + 20)
        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2)), with: .color(.white.opacity(0.12)), lineWidth: 1)
        let now = Calendar.current.component(.hour, from: Date())
        for h in 0..<24 {
            let a = Double(h) / 24 * .pi * 2 - .pi / 2
            let v = hourly[h]?.avg
            let k = v.map { ($0 - lo) / (hi - lo) } ?? 0
            let r1 = r0, r2 = r0 + (R - r0) * (0.12 + 0.88 * k)
            var p = Path()
            p.move(to: CGPoint(x: c.x + cos(a) * r1, y: c.y + sin(a) * r1))
            p.addLine(to: CGPoint(x: c.x + cos(a) * r2, y: c.y + sin(a) * r2))
            let on = h == hour
            var l = ctx
            if on { l.addFilter(.shadow(color: wcol(pal[1]), radius: 8)) }
            l.stroke(p, with: .linearGradient(Gradient(colors: [wcol(pal[1], v == nil ? 0.15 : (on ? 1 : 0.6)), wcol(wmix(pal[2], wWhite, 0.3), v == nil ? 0.1 : (on ? 1 : 0.7))]),
                                              startPoint: CGPoint(x: c.x + cos(a) * r1, y: c.y + sin(a) * r1), endPoint: CGPoint(x: c.x + cos(a) * r2, y: c.y + sin(a) * r2)),
                     style: StrokeStyle(lineWidth: on ? 7 : 5, lineCap: .round))
            if h % 6 == 0 {
                ctx.draw(Text("\(h) h").font(.system(size: 10, weight: .light)).foregroundColor(.white.opacity(0.55)),
                         at: CGPoint(x: c.x + cos(a) * (R + 2 - 14), y: c.y + sin(a) * (R + 2 - 14)))
            }
            if h == now {
                ctx.fill(Path(ellipseIn: CGRect(x: c.x + cos(a) * (r0 - 10) - 2.5, y: c.y + sin(a) * (r0 - 10) - 2.5, width: 5, height: 5)), with: .color(.white))
            }
        }
        let a = Double(hour) / 24 * .pi * 2 - .pi / 2
        let knob = CGPoint(x: c.x + cos(a) * (R + 1), y: c.y + sin(a) * (R + 1))
        ctx.drawLayer { k in
            k.addFilter(.shadow(color: wcol(pal[1]), radius: 10))
            k.fill(Path(ellipseIn: CGRect(x: knob.x - 9, y: knob.y - 9, width: 18, height: 18)),
                   with: .radialGradient(Gradient(colors: [.white, wcol(wmix(pal[2], wWhite, 0.3)), wcol(pal[1])]), center: CGPoint(x: knob.x - 3, y: knob.y - 3), startRadius: 1, endRadius: 10))
        }
    }

    private func load() {
        let start = Calendar.current.startOfDay(for: Date())
        Task.detached(priority: .userInitiated) {
            let mins = DataStore.shared.minutes(from: start, to: start.addingTimeInterval(86400))
            var buckets: [Int: [Double]] = [:]
            for m in mins {
                guard let hr = m.hr, m.validFrac >= 0.5 else { continue }
                let hh = Calendar.current.component(.hour, from: Date(timeIntervalSince1970: m.t))
                buckets[hh, default: []].append(hr)
            }
            var out: [Int: (avg: Double, min: Double, max: Double)] = [:]
            for (k, v) in buckets where !v.isEmpty { out[k] = (v.reduce(0, +) / Double(v.count), v.min() ?? 0, v.max() ?? 0) }
            let result = out
            await MainActor.run { hourly = result }
        }
    }
}

// MARK: - A nectar that flows like sap in its glass capsule

final class SapModel {
    var h: [Double] = []
    var q: [Double] = []
    var u: [Double] = []
    var specks: [(u: Double, f: Double, p: Double)] = []
    var fillSeed = -1.0
    var tiltS = 0.0
    var last: Double?

    init() {
        var r = IrisRandom(s: 31)
        for _ in 0..<70 { specks.append((u: r.next(), f: r.next(), p: r.next() * 6)) }
    }
    func start() { MotionHub.shared.start() }
    func stop() { MotionHub.shared.stop() }

    func step(_ now: Double, fill: Double, cells: Int, len: Double, capH: Double) {
        let dt = min(0.05, max(0.001, now - (last ?? now - 1.0 / 60)))
        last = now
        let f = dt * 60
        if h.count != cells || abs(fillSeed - fill) > 0.001 {
            h = Array(repeating: max(0.08, fill) * capH * 0.62, count: cells)
            q = Array(repeating: 0, count: cells + 1); u = Array(repeating: 0, count: cells)
            fillSeed = fill
        }
        tiltS += (MotionHub.shared.tilt - tiltS) * min(1, 0.12 * f)
        let sn = sin(tiltS), cs = cos(tiltS)
        let dx = len / Double(cells)
        let sc = len / 238
        let K = 0.14 / (sc * sc), hmax = capH - 8 * sc
        let dmax = K * hmax * hmax * hmax * max(0.2, cs)
        let sdtMax = 0.4 * dx * dx / max(1, dmax)
        let subs = min(420, max(1, Int((dt / sdtMax).rounded(.up))))
        let sdt = dt / Double(subs)
        for _ in 0..<subs {
            q[0] = 0; q[cells] = 0
            for i in 0..<(cells - 1) {
                let hm = (h[i] + h[i + 1]) / 2
                var fl = -K * hm * hm * hm * (cs * (h[i + 1] - h[i]) / dx - sn)
                if fl > 0 && h[i + 1] > hmax { fl = 0 }
                if fl < 0 && h[i] > hmax { fl = 0 }
                q[i + 1] = fl
            }
            for i in 0..<cells { h[i] = max(0.15 * sc, h[i] - sdt * (q[i + 1] - q[i]) / dx) }
        }
        for i in 0..<cells { u[i] = (q[i] + q[i + 1]) / 2 / max(0.5, h[i]) }
        for j in specks.indices {
            let i = max(0, min(cells - 1, Int(specks[j].u * Double(cells))))
            specks[j].u = max(0, min(1, specks[j].u + u[i] * dt / len))
        }
    }
}

struct SapCapsule: View {
    let level: Double
    let pal: [SIMD3<Double>]
    @State private var model = SapModel()

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { tl in
                Canvas { ctx, size in
                    let now = tl.date.timeIntervalSinceReferenceDate
                    let R = CGRect(origin: .zero, size: size).insetBy(dx: 5, dy: 5)
                    model.step(now, fill: level, cells: 90, len: Double(R.width - 12), capH: Double(R.height))
                    draw(&ctx, R: R, now: now)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private func draw(_ ctx: inout GraphicsContext, R: CGRect, now: Double) {
        let cr = R.height / 2
        let frame = R.insetBy(dx: -4, dy: -4)
        ctx.fill(Path(roundedRect: frame, cornerRadius: frame.height / 2), with: .linearGradient(
            Gradient(colors: [Color(red: 0.94, green: 0.89, blue: 0.8), Color(red: 1, green: 0.97, blue: 0.93), Color(red: 0.75, green: 0.64, blue: 0.49), Color(red: 0.95, green: 0.9, blue: 0.82)]),
            startPoint: CGPoint(x: frame.minX, y: 0), endPoint: CGPoint(x: frame.maxX, y: 0)))
        let shape = Path(roundedRect: R, cornerRadius: cr)
        ctx.fill(shape, with: .color(wcol(wmix(pal[0], wBlack, 0.5), 0.85)))
        let h = model.h
        let n = h.count
        guard n > 1 else { return }
        ctx.drawLayer { lq in
            lq.clip(to: shape)
            let base = R.maxY - 3
            let x0 = R.minX + 6, len = R.width - 12, dx = len / CGFloat(n)
            let pts = (0..<n).map { CGPoint(x: x0 + (CGFloat($0) + 0.5) * dx, y: base - CGFloat(h[$0])) }
            var body = Path()
            body.move(to: CGPoint(x: R.minX - 8, y: R.maxY + 12))
            body.addLine(to: CGPoint(x: R.minX - 8, y: pts[0].y))
            for i in 0..<(n - 1) {
                body.addQuadCurve(to: CGPoint(x: (pts[i].x + pts[i + 1].x) / 2, y: (pts[i].y + pts[i + 1].y) / 2), control: pts[i])
            }
            body.addLine(to: CGPoint(x: R.maxX + 8, y: pts[n - 1].y))
            body.addLine(to: CGPoint(x: R.maxX + 8, y: R.maxY + 12))
            body.closeSubpath()
            var stops: [Gradient.Stop] = []
            for j in 0...5 {
                let hh = Double(j) * 1.2 + now.truncatingRemainder(dividingBy: 1000) * 0.3
                let m = 0.5 + 0.5 * sin(hh)
                let c = wmix(wmix(pal[1], pal[3], m), pal[2], 0.25 + 0.25 * sin(hh * 0.7))
                stops.append(.init(color: wcol(c), location: Double(j) / 5))
            }
            lq.fill(body, with: .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: R.minX, y: 0), endPoint: CGPoint(x: R.maxX, y: 0)))
            lq.fill(body, with: .linearGradient(Gradient(colors: [.white.opacity(0), wcol(wmix(pal[0], wBlack, 0.3), 0.5)]),
                                                startPoint: CGPoint(x: 0, y: base - R.height), endPoint: CGPoint(x: 0, y: base)))
            var top = Path(), glow = Path()
            for (i, p) in pts.enumerated() {
                if i == 0 { top.move(to: CGPoint(x: p.x, y: p.y + 1)); glow.move(to: CGPoint(x: p.x, y: p.y + 5)) }
                else { top.addLine(to: CGPoint(x: p.x, y: p.y + 1)); glow.addLine(to: CGPoint(x: p.x, y: p.y + 5)) }
            }
            lq.stroke(top, with: .color(.white.opacity(0.9)), lineWidth: 1.8)
            lq.stroke(glow, with: .color(.white.opacity(0.25)), lineWidth: 6)
            for sp in model.specks {
                let i = max(0, min(n - 1, Int(sp.u * Double(n))))
                guard h[i] > 1.5 else { continue }
                let tw = 0.4 + 0.6 * pow(0.5 + 0.5 * sin(now * 2 + sp.p), 4)
                let px = x0 + CGFloat(sp.u) * len, py = base - CGFloat(sp.f * h[i] * 0.9) - 1
                let s = 0.7 + tw * 0.8
                lq.fill(Path(ellipseIn: CGRect(x: px - s, y: py - s, width: s * 2, height: s * 2)),
                        with: .color(Color(red: 1, green: (206 + 30 * tw) / 255, blue: (120 + 60 * tw) / 255).opacity(0.5 + 0.5 * tw)))
            }
            lq.fill(Path(R), with: .linearGradient(Gradient(stops: [.init(color: .white.opacity(0.55), location: 0), .init(color: .white.opacity(0), location: 0.25),
                                                                    .init(color: .white.opacity(0), location: 0.85), .init(color: .white.opacity(0.2), location: 1)]),
                                                 startPoint: CGPoint(x: 0, y: R.minY), endPoint: CGPoint(x: 0, y: R.maxY)))
        }
    }
}

// MARK: - Goal ladder, as seven bands of light

struct TierSpine: View {
    let scale: TierScale
    let value: Double?
    let tint: SIMD3<Double>
    @ObservedObject private var goals = TierGoals.shared

    var body: some View {
        let mine = value.map { scale.tier(of: $0) }
        let chosen = goals.goal(scale.id)
        let goal = chosen ?? scale.recommended(for: value)
        VStack(spacing: 6) {
            ForEach(0..<TierScale.names.count, id: \.self) { i in
                let isMine = mine == i
                let isGoal = goal == i
                let strength = 1 - Double(i) / 7
                Button {
                    goals.set(scale.id, i)
                } label: {
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(LinearGradient(colors: [wcol(wmix(tint, wWhite, 0.35), 0.35 + 0.6 * strength), wcol(tint, 0.15)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 44 + 80 * strength, height: isMine ? 10 : 6)
                            .shadow(color: isMine ? wcol(tint, 0.9) : .clear, radius: 8)
                        Text(TierScale.names[i]).font(.system(size: 14, weight: isMine ? .semibold : .light)).foregroundStyle(.white.opacity(isMine ? 1 : 0.75))
                        Spacer(minLength: 4)
                        if isMine { Text("toi").font(.system(size: 11, weight: .medium)).foregroundStyle(wcol(wmix(tint, wWhite, 0.5))) }
                        if isGoal {
                            Image(systemName: chosen == nil ? "star" : "star.fill").font(.system(size: 11)).foregroundStyle(Color(red: 1, green: 0.84, blue: 0.5))
                        }
                        Text(scale.limitText(i)).font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.55)).frame(width: 74, alignment: .trailing)
                    }
                    .padding(.vertical, 3)
                }
                .buttonStyle(.plain)
            }
            footer(goal: goal, auto: chosen == nil)
        }
        .sensoryFeedback(.selection, trigger: chosen)
    }

    @ViewBuilder
    private func footer(goal: Int?, auto: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let g = goal {
                Text((auto ? "Objectif conseillé : \(TierScale.names[g]). " : "Ton objectif : \(TierScale.names[g]). ") + scale.implication(value: value, tier: g))
                    .font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    if !auto {
                        Button("Revenir au conseil") { goals.set(scale.id, nil) }
                            .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                    NavigationLink { GoalGuideView(scale: scale, value: value, tint: tint) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                            Text("Comment l'atteindre")
                        }
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Capsule().fill(wcol(tint, 0.35)))
                        .overlay(Capsule().strokeBorder(wcol(wmix(tint, wWhite, 0.4), 0.7), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Text("Pas encore assez de données pour te situer.").font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
    }
}

// MARK: - A curve, with a line of light

struct WorldCurve: View {
    let title: String
    let values: [Double]
    let unit: String
    let tint: SIMD3<Double>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.system(size: 15, weight: .regular, design: .serif)).foregroundStyle(.white)
                Spacer()
                Text(values.last.map { "\(Int($0.rounded())) \(unit)" } ?? "—").font(.system(size: 15, weight: .light)).foregroundStyle(.white.opacity(0.85))
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
            }
            Canvas { ctx, size in
                guard values.count > 1, let lo = values.min(), let hi = values.max() else { return }
                let span = max(1, hi - lo)
                var p = Path()
                for (i, v) in values.enumerated() {
                    let pt = CGPoint(x: size.width * CGFloat(i) / CGFloat(values.count - 1), y: size.height * (1 - CGFloat((v - lo) / span)) * 0.85 + 4)
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                var area = p
                area.addLine(to: CGPoint(x: size.width, y: size.height)); area.addLine(to: CGPoint(x: 0, y: size.height)); area.closeSubpath()
                ctx.fill(area, with: .linearGradient(Gradient(colors: [wcol(tint, 0.35), wcol(tint, 0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                var l = ctx
                l.addFilter(.shadow(color: wcol(tint), radius: 6))
                l.stroke(p, with: .color(wcol(wmix(tint, wWhite, 0.4))), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            .frame(height: 70)
        }
    }
}

// MARK: - The world of the heart

struct HeartWorldPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    @ObservedObject private var store = BreathStore.shared
    @State private var days = 30
    @State private var situation: BreathSituation = .rest

    private var th: IrisTheme { IrisThemes.all.first { $0.kind == .heart } ?? IrisThemes.all[3] }

    var body: some View {
        let P = th.pal
        let reading = NectarLab.reading(.heart, engine: engine, tests: tests, logs: logs, polar: polar)
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 18) {
                    HeartCore(pal: P, level: reading?.level ?? 0.25, grade: NectarGrade.names[NectarGrade.grade(reading?.level ?? 0.25)]).padding(.top, 4)
                    stats(P)
                    WorldTitle(text: "Ton cœur dans la journée", tint: P[1])
                    HourDial(pal: P)
                    WorldTitle(text: "Tes moyennes cardiaques", tint: P[1])
                    averages(P)
                    WorldTitle(text: "Ta charge cardiaque", tint: P[1])
                    CardiacLoadCard(tint: P[1])
                    WorldTitle(text: "Récupération après l'effort", tint: P[1])
                    hrr(P)
                    WorldTitle(text: "Courbes", tint: P[1])
                    curves(P)
                }
                .padding(.horizontal, 18).padding(.bottom, 40)
            }
            .background { DepthBackdrop(theme: th, focus: 190) }
        }
        .navigationTitle("Cœur")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .onAppear { BreathStore.shared.refresh(nights: engine.nights) }
    }

    private func stats(_ P: [SIMD3<Double>]) -> some View {
        HStack(spacing: 10) {
            statTile("Repos la nuit", engine.lastNight?.rhr.map { "\(Int($0.rounded()))" } ?? "—", P)
            statTile("Moyenne du jour", engine.todayLoad?.hrAvg.map { "\(Int($0.rounded()))" } ?? "—", P)
        }
    }

    private func statTile(_ title: String, _ value: String, _ P: [SIMD3<Double>]) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.system(size: 30, weight: .thin, design: .serif)).foregroundStyle(.white)
            Text(title).font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .worldCard(P[1])
    }

    private func nectar(_ r: NectarReading?, _ P: [SIMD3<Double>]) -> some View {
        let lvl = r?.level ?? 0.2
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Nectar du cœur").font(.system(size: 18, weight: .light, design: .serif)).foregroundStyle(.white)
                Spacer()
                Text(NectarGrade.names[NectarGrade.grade(lvl)]).font(.system(size: 13, weight: .medium)).foregroundStyle(Color(red: 1, green: 0.85, blue: 0.55))
            }
            SapCapsule(level: lvl, pal: P).frame(height: 70)
            Text(r.map { "\($0.value) · \($0.detail)" } ?? "Porte la ceinture une nuit pour distiller ce nectar.")
                .font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.75))
            Text("Il se distille avec un cœur calme la nuit et qui redescend vite après l'effort. Penche le téléphone : il coule.")
                .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.55))
        }
        .worldCard(P[1])
    }

    private func averages(_ P: [SIMD3<Double>]) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                ForEach([(7, "7 j"), (30, "1 mois"), (90, "3 mois"), (180, "6 mois"), (365, "1 an")], id: \.0) { d, label in
                    Button { withAnimation(.spring(response: 0.35)) { days = d } } label: {
                        Text(label).font(.system(size: 12, weight: days == d ? .semibold : .light))
                            .foregroundStyle(.white.opacity(days == d ? 1 : 0.65))
                            .padding(.vertical, 7).frame(maxWidth: .infinity)
                            .background(Capsule().fill(days == d ? wcol(P[1], 0.45) : .white.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                }
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(BreathSituation.allCases) { s in
                    let on = s == situation
                    Button { withAnimation(.spring(response: 0.35)) { situation = s } } label: {
                        VStack(spacing: 3) {
                            Text(store.heartAverage(s, days: days).map { "\(Int($0.rounded()))" } ?? "—")
                                .font(.system(size: 28, weight: .thin, design: .serif)).foregroundStyle(.white)
                            Text(s.title).font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.75))
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(on ? wcol(P[1], 0.35) : .white.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? wcol(wmix(P[1], wWhite, 0.4), 0.8) : .white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .sensoryFeedback(.selection, trigger: situation)
            TierSpine(scale: .heart(situation), value: store.heartAverage(situation, days: days), tint: P[1]).id(situation)
        }
        .worldCard(P[1])
    }

    private func hrr(_ P: [SIMD3<Double>]) -> some View {
        let r = Recovery.hrr1(loads: engine.loads)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(r.map { String(format: "%.0f", $0.median) } ?? "—").font(.system(size: 40, weight: .thin, design: .serif)).foregroundStyle(.white)
                Text("bpm perdus en 1 min").font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7))
            }
            TierSpine(scale: .hrr, value: r?.median, tint: P[3])
            Text(r != nil ? "Médiane de tes \(r!.count) dernières séances. Arrête-toi vraiment après l'effort, respire lentement par le nez : la zone 2 et le sommeil font monter ce chiffre."
                 : "Mesurée automatiquement à la fin de chaque séance détectée, si tu gardes la ceinture et que tu t'arrêtes.")
                .font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7))
        }
        .worldCard(P[3])
    }

    private func curves(_ P: [SIMD3<Double>]) -> some View {
        let defs = Metrics.catalog(engine: engine, tests: tests)
        let rhr = engine.nights.suffix(30).compactMap { $0.rhr }
        let day = engine.loads.suffix(30).compactMap { $0.hrAvg }
        return VStack(spacing: 12) {
            if let d = defs.first(where: { $0.id == "rhr" }) {
                NavigationLink { WorldMetricView(def: d, theme: th) } label: { WorldCurve(title: "Cœur au repos", values: rhr, unit: "bpm", tint: P[1]).worldCard(P[1]) }
                    .buttonStyle(.plain)
            }
            if let d = defs.first(where: { $0.id == "hr" }) {
                NavigationLink { WorldMetricView(def: d, theme: th) } label: { WorldCurve(title: "Fréquence moyenne du jour", values: day, unit: "bpm", tint: P[2]).worldCard(P[2]) }
                    .buttonStyle(.plain)
            }
            NavigationLink { WorldVitalsView(theme: th) } label: {
                HStack {
                    Image(systemName: "cross.case").foregroundStyle(.white.opacity(0.8))
                    Text("Signes vitaux de la nuit").font(.system(size: 15, design: .serif)).foregroundStyle(.white)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                }
                .worldCard(P[0])
            }
            .buttonStyle(.plain)
        }
    }
}
