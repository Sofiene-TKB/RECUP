import SwiftUI
import CoreMotion
import CoreImage

// MARK: - The themes set around the eye

struct IrisTheme {
    let name: String
    let kind: ThemeKind
    /// deep, main, light, accent (0…255)
    let pal: [SIMD3<Double>]
}

enum IrisThemes {
    static let all: [IrisTheme] = [
        IrisTheme(name: "Sommeil", kind: .sleep, pal: [SIMD3(30, 22, 110), SIMD3(118, 80, 240), SIMD3(60, 196, 255), SIMD3(255, 120, 224)]),
        IrisTheme(name: "Nerfs", kind: .recovery, pal: [SIMD3(6, 64, 78), SIMD3(24, 200, 186), SIMD3(130, 255, 214), SIMD3(80, 140, 255)]),
        IrisTheme(name: "Physique", kind: .effort, pal: [SIMD3(96, 18, 8), SIMD3(255, 108, 36), SIMD3(255, 56, 140), SIMD3(255, 212, 90)]),
        IrisTheme(name: "Cœur", kind: .heart, pal: [SIMD3(86, 4, 40), SIMD3(255, 36, 122), SIMD3(255, 112, 88), SIMD3(176, 60, 255)]),
        IrisTheme(name: "Souffle", kind: .breath, pal: [SIMD3(16, 56, 112), SIMD3(76, 198, 255), SIMD3(214, 242, 255), SIMD3(150, 118, 255)]),
        IrisTheme(name: "Nutrition", kind: .nutrition, pal: [SIMD3(26, 68, 16), SIMD3(160, 224, 36), SIMD3(255, 206, 52), SIMD3(36, 200, 160)]),
        IrisTheme(name: "Performance", kind: .performance, pal: [SIMD3(72, 22, 18), SIMD3(236, 118, 56), SIMD3(204, 56, 164), SIMD3(255, 190, 116)])
    ]
}

private func mixv(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }
private func col(_ v: SIMD3<Double>, _ a: Double = 1) -> Color { Color(red: v.x / 255, green: v.y / 255, blue: v.z / 255).opacity(a) }
private func ucol(_ v: SIMD3<Double>, _ a: Double = 1) -> UIColor { UIColor(red: v.x / 255, green: v.y / 255, blue: v.z / 255, alpha: a) }
private let white3 = SIMD3<Double>(255, 255, 255)
private let black3 = SIMD3<Double>(0, 0, 0)
private let ink3 = SIMD3<Double>(64, 54, 62)

struct IrisRandom {
    var s: UInt64
    mutating func next() -> Double {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return Double((s >> 33) & 0xFFFFFF) / Double(0x1000000)
    }
}

// MARK: - Geometry, from the screen width

struct IrisLayout {
    let k: CGFloat
    let c: CGPoint
    let ri: CGFloat, rp: CGFloat, bi: CGFloat, bo: CGFloat
    var bm: CGFloat { (bi + bo) / 2 }
    let cap: CGRect
    init(_ size: CGSize) {
        k = min(size.width / 340, size.height / 720)
        c = CGPoint(x: size.width / 2, y: size.height * 0.60)
        ri = 122 * k; rp = 50 * k; bi = ri + 12 * k; bo = ri + 42 * k
        let cw: CGFloat = 300 * k, ch: CGFloat = 100 * k
        cap = CGRect(x: size.width / 2 - cw / 2, y: size.height * 0.205 - ch / 2, width: cw, height: ch)
    }
}

// MARK: - Pictures drawn once: the iris of each theme, the bezel, the background

final class IrisArt {
    static let shared = IrisArt()
    private var iris: [Int: UIImage] = [:]
    private(set) var bezel: UIImage?
    private(set) var backdrop: UIImage?
    private var preparedFor: CGFloat = 0
    private var working = false
    private let lock = NSLock()

    func image(_ i: Int) -> UIImage? { lock.lock(); defer { lock.unlock() }; return iris[i] }

    /// Draws everything in the background; the theme on display first
    func prepare(_ L: IrisLayout, size: CGSize, first: Int) {
        guard L.ri > 10 else { return }
        if abs(preparedFor - L.ri) < 1 || working { return }
        working = true
        let ri = L.ri, rp = L.rp, bi = L.bi, bo = L.bo, k = L.k, c = L.c
        DispatchQueue.global(qos: .userInitiated).async {
            let bz = IrisArt.makeBezel(bi: bi, bo: bo, k: k)
            let bd = IrisArt.makeBackdrop(size: size, center: c, from: bo + 14 * k)
            self.lock.lock(); self.bezel = bz; self.backdrop = bd; self.iris = [:]; self.lock.unlock()
            let order = [first] + (0..<IrisThemes.all.count).filter { $0 != first }
            for i in order {
                let img = IrisArt.makeIris(IrisThemes.all[i], ri: ri, rp: rp)
                self.lock.lock(); self.iris[i] = img; self.lock.unlock()
            }
            DispatchQueue.main.async { self.preparedFor = ri; self.working = false }
        }
    }

