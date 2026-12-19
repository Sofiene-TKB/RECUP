import SwiftUI
import UIKit

// MARK: - Celestial art, drawn once and cached
//
// Fluidity rule: nothing here is redrawn while you use the app. Each picture (nebula, stars, planets)
// is painted once, kept in memory, and afterwards only moved, turned or scaled by the graphics chip.

enum CelestialArt {
    @MainActor private static var cache: [String: UIImage] = [:]

    @MainActor
    static func image<V: View>(_ key: String, size: CGSize, scale: CGFloat = 2, @ViewBuilder _ content: () -> V) -> UIImage {
        if let img = cache[key] { return img }
        guard size.width >= 1, size.height >= 1 else { return UIImage() }
        let renderer = ImageRenderer(content: content().frame(width: size.width, height: size.height))
        renderer.scale = scale
        renderer.isOpaque = false
        guard let img = renderer.uiImage else { return UIImage() }
        cache[key] = img
        return img
    }

    static func color(_ v: SIMD3<Float>) -> Color { Color(red: Double(v.x), green: Double(v.y), blue: Double(v.z)) }

    // MARK: nebula / galaxy band

    @MainActor
    static func nebula(_ kind: ThemeKind) -> UIImage {
        let p = kind.palette
        let size = CGSize(width: 600, height: 1200)
        return image("nebula-\(kind.rawValue)", size: size, scale: 1) {
            Canvas { ctx, s in
                var rng = SeededRandom(seed: 41)
                let deep = color(p.deep), mid = color(p.mid), hot = color(p.hot), alt = color(p.alt)
                // a sinuous band crossing the sky
                for i in 0..<260 {
                    let t: CGFloat = CGFloat(i) / 260
                    let bx: CGFloat = s.width * (0.15 + 0.7 * t) + 90 * CGFloat(sin(Double(t) * 7.0)) + (rng.next() - 0.5) * 160
                    let by: CGFloat = s.height * t + (rng.next() - 0.5) * 120
                    let r: CGFloat = 40 + rng.next() * 150
                    let pick = rng.next()
                    let c: Color = pick < 0.45 ? deep : (pick < 0.8 ? mid : alt)
                    let a: Double = Double(0.04 + rng.next() * 0.09)
                    ctx.fill(Path(ellipseIn: CGRect(x: bx - r, y: by - r, width: 2 * r, height: 2 * r)),
                             with: .radialGradient(Gradient(colors: [c.opacity(a), .clear]), center: CGPoint(x: bx, y: by), startRadius: 0, endRadius: r))
                }
                // dark dust lanes
                for _ in 0..<70 {
                    let t: CGFloat = rng.next()
                    let bx: CGFloat = s.width * (0.15 + 0.7 * t) + 90 * CGFloat(sin(Double(t) * 7.0)) + (rng.next() - 0.5) * 60
                    let by: CGFloat = s.height * t
                    let r: CGFloat = 20 + rng.next() * 60
                    ctx.fill(Path(ellipseIn: CGRect(x: bx - r, y: by - r * 0.5, width: 2 * r, height: r)),
                             with: .radialGradient(Gradient(colors: [Color.black.opacity(0.35), .clear]), center: CGPoint(x: bx, y: by), startRadius: 0, endRadius: r))
                }
                // bright knots
                for _ in 0..<40 {
                    let t: CGFloat = rng.next()
                    let bx: CGFloat = s.width * (0.15 + 0.7 * t) + 90 * CGFloat(sin(Double(t) * 7.0)) + (rng.next() - 0.5) * 120
                    let by: CGFloat = s.height * t
                    let r: CGFloat = 6 + rng.next() * 22
                    ctx.fill(Path(ellipseIn: CGRect(x: bx - r, y: by - r, width: 2 * r, height: 2 * r)),
                             with: .radialGradient(Gradient(colors: [hot.opacity(0.35), mid.opacity(0.1), .clear]), center: CGPoint(x: bx, y: by), startRadius: 0, endRadius: r))
                }
                // two distant galaxies
                for _ in 0..<2 {
                    let gx: CGFloat = rng.next() * s.width, gy: CGFloat = rng.next() * s.height
                    var g = ctx
                    g.translateBy(x: gx, y: gy)
                    g.rotate(by: .degrees(Double(rng.next()) * 180))
                    g.fill(Path(ellipseIn: CGRect(x: -26, y: -7, width: 52, height: 14)),
                           with: .radialGradient(Gradient(colors: [hot.opacity(0.45), mid.opacity(0.15), .clear]), center: .zero, startRadius: 0, endRadius: 26))
                }
            }
        }
    }

