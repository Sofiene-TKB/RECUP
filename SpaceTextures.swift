import UIKit
import SwiftUI

/// Textures of the 3D space, painted once with Core Graphics (thread-safe, so off the screen's thread) and kept.
enum SpaceTextures {
    private static var cache: [String: UIImage] = [:]
    private static let lock = NSLock()

    private static func cached(_ key: String, _ make: () -> UIImage) -> UIImage {
        lock.lock()
        if let img = cache[key] { lock.unlock(); return img }
        lock.unlock()
        let img = make()
        lock.lock(); cache[key] = img; lock.unlock()
        return img
    }

    static func uiColor(_ v: SIMD3<Float>, _ k: CGFloat = 1, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat(v.x) * k, green: CGFloat(v.y) * k, blue: CGFloat(v.z) * k, alpha: alpha)
    }

    private struct Rng {
        var s: UInt64
        init(_ seed: UInt64) { s = seed &* 0x9E3779B97F4A7C15 | 1 }
        mutating func next() -> CGFloat {
            s ^= s << 13; s ^= s >> 7; s ^= s << 17
            return CGFloat(s % 100_000) / 100_000
        }
    }

    private static func radial(_ ctx: CGContext, at p: CGPoint, r: CGFloat, color: UIColor, alpha: CGFloat) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let colors = [color.withAlphaComponent(alpha).cgColor, color.withAlphaComponent(0).cgColor] as CFArray
        guard let g = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) else { return }
        ctx.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
    }

    // MARK: sky (equirectangular, wraps around the whole scene)

    static func sky(_ kind: ThemeKind) -> UIImage {
        cached("sky-\(kind.rawValue)") {
            let W: CGFloat = 2048, H: CGFloat = 1024
            let p = kind.palette
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1
            fmt.opaque = true
            return UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: fmt).image { rc in
                let ctx = rc.cgContext
                UIColor(red: 0.006, green: 0.006, blue: 0.012, alpha: 1).setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
                var rng = Rng(UInt64(kind.rawValue.count) * 97 + 13)
                // galactic band: a sinuous river of light across the sky
                for i in 0..<520 {
                    let t = CGFloat(i) / 520
                    let x = t * W
                    let y = H * 0.5 + H * 0.16 * CGFloat(sin(Double(t) * 2 * .pi * 2)) + (rng.next() - 0.5) * H * 0.18
                    let r = 30 + rng.next() * 140
                    let pick = rng.next()
                    let c = pick < 0.5 ? uiColor(p.deep, 1.4) : (pick < 0.85 ? uiColor(p.mid) : uiColor(p.alt))
                    for dx in [-W, 0, W] { radial(ctx, at: CGPoint(x: x + dx, y: y), r: r, color: c, alpha: 0.05 + rng.next() * 0.07) }
                }
                // dust lanes
                for _ in 0..<160 {
                    let t = rng.next()
                    let x = t * W
                    let y = H * 0.5 + H * 0.16 * CGFloat(sin(Double(t) * 2 * .pi * 2)) + (rng.next() - 0.5) * H * 0.05
                    radial(ctx, at: CGPoint(x: x, y: y), r: 20 + rng.next() * 50, color: .black, alpha: 0.35)
                }
                // distant nebulae
                for _ in 0..<5 {
                    let x = rng.next() * W, y = H * (0.15 + rng.next() * 0.7)
                    let c = rng.next() > 0.5 ? uiColor(p.alt) : uiColor(p.mid)
                    for _ in 0..<14 {
                        radial(ctx, at: CGPoint(x: x + (rng.next() - 0.5) * 140, y: y + (rng.next() - 0.5) * 90),
                               r: 30 + rng.next() * 90, color: c, alpha: 0.06)
                    }
                }
                // stars, denser near the band
                for i in 0..<5200 {
                    let x = rng.next() * W
                    var y = rng.next() * H
                    if i % 3 == 0 { y = H * 0.5 + H * 0.16 * CGFloat(sin(Double(x / W) * 2 * .pi * 2)) + (rng.next() - 0.5) * H * 0.3 }
                    let r = 0.35 + rng.next() * rng.next() * 1.6
                    let warm = rng.next()
                    let c: UIColor = warm < 0.12 ? UIColor(red: 1, green: 0.85, blue: 0.7, alpha: 1) : (warm > 0.88 ? UIColor(red: 0.75, green: 0.85, blue: 1, alpha: 1) : .white)
                    c.withAlphaComponent(0.3 + rng.next() * 0.7).setFill()
                    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
                    if i < 60 { radial(ctx, at: CGPoint(x: x, y: y), r: r * 8, color: c, alpha: 0.35) }
                }
            }
        }
    }

    // MARK: planet surfaces (equirectangular, wrapped on spheres)

    static func surface(_ kind: ThemeKind) -> UIImage {
        cached("surface-\(kind.rawValue)") {
            let W: CGFloat = 1024, H: CGFloat = 512
            let p = kind.palette
            let m = kind.metal
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1
            fmt.opaque = true
            return UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: fmt).image { rc in
                let ctx = rc.cgContext
                var rng = Rng(UInt64(kind.rawValue.count) * 31 + 7)
                let base = UIColor(m.base)
                base.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
                func blob(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: UIColor, _ a: CGFloat) {
                    for dx in [-W, 0, W] { radial(ctx, at: CGPoint(x: x + dx, y: y), r: r, color: c, alpha: a) }
                }
                switch kind {
                case .recovery:
                    uiColor(p.mid, 1.1).setFill(); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
                    for _ in 0..<1400 { blob(rng.next() * W, rng.next() * H, 4 + rng.next() * 16, uiColor(p.hot), 0.35) }
                    for _ in 0..<40 { blob(rng.next() * W, H * (0.3 + rng.next() * 0.4), 6 + rng.next() * 10, UIColor(red: 0.4, green: 0.15, blue: 0.02, alpha: 1), 0.6) }
                case .heart:
                    for _ in 0..<160 { blob(rng.next() * W, H * (0.15 + rng.next() * 0.7), 20 + rng.next() * 70, uiColor(p.deep, 1.2), 0.45) }
                    for _ in 0..<300 { blob(rng.next() * W, rng.next() * H, 3 + rng.next() * 10, uiColor(p.mid, 1.3), 0.25) }
                    UIColor.white.withAlphaComponent(0.75).setFill()
                    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H * 0.06))
                    ctx.fill(CGRect(x: 0, y: H * 0.95, width: W, height: H * 0.05))
                case .breath:
                    uiColor(p.deep, 2.2).setFill(); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
                    for _ in 0..<70 { blob(rng.next() * W, H * (0.2 + rng.next() * 0.6), 30 + rng.next() * 80, uiColor(p.mid, 1.2), 0.35) }
                    for _ in 0..<420 {
                        let x = rng.next() * W, y = rng.next() * H
                        let w = 30 + rng.next() * 160, h = 4 + rng.next() * 12
                        UIColor.white.withAlphaComponent(0.12 + rng.next() * 0.3).setFill()
                        for dx in [-W, 0, W] { ctx.fillEllipse(in: CGRect(x: x + dx - w / 2, y: y - h / 2, width: w, height: h)) }
                    }
                case .sleep:
                    for _ in 0..<500 { blob(rng.next() * W, rng.next() * H, 10 + rng.next() * 40, uiColor(p.deep, 1.5), 0.15) }
                    for _ in 0..<260 {
                        let r = 3 + rng.next() * rng.next() * 40
                        let x = rng.next() * W, y = H * (0.08 + rng.next() * 0.84)
                        UIColor.black.withAlphaComponent(0.28).setFill()
                        ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
                        UIColor.white.withAlphaComponent(0.22).setStroke()
                        ctx.setLineWidth(1)
                        ctx.strokeEllipse(in: CGRect(x: x - r - 1, y: y - r - 1, width: 2 * r, height: 2 * r))
                    }
                case .effort, .performance, .nutrition:
                    var y: CGFloat = 0
                    while y < H {
                        let h = 6 + rng.next() * 30
                        let c = rng.next() > 0.5 ? uiColor(p.deep, 1.6) : uiColor(p.hot)
                        c.withAlphaComponent(0.15 + rng.next() * 0.35).setFill()
                        ctx.fill(CGRect(x: 0, y: y, width: W, height: h))
                        y += h
                    }
                    // turbulence along the bands
                    for _ in 0..<900 {
                        let x = rng.next() * W, yy = rng.next() * H
                        UIColor(m.light).withAlphaComponent(0.08).setFill()
                        ctx.fillEllipse(in: CGRect(x: x, y: yy, width: 20 + rng.next() * 60, height: 2 + rng.next() * 4))
                    }
                    // great storm
                    blob(W * 0.62, H * 0.62, 46, uiColor(p.alt, 1.2), 0.85)
                case .coach:
                    UIColor(white: 0.03, alpha: 1).setFill(); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
                    ctx.setLineWidth(1.4)
                    for _ in 0..<70 {
                        var x = rng.next() * W, yy = rng.next() * H
                        ctx.move(to: CGPoint(x: x, y: yy))
                        for _ in 0..<8 {
                            x += (rng.next() - 0.5) * 60; yy += (rng.next() - 0.5) * 40
                            ctx.addLine(to: CGPoint(x: x, y: yy))
                        }
                        UIColor(m.glowLight).withAlphaComponent(0.25 + rng.next() * 0.5).setStroke()
                        ctx.strokePath()
                    }
                }
            }
        }
    }

    /// Glowing veins of the Coach planet and the Sun's surface: used as emission
    static func emission(_ kind: ThemeKind) -> UIImage? {
        switch kind {
        case .recovery, .coach: return surface(kind)
        default: return nil
        }
    }

    // MARK: rings, halos, labels

    static func ring(_ kind: ThemeKind) -> UIImage {
        cached("ring-\(kind.rawValue)") {
            let S: CGFloat = 512
            let m = kind.metal
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1
            return UIGraphicsImageRenderer(size: CGSize(width: S, height: S), format: fmt).image { rc in
                let ctx = rc.cgContext
                var rng = Rng(5)
                let c = CGPoint(x: S / 2, y: S / 2)
                var r: CGFloat = S * 0.30
                while r < S * 0.49 {
                    let w = 1 + rng.next() * 5
                    UIColor(m.light).withAlphaComponent(0.1 + rng.next() * 0.5).setStroke()
                    ctx.setLineWidth(w)
                    ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
                    r += w + rng.next() * 3
                }
            }
        }
    }

    static func halo(_ color: UIColor, key: String) -> UIImage {
        cached("halo-\(key)") {
            let S: CGFloat = 256
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1
            return UIGraphicsImageRenderer(size: CGSize(width: S, height: S), format: fmt).image { rc in
                radial(rc.cgContext, at: CGPoint(x: S / 2, y: S / 2), r: S / 2, color: color, alpha: 1)
            }
        }
    }

    /// Engraved label: title in small capitals and the value below
    static func label(title: String, value: String, color: UIColor) -> UIImage {
        let W: CGFloat = 480, H: CGFloat = 140
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: fmt).image { _ in
            let para = NSMutableParagraphStyle()
            para.alignment = .center
            let shadow = NSShadow()
            shadow.shadowColor = UIColor.black
            shadow.shadowBlurRadius = 8
            let t = NSAttributedString(string: title.uppercased(), attributes: [
                .font: UIFont.systemFont(ofSize: 34, weight: .medium), .kern: 6, .foregroundColor: color,
                .paragraphStyle: para, .shadow: shadow])
            t.draw(in: CGRect(x: 0, y: 8, width: W, height: 46))
            let v = NSAttributedString(string: value, attributes: [
                .font: UIFont.monospacedDigitSystemFont(ofSize: 52, weight: .thin), .foregroundColor: UIColor.white,
                .paragraphStyle: para, .shadow: shadow])
            v.draw(in: CGRect(x: 0, y: 58, width: W, height: 70))
        }
    }
}