    static func makeIris(_ th: IrisTheme, ri: CGFloat, rp: CGFloat) -> UIImage {
        let side = ri * 2.7
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 3
        let P = th.pal
        var r = IrisRandom(s: 1234)
        let sharp = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt).image { ctx in
            let g = ctx.cgContext
            let o = CGPoint(x: side / 2, y: side / 2)
            let space = CGColorSpaceCreateDeviceRGB()
            func grad(_ cols: [UIColor], _ locs: [CGFloat]) -> CGGradient {
                CGGradient(colorsSpace: space, colors: cols.map { $0.cgColor } as CFArray, locations: locs)!
            }
            // glow spreading out of the iris
            g.drawRadialGradient(grad([ucol(P[1], 0.9), ucol(mixv(P[2], white3, 0.3), 0.55), ucol(mixv(P[2], white3, 0.6), 0)], [0, 0.45, 1]),
                                 startCenter: o, startRadius: ri * 0.7, endCenter: o, endRadius: side / 2, options: [])
            // body of the iris
            g.saveGState()
            g.addEllipse(in: CGRect(x: o.x - ri, y: o.y - ri, width: ri * 2, height: ri * 2)); g.clip()
            g.drawRadialGradient(grad([ucol(P[0]), ucol(mixv(P[0], P[1], 0.45)), ucol(mixv(P[1], P[2], 0.4))], [0, 0.5, 1]),
                                 startCenter: o, startRadius: rp, endCenter: o, endRadius: ri, options: [])
            g.restoreGState()
            func ang(_ a: Double) -> Double { 0.5 + 0.5 * sin(a * 3 + 1.3) * cos(a * 2 - 0.4) }
            g.setLineCap(.round)
            g.setBlendMode(.plusLighter)
            // thousands of fine fibres, blending into light
            for _ in 0..<4200 {
                let a = r.next() * .pi * 2, m = ang(a)
                let r1 = Double(rp) + 3 + r.next() * 8
                let r2 = r1 + (Double(ri) * 1.08 - r1) * (0.35 + 0.65 * r.next())
                let cl = mixv(mixv(P[1], P[2], m), P[3], pow(r.next(), 3))
                let wob = (r.next() - 0.5) * 0.06
                g.setStrokeColor(ucol(cl, 0.07 + 0.1 * r.next()).cgColor)
                g.setLineWidth(0.3 + r.next() * 0.8)
                g.move(to: CGPoint(x: o.x + cos(a) * r1, y: o.y + sin(a) * r1))
                g.addQuadCurve(to: CGPoint(x: o.x + cos(a) * r2, y: o.y + sin(a) * r2),
                               control: CGPoint(x: o.x + cos(a + wob) * (r1 + r2) / 2, y: o.y + sin(a + wob) * (r1 + r2) / 2))
                g.strokePath()
            }
            for _ in 0..<700 {
                let a = r.next() * .pi * 2, m = ang(a)
                let r1 = Double(rp) + 14 + r.next() * 20
                let r2 = r1 + (Double(ri) - r1) * (0.4 + 0.6 * r.next())
                g.setStrokeColor(ucol(mixv(mixv(P[2], white3, 0.35), P[3], m * 0.5), 0.22).cgColor)
                g.setLineWidth(0.5 + r.next() * 0.7)
                g.move(to: CGPoint(x: o.x + cos(a) * r1, y: o.y + sin(a) * r1))
                g.addLine(to: CGPoint(x: o.x + cos(a) * r2, y: o.y + sin(a) * r2))
                g.strokePath()
            }
            // dark veins
            g.setBlendMode(.normal)
            for _ in 0..<260 {
                let a = r.next() * .pi * 2
                let r1 = Double(rp) + 6 + r.next() * 30, len = 8 + r.next() * 40
                g.setStrokeColor(ucol(P[0], 0.25 + 0.25 * r.next()).cgColor)
                g.setLineWidth(0.6 + r.next() * 1.4)
                g.move(to: CGPoint(x: o.x + cos(a) * r1, y: o.y + sin(a) * r1))
                let a2 = a + (r.next() - 0.5) * 0.05
                g.addLine(to: CGPoint(x: o.x + cos(a2) * (r1 + len), y: o.y + sin(a2) * (r1 + len)))
                g.strokePath()
            }
            // darkness around the pupil, and a soft rim at the edge
            g.drawRadialGradient(grad([ucol(mixv(P[0], black3, 0.6), 0.95), ucol(P[0], 0)], [0, 1]),
                                 startCenter: o, startRadius: rp, endCenter: o, endRadius: rp + 26 * (ri / 122), options: [])
            g.drawRadialGradient(grad([ucol(P[0], 0), ucol(mixv(P[0], P[1], 0.3), 0.45), ucol(P[0], 0)], [0, 0.5, 1]),
                                 startCenter: o, startRadius: ri * 0.86, endCenter: o, endRadius: ri * 1.1, options: [])
        }
        // depth of field: sharp in the middle, soft towards the edge
        guard let cg = sharp.cgImage else { return sharp }
        let ci = CIImage(cgImage: cg)
        let ext = ci.extent
        let sc = CGFloat(cg.width) / side
        let blurred = ci.clampedToExtent().applyingGaussianBlur(sigma: Double(3 * sc)).cropped(to: ext)
        let mask = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": CIVector(x: ext.midX, y: ext.midY),
            "inputRadius0": ri * 0.75 * sc, "inputRadius1": ri * 1.05 * sc,
            "inputColor0": CIColor.white, "inputColor1": CIColor.black
        ])?.outputImage?.cropped(to: ext)
        guard let m = mask else { return sharp }
        let out = ci.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: blurred, kCIInputMaskImageKey: m])
        guard let res = CIContext().createCGImage(out, from: ext) else { return sharp }
        return UIImage(cgImage: res, scale: sc, orientation: .up)
    }

    static func makeBezel(bi: CGFloat, bo: CGFloat, k: CGFloat) -> UIImage {
        let side = bo * 2 + 8
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 3
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt).image { ctx in
            let g = ctx.cgContext
            let o = CGPoint(x: side / 2, y: side / 2)
            let bm = (bi + bo) / 2
            func metal(_ a: Double) -> SIMD3<Double> {
                let l = 0.5 + 0.5 * cos(a + 2.3), l2 = pow(0.5 + 0.5 * cos(2 * a + 0.6), 6)
                return mixv(mixv(SIMD3(168, 146, 118), SIMD3(246, 234, 214), l), white3, l2 * 0.8)
            }
            let steps = 720
            for i in 0..<steps {
                let a = Double(i) / Double(steps) * .pi * 2
                let m = metal(a)
                g.setStrokeColor(ucol(m).cgColor); g.setLineWidth(bo - bi)
                g.addArc(center: o, radius: bm, startAngle: a, endAngle: a + .pi * 2 / Double(steps) + 0.004, clockwise: false); g.strokePath()
                g.setStrokeColor(ucol(mixv(m, white3, 0.5), 0.9).cgColor); g.setLineWidth(1.6)
                g.addArc(center: o, radius: bo - 1, startAngle: a, endAngle: a + 0.01, clockwise: false); g.strokePath()
                g.setStrokeColor(ucol(mixv(m, SIMD3(90, 70, 60), 0.5), 0.8).cgColor); g.setLineWidth(1.4)
                g.addArc(center: o, radius: bi + 1, startAngle: a, endAngle: a + 0.01, clockwise: false); g.strokePath()
            }
            // names engraved next to each stone, all facing out, upright when they reach the top
            let n = IrisThemes.all.count, span = .pi * 2 / Double(n)
            let font = UIFont.systemFont(ofSize: 10 * k, weight: .semibold)
            for (i, th) in IrisThemes.all.enumerated() {
                let ac = -Double.pi / 2 + Double(i) * span + span * 0.5
                let chars = th.name.map { String($0) }
                let widths = chars.map { ($0 as NSString).size(withAttributes: [.font: font]).width }
                var ang = ac - Double(widths.reduce(0, +)) / 2 / Double(bm)
                for (j, ch) in chars.enumerated() {
                    let w = widths[j]
                    let a = ang + Double(w) / 2 / Double(bm)
                    g.saveGState()
                    g.translateBy(x: o.x + bm * cos(a), y: o.y + bm * sin(a))
                    g.rotate(by: a + .pi / 2)
                    let sz = (ch as NSString).size(withAttributes: [.font: font])
                    (ch as NSString).draw(at: CGPoint(x: -sz.width / 2, y: -sz.height / 2 + 0.7),
                                          withAttributes: [.font: font, .foregroundColor: UIColor.white.withAlphaComponent(0.85)])
                    (ch as NSString).draw(at: CGPoint(x: -sz.width / 2, y: -sz.height / 2),
                                          withAttributes: [.font: font, .foregroundColor: UIColor(red: 0.27, green: 0.21, blue: 0.17, alpha: 0.9)])
                    g.restoreGState()
                    ang += Double(w) / Double(bm)
                }
            }
        }
    }

    static func makeBackdrop(size: CGSize, center: CGPoint, from r0: CGFloat) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 2
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            let g = ctx.cgContext
            let space = CGColorSpaceCreateDeviceRGB()
            let gr = CGGradient(colorsSpace: space, colors: [UIColor(red: 0.985, green: 0.976, blue: 0.972, alpha: 1).cgColor,
                                                             UIColor(red: 0.92, green: 0.9, blue: 0.925, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
            g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            var r = IrisRandom(s: 99)
            g.setLineWidth(0.6)
            for i in 0..<360 {
                let a = Double(i) / 360 * .pi * 2
                g.setStrokeColor(UIColor(red: 0.59, green: 0.55, blue: 0.63, alpha: 0.03 + 0.03 * r.next()).cgColor)
                g.move(to: CGPoint(x: center.x + cos(a) * r0, y: center.y + sin(a) * r0))
                g.addLine(to: CGPoint(x: center.x + cos(a) * 1400, y: center.y + sin(a) * 1400))
                g.strokePath()
            }
        }
    }
}