    // MARK: stars

    @MainActor
    static func stars(seed: UInt64, count: Int, size: CGSize, maxR: CGFloat, flares: Int) -> UIImage {
        image("stars-\(seed)-\(count)", size: size, scale: 2) {
            Canvas { ctx, s in
                var rng = SeededRandom(seed: seed)
                for i in 0..<count {
                    let x: CGFloat = rng.next() * s.width, y: CGFloat = rng.next() * s.height
                    let r: CGFloat = 0.25 + rng.next() * rng.next() * maxR
                    let warm = rng.next()
                    let c: Color = warm < 0.15 ? Color(red: 1, green: 0.86, blue: 0.7) : (warm > 0.85 ? Color(red: 0.75, green: 0.85, blue: 1) : .white)
                    let a: Double = Double(0.35 + rng.next() * 0.65)
                    ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(c.opacity(a)))
                    if i < flares {
                        // bright star: soft halo and a fine cross flare
                        let h: CGFloat = r * 7
                        ctx.fill(Path(ellipseIn: CGRect(x: x - h, y: y - h, width: 2 * h, height: 2 * h)),
                                 with: .radialGradient(Gradient(colors: [c.opacity(0.35), .clear]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: h))
                        var flare = Path()
                        flare.move(to: CGPoint(x: x - h * 1.6, y: y)); flare.addLine(to: CGPoint(x: x + h * 1.6, y: y))
                        flare.move(to: CGPoint(x: x, y: y - h * 1.6)); flare.addLine(to: CGPoint(x: x, y: y + h * 1.6))
                        ctx.stroke(flare, with: .color(c.opacity(0.35)), lineWidth: 0.5)
                    }
                }
            }
        }
    }

    // MARK: planets — one celestial body per theme

    @MainActor
    static func body(_ kind: ThemeKind, diameter d: CGFloat) -> UIImage {
        let canvas = d * 1.9
        return image("body-\(kind.rawValue)-\(Int(d))", size: CGSize(width: canvas, height: canvas), scale: 2) {
            Canvas { ctx, s in
                CelestialArt.paintBody(kind, ctx: ctx, center: CGPoint(x: s.width / 2, y: s.height / 2), r: d / 2)
            }
        }
    }