// MARK: - Everything that moves: the bezel, the change of theme, the sap

final class IrisModel {
    // bezel
    var bez = 0.0, bezV = 0.0, snap: Double?
    var mode = 0                 // 0 none, 1 bezel, 2 elsewhere
    var lastAngle = 0.0
    // themes
    var cur = 0, prev = 0, trStart = -10.0
    struct Spark { var x, y, vx, vy, sw, life, size: Double; var c: SIMD3<Double> }
    var burst: [Spark] = []
    struct Glint { var a, r, s, p, f: Double }
    var glints: [Glint] = []
    // sap: thickness of the film along the capsule
    var h: [Double] = []
    var q: [Double] = []
    var u: [Double] = []
    var specks: [(u: Double, f: Double, p: Double)] = []
    var seededFill = -1.0
    // motion
    var tiltS = 0.0
    var last: Double?
    let haptic = UISelectionFeedbackGenerator()
    let orb = NectarOrb()
    let capOrb = NectarOrb()
    var shownLevel = 0.5
    var bokeh: [(x: Double, y: Double, r: Double, z: Double, c: Int)] = []

    init() {
        var r = IrisRandom(s: 7)
        for i in 0..<220 {
            let ring = i < 150
            let a: Double = r.next() * Double.pi * 2
            let u: Double = r.next()
            let rad: Double = ring ? 1 + u * u * 12 : 14 + u * 72
            let sz: Double = 0.4 + r.next() * 1.2
            let ph: Double = r.next() * 6
            let fr: Double = 0.5 + r.next() * 2
            glints.append(Glint(a: a, r: rad, s: sz, p: ph, f: fr))
        }
        for _ in 0..<90 { specks.append((u: r.next(), f: r.next(), p: r.next() * 6)) }
        for _ in 0..<22 { bokeh.append((x: r.next(), y: r.next(), r: 14 + r.next() * 56, z: r.next(), c: Int(r.next() * 4))) }
    }

    func startMotion() { MotionHub.shared.start() }
    func stopMotion() { MotionHub.shared.stop() }

    var span: Double { .pi * 2 / Double(IrisThemes.all.count) }
    var selected: Int { let n = IrisThemes.all.count; let k = Int((-bez / span).rounded()); return ((k % n) + n) % n }

    /// One frame of everything
    func step(_ now: Double, fill: Double, cells: Int, capH: Double, k: Double) {
        let dt = min(0.05, max(0.001, now - (last ?? now - 1.0 / 60)))
        last = now
        let f = dt * 60
        // bezel: inertia, then it settles on the nearest stone
        if mode != 1 {
            if let s = snap {
                bezV += (s - bez) * 0.08 * f; bezV *= pow(0.72, f); bez += bezV * f
                if abs(s - bez) < 0.001 && abs(bezV) < 0.001 { bez = s; snap = nil }
            } else {
                bez += bezV * f; bezV *= pow(0.93, f)
                if abs(bezV) < 0.01 { bezV += ((bez / span).rounded() * span - bez) * 0.12 * f; bezV *= pow(0.7, f) }
            }
        }
        // a new theme reaches the index: the ink of its colour spreads out of the pupil
        let s = selected
        if s != cur {
            prev = cur; cur = s; trStart = now
            haptic.selectionChanged()
            let P = IrisThemes.all[cur].pal
            burst.removeAll()
            for _ in 0..<170 {
                let a = Double.random(in: 0..<(.pi * 2)), sp = (40 + Double.random(in: 0..<170)) * k
                burst.append(Spark(x: cos(a) * 54 * k, y: sin(a) * 54 * k, vx: cos(a) * sp, vy: sin(a) * sp, sw: Double.random(in: -1...1),
                                   life: 1, size: 0.6 + Double.random(in: 0..<1.6),
                                   c: Bool.random() ? SIMD3(255, 214, 120) : mixv(P[2], white3, 0.3)))
            }
        }
        for i in burst.indices {
            burst[i].life -= dt / 1.3
            let a = atan2(burst[i].vy, burst[i].vx) + burst[i].sw * dt
            let sp = hypot(burst[i].vx, burst[i].vy) * pow(0.985, f)
            burst[i].vx = cos(a) * sp; burst[i].vy = sin(a) * sp
            burst[i].x += burst[i].vx * dt; burst[i].y += burst[i].vy * dt
        }
        capOrb.step(now, tilt: 0, pulse: 0)
    }
}

// MARK: - Home

enum IrisRoute: Hashable {
    case theme(ThemeKind)
    case distillery
    case themes
    case program(UUID)
}