    static func paintBody(_ kind: ThemeKind, ctx: GraphicsContext, center c: CGPoint, r: CGFloat) {
        let m = kind.metal
        let p = kind.palette
        let mid = color(p.mid), hot = color(p.hot), deep = color(p.deep)
        var rng = SeededRandom(seed: UInt64(kind.rawValue.count * 31 + 7))
        let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))

        // atmosphere / corona
        let haloR: CGFloat = kind == .recovery ? r * 1.85 : r * 1.32
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - haloR, y: c.y - haloR, width: 2 * haloR, height: 2 * haloR)),
                 with: .radialGradient(Gradient(colors: [mid.opacity(kind == .recovery ? 0.55 : 0.4), mid.opacity(0.12), .clear]),
                                       center: c, startRadius: r * 0.92, endRadius: haloR))

        if kind == .recovery {
            // the sun: corona rays
            for _ in 0..<90 {
                let a: Double = Double(rng.next()) * 2 * Double.pi
                let len: CGFloat = r * (1.15 + rng.next() * 0.6)
                var ray = Path()
                ray.move(to: CGPoint(x: c.x + r * 0.95 * CGFloat(cos(a)), y: c.y + r * 0.95 * CGFloat(sin(a))))
                ray.addLine(to: CGPoint(x: c.x + len * CGFloat(cos(a)), y: c.y + len * CGFloat(sin(a))))
                ctx.stroke(ray, with: .color(hot.opacity(Double(0.05 + rng.next() * 0.12))), lineWidth: 0.8)
            }
        }

        // rings behind (performance: ringed planet)
        let ringed = kind == .performance || kind == .effort
        if ringed { paintRings(ctx: ctx, c: c, r: r, color: m.light, front: false) }

        if kind == .coach {
            // eclipse: a black disc with a golden corona
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 1.12, y: c.y - r * 1.12, width: r * 2.24, height: r * 2.24)),
                     with: .radialGradient(Gradient(colors: [m.glowLight.opacity(0.9), m.glow.opacity(0.4), .clear]),
                                           center: c, startRadius: r * 0.96, endRadius: r * 1.4))
            ctx.fill(disc, with: .color(Color(white: 0.02)))
            ctx.stroke(disc, with: .color(m.glowLight.opacity(0.9)), lineWidth: 1.2)
            // diamond flare
            let fx: CGFloat = c.x + r * 0.7, fy: CGFloat = c.y - r * 0.72
            ctx.fill(Path(ellipseIn: CGRect(x: fx - r * 0.18, y: fy - r * 0.18, width: r * 0.36, height: r * 0.36)),
                     with: .radialGradient(Gradient(colors: [Color.white, m.glowLight.opacity(0.6), .clear]), center: CGPoint(x: fx, y: fy), startRadius: 0, endRadius: r * 0.18))
            return
        }

        // sphere base
        ctx.fill(disc, with: .radialGradient(Gradient(colors: [m.light, mid, m.base, m.dark]),
                                             center: CGPoint(x: c.x - r * 0.35, y: c.y - r * 0.4), startRadius: r * 0.05, endRadius: r * 1.5))

        // surface, clipped to the sphere
        var surf = ctx
        surf.clip(to: disc)
        switch kind {
        case .sleep:
            // moon: craters
            for _ in 0..<26 {
                let cr: CGFloat = r * (0.04 + rng.next() * 0.16)
                let x: CGFloat = c.x + (rng.next() - 0.5) * 1.7 * r, y: CGFloat = c.y + (rng.next() - 0.5) * 1.7 * r
                let rect = CGRect(x: x - cr, y: y - cr, width: 2 * cr, height: 2 * cr)
                surf.fill(Path(ellipseIn: rect), with: .color(deep.opacity(0.35)))
                surf.stroke(Path(ellipseIn: rect.offsetBy(dx: -cr * 0.12, dy: -cr * 0.12)), with: .color(Color.white.opacity(0.18)), lineWidth: 0.8)
            }
        case .breath:
            // ocean world with drifting clouds
            for _ in 0..<40 {
                let w: CGFloat = r * (0.2 + rng.next() * 0.7), h: CGFloat = r * (0.05 + rng.next() * 0.12)
                let x: CGFloat = c.x + (rng.next() - 0.5) * 2 * r, y: CGFloat = c.y + (rng.next() - 0.5) * 1.8 * r
                surf.fill(Path(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)), with: .color(Color.white.opacity(Double(0.08 + rng.next() * 0.2))))
            }
        case .heart:
            // red world: dark maria and a pale polar cap
            for _ in 0..<14 {
                let w: CGFloat = r * (0.3 + rng.next() * 0.6), h: CGFloat = r * (0.12 + rng.next() * 0.3)
                let x: CGFloat = c.x + (rng.next() - 0.5) * 1.6 * r, y: CGFloat = c.y + (rng.next() - 0.5) * 1.6 * r
                surf.fill(Path(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)), with: .color(deep.opacity(0.35)))
            }
            surf.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.45, y: c.y - r * 1.08, width: r * 0.9, height: r * 0.32)), with: .color(Color.white.opacity(0.35)))
        case .effort, .performance, .nutrition:
            // gas giant bands
            var y: CGFloat = c.y - r
            while y < c.y + r {
                let h: CGFloat = r * (0.04 + rng.next() * 0.12)
                let tone: Color = rng.next() > 0.5 ? deep : hot
                surf.fill(Path(CGRect(x: c.x - r, y: y, width: 2 * r, height: h)), with: .color(tone.opacity(Double(0.08 + rng.next() * 0.18))))
                y += h
            }
        case .recovery:
            // sun granulation
            for _ in 0..<120 {
                let gr: CGFloat = r * (0.03 + rng.next() * 0.07)
                let x: CGFloat = c.x + (rng.next() - 0.5) * 2 * r, y: CGFloat = c.y + (rng.next() - 0.5) * 2 * r
                surf.fill(Path(ellipseIn: CGRect(x: x - gr, y: y - gr, width: 2 * gr, height: 2 * gr)), with: .color(hot.opacity(0.18)))
            }
        case .coach:
            break
        }

        if kind != .recovery {
            // night side: light comes from the top left
            surf.fill(disc, with: .linearGradient(Gradient(stops: [.init(color: .clear, location: 0.35), .init(color: Color.black.opacity(0.88), location: 0.95)]),
                                                  startPoint: CGPoint(x: c.x - r * 0.7, y: c.y - r * 0.7), endPoint: CGPoint(x: c.x + r * 0.8, y: c.y + r * 0.8)))
        } else {
            surf.fill(disc, with: .radialGradient(Gradient(colors: [Color.white.opacity(0.35), .clear]), center: CGPoint(x: c.x - r * 0.2, y: c.y - r * 0.2), startRadius: 0, endRadius: r))
        }
        // thin lit rim
        ctx.stroke(disc, with: .linearGradient(Gradient(colors: [m.light.opacity(0.7), .clear]), startPoint: CGPoint(x: c.x - r, y: c.y - r), endPoint: c), lineWidth: 1)

        if ringed { paintRings(ctx: ctx, c: c, r: r, color: m.light, front: true) }
    }

    private static func paintRings(ctx: GraphicsContext, c: CGPoint, r: CGFloat, color: Color, front: Bool) {
        var g = ctx
        g.translateBy(x: c.x, y: c.y)
        g.rotate(by: .degrees(-18))
        // front half = lower half of the tilted ellipse
        g.clip(to: Path(CGRect(x: -r * 2, y: front ? 0 : -r * 2, width: r * 4, height: r * 2)))
        for i in 0..<6 {
            let k: CGFloat = 1.35 + CGFloat(i) * 0.09
            let rect = CGRect(x: -r * k, y: -r * k * 0.24, width: 2 * r * k, height: 2 * r * k * 0.24)
            g.stroke(Path(ellipseIn: rect), with: .color(color.opacity(i % 2 == 0 ? 0.55 : 0.25)), lineWidth: i == 2 ? 3 : 1.4)
        }
    }
}

// MARK: - Background: deep sky in layers, moved by the phone's own parallax engine

/// Layers of sky at several depths, plus the theme's celestial body.
/// Tilt parallax uses iOS motion effects (computed by the system, off the app's main thread);
/// the slow drift uses Core Animation. On Heart and Breath the body beats or breathes with you.
struct CelestialBackground: UIViewRepresentable {
    let kind: ThemeKind
    var showBody = true
    var heart = false
    var breath = false

    func makeUIView(context: Context) -> CelestialView {
        CelestialView(kind: kind, showBody: showBody, heart: heart, breath: breath)
    }
    func updateUIView(_ view: CelestialView, context: Context) {}
}

final class CelestialView: UIView {
    private let kind: ThemeKind
    private let showBody: Bool
    private let heart: Bool
    private let breath: Bool
    private let gradient = CAGradientLayer()
    private let nebula = UIImageView()
    private let farStars = UIImageView()
    private let nearStars = UIImageView()
    private let bodyHalo = UIImageView()
    private let body = UIImageView()
    private var link: CADisplayLink?
    private var built = false

    init(kind: ThemeKind, showBody: Bool, heart: Bool, breath: Bool) {
        self.kind = kind
        self.showBody = showBody
        self.heart = heart
        self.breath = breath
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = .black
        layer.addSublayer(gradient)
        for v in [nebula, farStars, nearStars, bodyHalo, body] {
            v.contentMode = .scaleAspectFill
            addSubview(v)
        }
        body.contentMode = .scaleAspectFit
        bodyHalo.contentMode = .scaleAspectFit
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        guard b.width > 0 else { return }
        let deep = kind.palette.deep
        gradient.type = .radial
        gradient.colors = [UIColor(red: CGFloat(deep.x) * 0.9, green: CGFloat(deep.y) * 0.9, blue: CGFloat(deep.z) * 0.9, alpha: 1).cgColor,
                           UIColor(red: 0.01, green: 0.01, blue: 0.015, alpha: 1).cgColor]
        gradient.startPoint = CGPoint(x: 0.3, y: 0.15)
        gradient.endPoint = CGPoint(x: 1.2, y: 1.1)
        gradient.frame = b

        let big = b.insetBy(dx: -b.width * 0.5, dy: -b.height * 0.3)
        nebula.bounds = CGRect(origin: .zero, size: big.size)
        nebula.center = CGPoint(x: b.midX, y: b.midY)
        let starRect = b.insetBy(dx: -170, dy: -170)
        farStars.bounds = CGRect(origin: .zero, size: starRect.size)
        farStars.center = CGPoint(x: b.midX, y: b.midY)
        nearStars.bounds = farStars.bounds
        nearStars.center = farStars.center

        let d: CGFloat = b.width * 1.05
        let canvas = d * 1.9
        body.bounds = CGRect(x: 0, y: 0, width: canvas, height: canvas)
        body.center = CGPoint(x: b.width * 0.82, y: b.height * 0.93)
        bodyHalo.bounds = body.bounds.insetBy(dx: -40, dy: -40)
        bodyHalo.center = body.center

        guard !built else { return }
        built = true
        nebula.image = CelestialArt.nebula(kind)
        nebula.alpha = 0.95
        farStars.image = CelestialArt.stars(seed: 3, count: 420, size: starRect.size, maxR: 1.0, flares: 4)
        nearStars.image = CelestialArt.stars(seed: 17, count: 70, size: starRect.size, maxR: 1.8, flares: 6)
        if showBody {
            body.image = CelestialArt.body(kind, diameter: d)
            bodyHalo.image = CelestialArt.image("halo-\(kind.rawValue)", size: CGSize(width: 300, height: 300), scale: 1) {
                Circle().fill(RadialGradient(colors: [CelestialArt.color(kind.palette.mid).opacity(0.7), .clear],
                                             center: .center, startRadius: 40, endRadius: 150))
            }
            bodyHalo.alpha = heart ? 0.25 : 0
        }
        body.isHidden = !showBody
        bodyHalo.isHidden = !showBody

        // depth: far layers barely move, near ones more
        addParallax(nebula, 40)
        addParallax(farStars, 75)
        addParallax(nearStars, 150)
        addParallax(body, 190)
        addParallax(bodyHalo, 190)

        // slow drift of the sky
        spin(nebula, seconds: 1400)
        spin(farStars, seconds: 2400)
        let twinkle = CABasicAnimation(keyPath: "opacity")
        twinkle.fromValue = 1.0
        twinkle.toValue = 0.55
        twinkle.duration = 3.7
        twinkle.autoreverses = true
        twinkle.repeatCount = .infinity
        nearStars.layer.add(twinkle, forKey: "twinkle")
        if showBody && !breath && !heart {
            let rot = CABasicAnimation(keyPath: "transform.rotation.z")
            rot.fromValue = 0
            rot.toValue = 0.08
            rot.duration = 40
            rot.autoreverses = true
            rot.repeatCount = .infinity
            body.layer.add(rot, forKey: "drift")
        }
    }