struct IrisHome: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    @State private var path: [IrisRoute] = []
    @State private var model = IrisModel()
    @State private var start: CGPoint?
    @State private var showBelt = false
    @State private var moved: CGFloat = 0

    struct Shown { var big: String; var small: String; var level: Double }

    var body: some View {
        let shown: [Shown] = IrisThemes.all.map { shownValue($0.kind) }
        let score = engine.todayCharge?.score
        let fill = (score ?? 35) / 100
        let phrase = phraseFor(score)
        return NavigationStack(path: $path) {
            GeometryReader { geo in
                let L = IrisLayout(geo.size)
                TimelineView(.animation) { tl in
                    Canvas { ctx, size in
                        let now = tl.date.timeIntervalSinceReferenceDate
                        model.step(now, fill: fill, cells: 110, capH: Double(L.cap.height), k: Double(L.k))
                        draw(&ctx, size: size, L: L, now: now, shown: shown, score: score, fill: fill, phrase: phrase)
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in drag(v, L) }.onEnded { v in end(v, L) })
                .overlay(alignment: .top) { HomeTopBar(k: L.k, showBelt: $showBelt).padding(.top, 6) }
                .overlay(alignment: .bottom) {
                    VStack(spacing: 8) {
                        PinnedOnHome(k: L.k) { id in path.append(.program(id)) }
                        Text("glisser vers le haut  ·  thèmes").font(.system(size: 11 * L.k)).foregroundStyle(col(ink3, 0.42))
                    }
                    .padding(.bottom, 8)
                }
                .onAppear { IrisArt.shared.prepare(L, size: geo.size, first: model.selected); model.startMotion() }
                .onChange(of: geo.size) { _, s in IrisArt.shared.prepare(IrisLayout(s), size: s, first: model.selected) }
            }
            .background(Color(red: 0.97, green: 0.96, blue: 0.96).ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .statusBarHidden(true)
            .onDisappear { model.stopMotion() }
            .sheet(isPresented: $showBelt) { HomeBeltSheet().presentationDetents([.medium, .large]) }
            .navigationDestination(for: IrisRoute.self) { r in
                switch r {
                case .theme(let k): ThemePage(kind: k)
                case .distillery: DistilleryPage()
                case .themes: ThemesIndex()
                case .program(let id): ProgramDetailView(id: id)
                }
            }
            .onAppear { BreathStore.shared.refresh(nights: engine.nights); saveSiri(score: score, phrase: phrase) }
        }
    }

    // MARK: data

    private func shownValue(_ k: ThemeKind) -> Shown {
        if k == .recovery {
            guard let rm = engine.lastNight?.rmssd else { return Shown(big: "—", small: "VFC de la nuit", level: 0.3) }
            if let mean = engine.hrvNormalMean, mean > 0 {
                let d = (rm / mean - 1) * 100
                return Shown(big: "\(Int(rm.rounded())) ms", small: String(format: "VFC · %+.0f %%", d), level: max(0, min(1, 0.55 + d / 40)))
            }
            return Shown(big: "\(Int(rm.rounded())) ms", small: "VFC de la nuit", level: 0.5)
        }
        guard let r = NectarLab.reading(k, engine: engine, tests: tests, logs: logs, polar: polar) else {
            return Shown(big: "—", small: "pas encore mesuré", level: 0.25)
        }
        return Shown(big: r.value, small: r.detail, level: r.level)
    }

    private func saveSiri(score: Double?, phrase: String) {
        var sleep: String?
        if let n = engine.lastNight, n.found {
            sleep = "Tu as dormi \(Fmt.hours(Double(n.asleepMin) / 60))" + (n.sleepScore.map { ", score \($0)" } ?? "") + (n.rhr.map { ", cœur au repos \(Int($0.rounded())) bpm" } ?? "") + "."
        }
        var nerves: String?
        if let rm = engine.lastNight?.rmssd, let m = engine.hrvNormalMean, m > 0 {
            let b = 0.55 + (rm / m - 1) * 1.6
            nerves = (b > 0.62 ? "Tu es plutôt en parasympathique : ton corps récupère bien." : b < 0.4 ? "Tu es plutôt en sympathique : fais trois minutes de respiration lente pour revenir au calme." : "Ton système nerveux est équilibré.") + String(format: " VFC de la nuit : %.0f millisecondes.", rm)
        }
        SiriSnapshot.save(score: score, phrase: phrase, sleep: sleep, nerves: nerves)
    }

    private func phraseFor(_ s: Double?) -> String {
        guard let s else { return "porte la ceinture cette nuit pour ton premier nectar" }
        if s > 85 { return "tout est réuni pour te dépasser" }
        if s > 70 { return "nuit pleine, nerfs reposés : prêt à forcer" }
        if s > 50 { return "en forme : séance modérée conseillée" }
        if s > 30 { return "priorité à la récupération" }
        return "journée calme recommandée"
    }

    // MARK: touch

    private func drag(_ v: DragGesture.Value, _ L: IrisLayout) {
        if start == nil {
            start = v.startLocation; moved = 0
            let d = hypot(v.startLocation.x - L.c.x, v.startLocation.y - L.c.y)
            model.mode = (d > L.bi - 8 && d < L.bo + 12) ? 1 : 2
            model.lastAngle = atan2(Double(v.startLocation.y - L.c.y), Double(v.startLocation.x - L.c.x))
            model.bezV = 0; model.snap = nil
        }
        moved = max(moved, hypot(v.translation.width, v.translation.height))
        if model.mode == 1 {
            let a = atan2(Double(v.location.y - L.c.y), Double(v.location.x - L.c.x))
            var da = a - model.lastAngle
            if da > .pi { da -= .pi * 2 }
            if da < -.pi { da += .pi * 2 }
            model.bez += da; model.bezV = da; model.lastAngle = a
        }
    }

    private func end(_ v: DragGesture.Value, _ L: IrisLayout) {
        defer { start = nil; model.mode = 0 }
        if model.mode == 2 && v.translation.height < -70 && abs(v.translation.width) < 90 {
            path.append(.themes); return
        }
        guard moved < 8 else { return }
        let p = v.location
        if hypot(p.x - L.c.x, p.y - L.c.y) < L.rp {
            path.append(.theme(IrisThemes.all[model.cur].kind)); return
        }
        if L.cap.insetBy(dx: -6, dy: -6).contains(p) { path.append(.distillery); return }
        let n = IrisThemes.all.count
        for i in 0..<n {
            let a = -Double.pi / 2 + Double(i) * model.span + model.bez
            if hypot(Double(p.x - L.c.x) - cos(a) * Double(L.bm), Double(p.y - L.c.y) - sin(a) * Double(L.bm)) < 16 * Double(L.k) {
                var tg = -Double(i) * model.span
                while tg - model.bez > .pi { tg -= .pi * 2 }
                while model.bez - tg > .pi { tg += .pi * 2 }
                model.snap = tg
            }
        }
    }

    // MARK: drawing

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, L: IrisLayout, now: Double,
                      shown: [Shown], score: Double?, fill: Double, phrase: String) {
        let art = IrisArt.shared
        let k = L.k, c = L.c
        let tr = min(1, (now - model.trStart) / 1.6)
        let e = 1 - pow(1 - tr, 3)
        let Pc = IrisThemes.all[model.cur].pal, Pp = IrisThemes.all[model.prev].pal
        // backdrop and the glow of the theme
        if let bd = art.backdrop { ctx.draw(Image(uiImage: bd), in: CGRect(origin: .zero, size: size)) }
        let amb = mixv(Pp[2], Pc[2], e)
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [col(mixv(amb, white3, 0.35), 0.55), col(amb, 0)]), center: c, startRadius: L.bo * 0.6, endRadius: 420 * k))
        // depth: soft lights floating in front of the backdrop, sliding when you lean the phone
        var bk = ctx
        let lx = MotionHub.shared.leanX, ly = MotionHub.shared.leanY
        for o in model.bokeh {
            let depth = 0.4 + o.z
            let x = o.x * Double(size.width) - lx * 46 * depth
            let y = o.y * Double(size.height) - ly * 34 * depth + sin(now * 0.15 + o.x * 6) * 8
            let rr = o.r * Double(k) * (0.7 + o.z * 0.6)
            let pc = mixv(Pp[o.c], Pc[o.c], e)
            bk.fill(Path(ellipseIn: CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2)),
                    with: .radialGradient(Gradient(colors: [col(mixv(pc, white3, 0.5), 0.22), col(mixv(pc, white3, 0.6), 0.08), col(pc, 0)]),
                                          center: CGPoint(x: x, y: y), startRadius: 0, endRadius: rr))
        }
        // the phrase, engraved in an arc above the eye
        arcText(&ctx, phrase, center: c, r: L.bo + 16 * k, around: -.pi / 2, font: .system(size: 14 * k, design: .serif).italic(), color: col(ink3, 0.8))
        // iris: the new colour spreads out of the pupil like ink
        let rot = now.truncatingRemainder(dividingBy: 10000) * 0.012
        let side = L.ri * 2.7
        let irisRect = CGRect(x: -side / 2, y: -side / 2, width: side, height: side)
        ctx.drawLayer { lay in
            lay.clip(to: Path(ellipseIn: CGRect(x: c.x - L.bi, y: c.y - L.bi, width: L.bi * 2, height: L.bi * 2)))
            if let im = (tr < 1 ? art.image(model.prev) : nil) ?? art.image(model.cur) ?? art.image(model.prev) {
                var l2 = lay
                l2.translateBy(x: c.x, y: c.y); l2.rotate(by: .radians(rot))
                l2.draw(Image(uiImage: im), in: irisRect)
            }
            if tr < 1 {
                var front = Path()
                for i in 0...160 {
                    let a = Double(i) / 160 * .pi * 2
                    let rr = (Double(L.rp) - 4 + Double(L.bi + 30 * k - L.rp) * e) * (1 + 0.16 * sin(a * 5 + tr * 7) + 0.09 * sin(a * 11 - tr * 5) + 0.05 * sin(a * 23 + tr * 9))
                    let pt = CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
                    if i == 0 { front.move(to: pt) } else { front.addLine(to: pt) }
                }
                front.closeSubpath()
                if let im = art.image(model.cur) {
                    var l3 = lay
                    l3.clip(to: front)
                    l3.translateBy(x: c.x, y: c.y); l3.rotate(by: .radians(rot + (1 - e) * 0.9))
                    l3.draw(Image(uiImage: im), in: irisRect)
                }
                var gl = lay
                gl.blendMode = .plusLighter
                gl.addFilter(.shadow(color: col(Pc[3]), radius: 10 * k))
                gl.stroke(front, with: .color(col(mixv(Pc[2], white3, 0.4), 0.7 * (1 - tr))), lineWidth: (10 * (1 - tr) + 2) * k)
            }
            // gold glitter around the pupil, and the burst of a change
            var gg = lay
            gg.blendMode = .plusLighter
            for g in model.glints {
                let a = g.a + rot
                let tw = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(now * g.f + g.p), 3)
                let rr = Double(L.rp) + g.r * Double(k), sz = g.s * (0.6 + 0.6 * tw) * Double(k)
                let p = CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
                gg.fill(Path(ellipseIn: CGRect(x: p.x - sz, y: p.y - sz, width: sz * 2, height: sz * 2)),
                        with: .color(Color(red: 1, green: (200 + 40 * tw) / 255, blue: (120 + 60 * tw) / 255).opacity(tw)))
            }
            for b in model.burst where b.life > 0 {
                let sz = (b.size * b.life + 0.3) * Double(k)
                gg.fill(Path(ellipseIn: CGRect(x: c.x + b.x - sz, y: c.y + b.y - sz, width: sz * 2, height: sz * 2)),
                        with: .color(col(b.c, b.life)))
            }
        }
        // pupil: the nectar of the selected theme, liquid, level with the world
        model.shownLevel += (shown[model.cur].level - model.shownLevel) * 0.06
        let palMix = (0..<4).map { mixv(Pp[$0], Pc[$0], e) }
        let pr2 = CGRect(x: c.x - L.rp, y: c.y - L.rp, width: L.rp * 2, height: L.rp * 2)
        ctx.fill(Path(ellipseIn: pr2), with: .radialGradient(Gradient(colors: [col(mixv(palMix[0], black3, 0.55)), Color(red: 0.02, green: 0.01, blue: 0.03)]),
                                                             center: c, startRadius: 0, endRadius: L.rp))
        let kind = IrisThemes.all[model.cur].kind
        var vl = ctx
        vl.opacity = min(1, 0.25 + tr * 1.5)
        model.orb.draw(&vl, c: c, r: L.rp * 0.82, level: model.shownLevel, pal: palMix, now: now, glow: 0.7,
                       shape: NectarVessel.shape(kind), key: NectarVessel.key(kind))
        ctx.stroke(Path(ellipseIn: pr2), with: .color(.white.opacity(0.25)), lineWidth: 1)
        let sh = shown[model.cur]
        var tx = ctx
        tx.opacity = min(1, tr * 2)
        tx.addFilter(.shadow(color: .black.opacity(0.6), radius: 4 * k))
        tx.draw(Text(IrisThemes.all[model.cur].name).font(.system(size: 11 * k, weight: .medium)).foregroundColor(col(mixv(Pc[2], white3, 0.4))),
                at: CGPoint(x: c.x, y: c.y - 20 * k))
        tx.draw(Text(sh.big).font(.system(size: (sh.big.count > 6 ? 22 : 28) * k, weight: .light, design: .serif)).foregroundColor(.white),
                at: CGPoint(x: c.x, y: c.y + 4 * k))
        tx.draw(Text(sh.small).font(.system(size: 9.5 * k)).foregroundColor(.white.opacity(0.75)),
                at: CGPoint(x: c.x, y: c.y + 24 * k))
        // bezel of precious metal with its stones
        if let bz = art.bezel {
            var bl = ctx
            bl.translateBy(x: c.x, y: c.y); bl.rotate(by: .radians(model.bez))
            let s = L.bo * 2 + 8
            bl.draw(Image(uiImage: bz), in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s))
        }
        var ring = Path()
        ring.addEllipse(in: CGRect(x: c.x - L.bo, y: c.y - L.bo, width: L.bo * 2, height: L.bo * 2))
        ring.addEllipse(in: CGRect(x: c.x - L.bi, y: c.y - L.bi, width: L.bi * 2, height: L.bi * 2))
        ctx.drawLayer { sw in
            sw.clip(to: ring, style: FillStyle(eoFill: true))
            for j in 0..<30 {
                let a = now.truncatingRemainder(dividingBy: 1000) * 0.5 + Double(j) * 0.012
                var p = Path()
                p.addArc(center: c, radius: L.bm, startAngle: .radians(a), endAngle: .radians(a + 0.014), clockwise: false)
                sw.stroke(p, with: .color(.white.opacity(0.55 * (1 - Double(j) / 30))), lineWidth: L.bo - L.bi)
            }
        }
        let sel = model.selected
        for i in 0..<IrisThemes.all.count {
            let a = -Double.pi / 2 + Double(i) * model.span + model.bez
            let p = CGPoint(x: c.x + cos(a) * L.bm, y: c.y + sin(a) * L.bm)
            gem(&ctx, at: p, r: (i == sel ? 8.5 : 7) * k, color: IrisThemes.all[i].pal[1], level: shown[i].level, on: i == sel, now: now, seed: Double(i))
        }
        var tri = Path()
        tri.move(to: CGPoint(x: c.x, y: c.y - L.bo - 1)); tri.addLine(to: CGPoint(x: c.x - 6 * k, y: c.y - L.bo - 11 * k)); tri.addLine(to: CGPoint(x: c.x + 6 * k, y: c.y - L.bo - 11 * k)); tri.closeSubpath()
        ctx.fill(tri, with: .color(.white)); ctx.stroke(tri, with: .color(Color(red: 0.47, green: 0.38, blue: 0.27).opacity(0.6)), lineWidth: 0.8)
        // the Nectar, a slow sap in a glass capsule
        capsule(&ctx, L: L, now: now, score: score, fill: fill)
    }

    private func gem(_ ctx: inout GraphicsContext, at p: CGPoint, r: CGFloat, color: SIMD3<Double>, level: Double, on: Bool, now: Double, seed: Double) {
        let collet = CGRect(x: p.x - r - 3, y: p.y - r - 3, width: (r + 3) * 2, height: (r + 3) * 2)
        ctx.fill(Path(ellipseIn: collet), with: .linearGradient(Gradient(colors: [Color(red: 1, green: 0.96, blue: 0.9), Color(red: 0.72, green: 0.6, blue: 0.46), Color(red: 0.94, green: 0.88, blue: 0.78)]),
                                                                 startPoint: CGPoint(x: collet.minX, y: collet.minY), endPoint: CGPoint(x: collet.maxX, y: collet.maxY)))
        ctx.drawLayer { gl in
            gl.addFilter(.shadow(color: col(color, 0.4 + 0.5 * level), radius: on ? 10 : 4))
            gl.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                    with: .radialGradient(Gradient(colors: [.white, col(mixv(color, white3, 0.4)), col(color), col(mixv(color, SIMD3(20, 10, 20), 0.4))]),
                                          center: CGPoint(x: p.x - r * 0.35, y: p.y - r * 0.4), startRadius: 1, endRadius: r))
        }
        var facets = Path()
        for j in 0..<8 {
            let a = Double(j) / 8 * .pi * 2
            facets.move(to: CGPoint(x: p.x + cos(a) * r * 0.42, y: p.y + sin(a) * r * 0.42))
            facets.addLine(to: CGPoint(x: p.x + cos(a) * r, y: p.y + sin(a) * r))
        }
        ctx.stroke(facets, with: .color(.white.opacity(0.55)), lineWidth: 0.5)
        for j in 0..<4 {
            let a = Double(j) * .pi / 2 + .pi / 4
            ctx.fill(Path(ellipseIn: CGRect(x: p.x + cos(a) * (r + 0.5) - 2, y: p.y + sin(a) * (r + 0.5) - 1.5, width: 4, height: 3)), with: .color(Color(red: 0.96, green: 0.9, blue: 0.81)))
        }
        let tw = pow(max(0, sin(now * 1.3 + seed * 2.1)), 30)
        if tw > 0.05 {
            var st = Path()
            st.move(to: CGPoint(x: p.x - r * 0.9, y: p.y - r * 0.3)); st.addLine(to: CGPoint(x: p.x + r * 0.3, y: p.y - r * 0.3))
            st.move(to: CGPoint(x: p.x - r * 0.3, y: p.y - r * 0.9)); st.addLine(to: CGPoint(x: p.x - r * 0.3, y: p.y + r * 0.3))
            ctx.stroke(st, with: .color(.white.opacity(tw)), lineWidth: 1)
        }
    }

    private func arcText(_ ctx: inout GraphicsContext, _ s: String, center: CGPoint, r: CGFloat, around: Double, font: Font, color: Color) {
        let chars = s.map { String($0) }
        let resolved = chars.map { ctx.resolve(Text($0).font(font).foregroundColor(color)) }
        let widths = resolved.map { $0.measure(in: CGSize(width: 200, height: 100)).width }
        var ang = around - Double(widths.reduce(0, +)) / 2 / Double(r)
        for (i, t) in resolved.enumerated() {
            let w = Double(widths[i])
            let a = ang + w / 2 / Double(r)
            var l = ctx
            l.translateBy(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
            l.rotate(by: .radians(a + .pi / 2))
            l.draw(t, at: .zero)
            ang += w / Double(r)
        }
    }

    /// The Nectar: a vial of glass held by two jewelled gold caps, the liquid alive inside, the score engraved in the glass
    private func capsule(_ ctx: inout GraphicsContext, L: IrisLayout, now: Double, score: Double?, fill: Double) {
        let k = L.k, R = L.cap
        let t = now.truncatingRemainder(dividingBy: 1000)
        let ink = Color(red: 0.25, green: 0.19, blue: 0.24)
        // colour of the global state: pearl, warming into gold as the nectar gets richer
        let q = max(0, min(1, (score ?? 35) / 100))
        let hue = t * 0.18
        let pearl = SIMD3<Double>(222 + 22 * sin(hue), 196 + 20 * sin(hue + 2.1), 226 + 22 * sin(hue + 4.2))
        let gold = SIMD3<Double>(255, 206, 120)
        let main = mixv(pearl, gold, q * 0.55)
        let nacre: [SIMD3<Double>] = [mixv(SIMD3(120, 96, 150), SIMD3(170, 110, 60), q * 0.5), main,
                                      SIMD3(255, 246, 250), SIMD3(150 + 60 * sin(hue + 1), 220, 255)]
        // shadow and caustic light thrown on the page
        ctx.fill(Path(ellipseIn: CGRect(x: R.midX - R.width * 0.46, y: R.maxY + 6 * k, width: R.width * 0.92, height: 16 * k)),
                 with: .radialGradient(Gradient(colors: [ink.opacity(0.22), ink.opacity(0)]), center: CGPoint(x: R.midX, y: R.maxY + 14 * k), startRadius: 0, endRadius: R.width * 0.46))
        var cst = ctx
        cst.blendMode = .plusLighter
        cst.fill(Path(ellipseIn: CGRect(x: R.midX - R.width * 0.3, y: R.maxY + 4 * k, width: R.width * 0.6, height: 10 * k)),
                 with: .radialGradient(Gradient(colors: [col(main, 0.5), col(main, 0)]), center: CGPoint(x: R.midX, y: R.maxY + 9 * k), startRadius: 0, endRadius: R.width * 0.3))
        // the glass body between the caps
        let capW = R.height * 0.42
        let body = CGRect(x: R.minX + capW * 0.55, y: R.minY, width: R.width - capW * 1.1, height: R.height)
        let rr = body.width / 2
        let aspect = body.height / body.width
        let unit = Path(roundedRect: CGRect(x: -1, y: -aspect, width: 2, height: aspect * 2), cornerRadius: aspect * 0.92)
        let outline = Path(roundedRect: body, cornerRadius: body.height * 0.46)
        ctx.drawLayer { g in
            g.addFilter(.shadow(color: col(main, 0.55), radius: 18 * k))
            g.fill(outline, with: .color(.white.opacity(0.35)))
        }
        model.capOrb.draw(&ctx, c: CGPoint(x: body.midX, y: body.midY), r: rr, level: fill, pal: nacre, now: now, glow: 0.3,
                          shape: unit, key: "home-vial-\(Int(aspect * 1000))", clearGlass: true)
        // engraved graduations along the bottom of the glass
        for i in 1..<10 {
            let x = body.minX + body.width * CGFloat(i) / 10
            var tk = Path()
            tk.move(to: CGPoint(x: x, y: body.maxY - 5 * k)); tk.addLine(to: CGPoint(x: x, y: body.maxY - (i == 5 ? 13 : 9) * k))
            ctx.stroke(tk, with: .color(.white.opacity(0.55)), lineWidth: 0.7)
        }
        // glass: thick walls, a long specular streak, a soft reflection underneath, a lit rim
        ctx.drawLayer { gl in
            gl.clip(to: outline)
            gl.stroke(outline, with: .color(.white.opacity(0.35)), lineWidth: 7 * k)
            let streak = Path(roundedRect: CGRect(x: body.minX + body.height * 0.35, y: body.minY + body.height * 0.13, width: body.width - body.height * 0.7, height: body.height * 0.1),
                              cornerRadius: body.height * 0.05)
            gl.fill(streak, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(0.9), .white.opacity(0.75), .white.opacity(0)]),
                                                  startPoint: CGPoint(x: body.minX, y: 0), endPoint: CGPoint(x: body.maxX, y: 0)))
            gl.fill(Path(roundedRect: CGRect(x: body.minX + body.height * 0.5, y: body.maxY - body.height * 0.2, width: body.width - body.height, height: body.height * 0.06),
                         cornerRadius: 2), with: .color(col(mixv(nacre[3], white3, 0.4), 0.45)))
            // a glint crossing the glass now and then
            let sweep = (t * 0.12).truncatingRemainder(dividingBy: 1)
            let gx = body.minX - 40 * k + (body.width + 80 * k) * sweep
            var band = Path()
            band.move(to: CGPoint(x: gx, y: body.minY)); band.addLine(to: CGPoint(x: gx + 18 * k, y: body.minY))
            band.addLine(to: CGPoint(x: gx - 6 * k, y: body.maxY)); band.addLine(to: CGPoint(x: gx - 24 * k, y: body.maxY)); band.closeSubpath()
            gl.fill(band, with: .color(.white.opacity(0.28 * sin(sweep * .pi))))
        }
        ctx.stroke(outline, with: .linearGradient(Gradient(colors: [.white, .white.opacity(0.25), col(mixv(main, white3, 0.2), 0.9)]),
                                                  startPoint: CGPoint(x: body.minX, y: body.minY), endPoint: CGPoint(x: body.maxX, y: body.maxY)), lineWidth: 1.3)
        // the two gold caps, ringed and set with a stone
        for side in [-1.0, 1.0] {
            let cx = side < 0 ? R.minX + capW * 0.5 : R.maxX - capW * 0.5
            let capR = CGRect(x: cx - capW / 2, y: R.minY - 3 * k, width: capW, height: R.height + 6 * k)
            let capPath = Path(roundedRect: capR, cornerRadius: capW * 0.48)
            ctx.drawLayer { g in
                g.addFilter(.shadow(color: ink.opacity(0.3), radius: 4 * k, y: 2 * k))
                g.fill(capPath, with: .linearGradient(Gradient(stops: [
                    .init(color: Color(red: 0.62, green: 0.48, blue: 0.3), location: 0),
                    .init(color: Color(red: 1, green: 0.95, blue: 0.82), location: 0.22),
                    .init(color: Color(red: 0.86, green: 0.72, blue: 0.5), location: 0.45),
                    .init(color: Color(red: 0.58, green: 0.44, blue: 0.27), location: 0.7),
                    .init(color: Color(red: 0.95, green: 0.86, blue: 0.68), location: 1)]),
                    startPoint: CGPoint(x: 0, y: capR.minY), endPoint: CGPoint(x: 0, y: capR.maxY)))
            }
            for j in 0..<3 {
                let x = cx + CGFloat(side) * (-capW * 0.32 + CGFloat(j) * capW * 0.12)
                var ringP = Path(); ringP.move(to: CGPoint(x: x, y: capR.minY + 4 * k)); ringP.addLine(to: CGPoint(x: x, y: capR.maxY - 4 * k))
                ctx.stroke(ringP, with: .color(Color(red: 0.45, green: 0.33, blue: 0.2).opacity(0.45)), lineWidth: 0.8)
                ctx.stroke(ringP.applying(CGAffineTransform(translationX: 0.8, y: 0)), with: .color(.white.opacity(0.6)), lineWidth: 0.6)
            }
            let gc = CGPoint(x: cx + CGFloat(side) * capW * 0.12, y: R.midY)
            gem(&ctx, at: gc, r: 5.5 * k, color: main, level: q, on: true, now: now, seed: side + 9)
            ctx.stroke(capPath, with: .color(.white.opacity(0.55)), lineWidth: 0.7)
        }
        // the score, engraved in the glass
        let value = score.map { "\(Int($0.rounded()))" } ?? "—"
        let fnt = Font.system(size: 46 * k, weight: .thin, design: .serif)
        ctx.draw(Text(value).font(fnt).foregroundColor(ink.opacity(0.35)), at: CGPoint(x: body.midX + 1, y: body.midY + 1.5))
        var sc = ctx
        sc.addFilter(.shadow(color: col(main, 0.9), radius: 8 * k))
        sc.draw(Text(value).font(fnt).foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.82), .white], startPoint: .top, endPoint: .bottom)),
                at: CGPoint(x: body.midX, y: body.midY))
        let grade = NectarGrade.names[NectarGrade.grade(q)]
        ctx.draw(Text("N E C T A R   ·   \(grade.uppercased())").font(.system(size: 9.5 * k, weight: .medium)).foregroundColor(ink.opacity(0.55)),
                 at: CGPoint(x: R.midX, y: R.maxY + 26 * k))
    }
}