    private func addParallax(_ v: UIView, _ m: CGFloat) {
        let x = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
        x.minimumRelativeValue = -m
        x.maximumRelativeValue = m
        let y = UIInterpolatingMotionEffect(keyPath: "center.y", type: .tiltAlongVerticalAxis)
        y.minimumRelativeValue = -m
        y.maximumRelativeValue = m
        let g = UIMotionEffectGroup()
        g.motionEffects = [x, y]
        v.addMotionEffect(g)
    }

    private func spin(_ v: UIView, seconds: Double) {
        let a = CABasicAnimation(keyPath: "transform.rotation.z")
        a.fromValue = 0
        a.toValue = Double.pi * 2
        a.duration = seconds
        a.repeatCount = .infinity
        v.layer.add(a, forKey: "spin")
    }

    // MARK: live sync

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, showBody, heart || breath {
            if link == nil {
                let l = CADisplayLink(target: self, selector: #selector(tick))
                l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
                l.add(to: .main, forMode: .common)
                link = l
            }
        } else {
            link?.invalidate()
            link = nil
        }
    }

    @objc private func tick() {
        let now = Date()
        if heart {
            let p = CGFloat(LiveBody.shared.pulse(at: now))
            let s: CGFloat = 1 + 0.035 * p
            body.transform = CGAffineTransform(scaleX: s, y: s)
            bodyHalo.alpha = 0.2 + 0.8 * p
            bodyHalo.transform = CGAffineTransform(scaleX: 1 + 0.08 * p, y: 1 + 0.08 * p)
        } else if breath {
            let b = CGFloat(LiveBody.shared.breath(at: now))
            let s: CGFloat = 1 + 0.04 * b
            body.transform = CGAffineTransform(scaleX: s, y: s)
            nebula.alpha = 0.8 + 0.15 * b
        }
    }
}