// MARK: - All the themes and doors, one swipe up from the eye

struct ThemesIndex: View {
    @State private var showSettings = false
    @State private var showBelt = false
    @State private var showStart = false
    @State private var showLog = false

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(IrisThemes.all, id: \.name) { th in
                    NavigationLink { ThemePage(kind: th.kind) } label: { row(th.name, theme: th, icon: nil) }.buttonStyle(.plain)
                }
                Rectangle().fill(.white.opacity(0.12)).frame(height: 1).padding(.vertical, 8)
                NavigationLink { DistilleryPage() } label: { row("Distillerie", theme: nil, icon: "flame") }.buttonStyle(.plain)
                NavigationLink { AtelierHub() } label: { row("Atelier", theme: nil, icon: "flask") }.buttonStyle(.plain)
                NavigationLink { ProgramsPage() } label: { row("Mes programmes", theme: nil, icon: "list.star") }.buttonStyle(.plain)
                NavigationLink { ObservatoryView() } label: { row("Observatoire du temps", theme: nil, icon: "clock.arrow.circlepath") }.buttonStyle(.plain)
                Button { showStart = true } label: { row("Démarrer une séance", theme: nil, icon: "play.fill") }.buttonStyle(.plain)
                Button { showLog = true } label: { row("Saisir", theme: nil, icon: "square.and.pencil") }.buttonStyle(.plain)
                Button { showBelt = true } label: { row("Ceinture", theme: nil, icon: "heart.text.square") }.buttonStyle(.plain)
                Button { showSettings = true } label: { row("Réglages", theme: nil, icon: "gearshape") }.buttonStyle(.plain)
            }
            .padding(18)
        }
        .background { DepthBackdrop(theme: IrisThemes.all[0], focus: 120) }
        .navigationTitle("Thèmes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showBelt) { NavigationStack { BeltSheet() }.presentationDetents([.medium, .large]) }
        .sheet(isPresented: $showStart) { StartSheet() }
        .sheet(isPresented: $showLog) { LogPickerView() }
    }

    private func row(_ title: String, theme: IrisTheme?, icon: String?) -> some View {
        HStack(spacing: 16) {
            if let th = theme {
                Canvas { ctx, size in
                    let r = min(size.width, size.height) / 2.2
                    let p = NectarVessel.shape(th.kind).applying(CGAffineTransform(scaleX: r, y: r).concatenating(CGAffineTransform(translationX: size.width / 2, y: size.height / 2)))
                    ctx.drawLayer { l in
                        l.addFilter(.shadow(color: col(th.pal[1]), radius: 6))
                        l.fill(p, with: .linearGradient(Gradient(colors: [col(mixv(th.pal[2], white3, 0.4)), col(th.pal[1]), col(th.pal[0])]),
                                                        startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: size.width, y: size.height)))
                    }
                    ctx.stroke(p, with: .color(.white.opacity(0.6)), lineWidth: 0.8)
                }
                .frame(width: 34, height: 34)
            } else if let icon {
                Image(systemName: icon).font(.system(size: 16)).frame(width: 34).foregroundStyle(.white.opacity(0.8))
            }
            Text(title).font(.system(size: 17, weight: .light, design: .serif)).foregroundStyle(.white)
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 13)).foregroundStyle(.white.opacity(0.45))
        }
        .worldCard(theme?.pal[1] ?? SIMD3(180, 170, 200))
    }
}

// MARK: - Top of the home: pause of the alerts, the date, the belt

struct HomeTopBar: View {
    @EnvironmentObject var polar: PolarService
    @AppStorage("pausedUntil") private var pausedUntil: Double = 0
    let k: CGFloat
    @Binding var showBelt: Bool

    var body: some View {
        let paused = pausedUntil > Date().timeIntervalSince1970
        HStack(alignment: .center) {
            Group {
                if paused {
                    Button { SignalGuard.shared.resume() } label: { face("play.fill", tint: Color(red: 0.85, green: 0.55, blue: 0.3)) }
                } else {
                    Menu {
                        Section("Mettre en pause les alertes de la ceinture") {
                            Button("30 minutes") { SignalGuard.shared.pause(minutes: 30) }
                            Button("1 heure") { SignalGuard.shared.pause(minutes: 60) }
                            Button("2 heures") { SignalGuard.shared.pause(minutes: 120) }
                        }
                    } label: { face("pause", tint: col(ink3, 0.75)) }
                }
            }
            Spacer()
            VStack(spacing: 1) {
                Text(Date().formatted(.dateTime.weekday(.wide))).font(.system(size: 13 * k, design: .serif).italic()).foregroundStyle(col(ink3, 0.55))
                HStack(spacing: 10) {
                    Capsule().fill(LinearGradient(colors: [col(ink3, 0), col(ink3, 0.35)], startPoint: .leading, endPoint: .trailing)).frame(width: 26 * k, height: 0.8)
                    Text(Date().formatted(.dateTime.day().month(.wide))).font(.system(size: 19 * k, weight: .light, design: .serif)).foregroundStyle(col(ink3, 0.9))
                    Capsule().fill(LinearGradient(colors: [col(ink3, 0.35), col(ink3, 0)], startPoint: .leading, endPoint: .trailing)).frame(width: 26 * k, height: 0.8)
                }
            }
            Spacer()
            Button { showBelt = true } label: {
                ZStack(alignment: .topTrailing) {
                    face("heart.text.square", tint: col(ink3, 0.75))
                    Circle().fill(polar.quality.color).frame(width: 9, height: 9).overlay(Circle().stroke(.white, lineWidth: 1.5)).offset(x: -3, y: 3)
                }
            }
        }
        .padding(.horizontal, 18)
    }

    private func face(_ icon: String, tint: Color) -> some View {
        Image(systemName: icon).font(.system(size: 15 * k, weight: .regular)).foregroundStyle(tint)
            .frame(width: 42 * k, height: 42 * k)
            .background(Circle().fill(.white.opacity(0.75)).shadow(color: .black.opacity(0.08), radius: 8, y: 3))
            .overlay(Circle().strokeBorder(LinearGradient(colors: [.white, col(ink3, 0.15)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

struct HomeBeltSheet: View {
    var body: some View {
        NavigationStack {
            BeltSheet()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { NavigationLink("Réglages") { SettingsView() } }
                }
        }
    }
}


/// Programs pinned on the home: this week's next step, one touch away
struct PinnedOnHome: View {
    let k: CGFloat
    let open: (UUID) -> Void
    @ObservedObject private var store = ProgramStore.shared

    var body: some View {
        VStack(spacing: 6) {
            ForEach(store.home.prefix(2)) { p in
                let th = IrisThemes.theme(GoalGuides.theme(p.scaleId))
                Button { open(p.id) } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle().stroke(Color.black.opacity(0.08), lineWidth: 2.5)
                            Circle().trim(from: 0, to: p.progress).stroke(col(th.pal[1]), style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
                        }
                        .frame(width: 22 * k, height: 22 * k)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(p.title) · sem. \(p.currentWeek)").font(.system(size: 11 * k, weight: .semibold)).foregroundStyle(col(ink3, 0.85)).lineLimit(1)
                            Text(p.nextAction ?? "").font(.system(size: 11 * k, weight: .light)).foregroundStyle(col(ink3, 0.7)).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 10 * k)).foregroundStyle(col(ink3, 0.4))
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Capsule().fill(.white.opacity(0.55)).shadow(color: col(th.pal[1], 0.25), radius: 10))
                    .overlay(Capsule().strokeBorder(.white, lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 28 * k)
    }
}
