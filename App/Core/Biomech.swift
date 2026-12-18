import Foundation

/// Sport-science formulas used by the physical tests.
enum Biomech {
    static let g = 9.81

    // MARK: Jumps

    /// Jump height (m) from flight time (s): h = g·t² / 8
    static func heightFromFlight(_ t: Double) -> Double { g * t * t / 8 }

    /// Take-off vertical velocity (m/s) for a jump height (m)
    static func takeoffVelocity(_ h: Double) -> Double { (2 * g * max(h, 0)).squareRoot() }

    /// Reactive Strength Index = jump height (m) / ground contact time (s)
    static func rsi(height: Double, contact: Double) -> Double { contact > 0 ? height / contact : 0 }

    // MARK: Force-velocity profile in jumping (Samozino method)

    struct FVProfile {
        var F0: Double          // N/kg
        var V0: Double          // m/s
        var Pmax: Double        // W/kg
        var Sfv: Double         // N·s/m/kg (negative)
        var SfvOpt: Double      // optimal slope for this athlete
        var ratio: Double       // Sfv / SfvOpt in %
        var r2: Double
        var points: [(v: Double, f: Double)]

        var imbalance: Double { abs(100 - ratio) }

        var orientation: String {
            if ratio < 90 { return "Orienté vitesse (déficit de force)" }
            if ratio > 110 { return "Orienté force (déficit de vitesse)" }
            return "Équilibré"
        }

        var advice: String {
            if ratio < 90 {
                return "Ta priorité : la FORCE. Sauts lestés (sac à dos 20–40 % de ton poids), squats et fentes lents et lourds au poids du corps ou lestés, montées de côte courtes. Garde 1 séance de sauts rapides par semaine."
            }
            if ratio > 110 {
                return "Ta priorité : la VITESSE. Sauts sans charge très rapides, pliométrie (sauts en contrebas, haies basses), sauts avec élan, sprints courts. Garde 1 séance de force par semaine."
            }
            return "Profil équilibré : augmente ta puissance globale en mélangeant force (sauts lestés) et vitesse (pliométrie, sprints) à parts égales."
        }
    }

    /// Theoretical jump height (m) for a given profile (per kg of body mass), using the
    /// mean-force / mean-velocity model of Samozino.
    static func modelJumpHeight(F0: Double, V0: Double, hPO: Double) -> Double {
        guard F0 > g, V0 > 0, hPO > 0 else { return 0 }
        let a = F0 / (2 * V0)
        let vto = hPO * (-a + (a * a + 2 * (F0 - g) / hPO).squareRoot())
        return vto * vto / (2 * g)
    }

    /// Optimal slope: the one that maximizes jump height for the same Pmax.
    static func optimalSlope(pmax: Double, hPO: Double) -> Double {
        func h(_ s: Double) -> Double {
            let F0 = 2 * (pmax * -s).squareRoot()
            let V0 = 2 * (pmax / -s).squareRoot()
            return modelJumpHeight(F0: F0, V0: V0, hPO: hPO)
        }
        var bestS = -10.0
        var bestH = -1.0
        var s = -0.5
        while s > -80 {
            let v = h(s)
            if v > bestH { bestH = v; bestS = s }
            s *= 1.01
        }
        var lo = bestS * 1.02, hi = bestS / 1.02
        for _ in 0..<60 {
            let m1 = lo + (hi - lo) * 0.382
            let m2 = lo + (hi - lo) * 0.618
            if h(m1) > h(m2) { hi = m2 } else { lo = m1 }
        }
        return (lo + hi) / 2
    }

    /// Linear regression y = a + b·x, returns (a, b, r²)
    static func linearFit(_ pts: [(x: Double, y: Double)]) -> (a: Double, b: Double, r2: Double)? {
        guard pts.count >= 2 else { return nil }
        let n = Double(pts.count)
        let mx = pts.map { $0.x }.reduce(0, +) / n
        let my = pts.map { $0.y }.reduce(0, +) / n
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for p in pts {
            sxy += (p.x - mx) * (p.y - my)
            sxx += (p.x - mx) * (p.x - mx)
            syy += (p.y - my) * (p.y - my)
        }
        guard sxx > 0 else { return nil }
        let b = sxy / sxx
        let a = my - b * mx
        let r2 = syy > 0 ? (sxy * sxy) / (sxx * syy) : 1
        return (a, b, r2)
    }

    /// jumps: (extra load kg, jump height m). mass: body mass kg. hPO: push-off distance m.
    static func jumpProfile(jumps: [(load: Double, height: Double)], mass: Double, hPO: Double) -> FVProfile? {
        let valid = jumps.filter { $0.height > 0.02 }
        guard valid.count >= 2, mass > 0, hPO > 0 else { return nil }
        var pts: [(v: Double, f: Double)] = []
        for j in valid {
            let f = (mass + j.load) * g * (j.height / hPO + 1) / mass
            let v = (g * j.height / 2).squareRoot()
            pts.append((v, f))
        }
        guard let fit = linearFit(pts.map { (x: $0.v, y: $0.f) }), fit.b < 0, fit.a > 0 else { return nil }
        let F0 = fit.a
        let V0 = -fit.a / fit.b
        let pmax = F0 * V0 / 4
        let sfv = -F0 / V0
        let opt = optimalSlope(pmax: pmax, hPO: hPO)
        return FVProfile(F0: F0, V0: V0, Pmax: pmax, Sfv: sfv, SfvOpt: opt, ratio: sfv / opt * 100, r2: fit.r2, points: pts)
    }

    // MARK: Sprint force-velocity profile (Samozino / Morin method)

    struct SprintProfile {
        var vmax: Double      // m/s
        var tau: Double       // s
        var F0: Double        // N/kg
        var V0: Double        // m/s
        var Pmax: Double      // W/kg
        var Sfv: Double
        var t10: Double
        var t30: Double
    }

    static func sprintPosition(t: Double, vmax: Double, tau: Double) -> Double {
        vmax * (t + tau * exp(-t / tau) - tau)
    }

    static func sprintTime(distance d: Double, vmax: Double, tau: Double) -> Double {
        var lo = 0.0, hi = 30.0
        for _ in 0..<60 {
            let mid = (lo + hi) / 2
            if sprintPosition(t: mid, vmax: vmax, tau: tau) < d { lo = mid } else { hi = mid }
        }
        return lo
    }

    /// splits: (distance m, time s since the start of movement)
    static func sprintProfile(splits: [(d: Double, t: Double)], mass: Double, heightM: Double) -> SprintProfile? {
        let s = splits.filter { $0.d > 0 && $0.t > 0 }
        guard s.count >= 2, mass > 0 else { return nil }
        var best = (err: Double.infinity, vmax: 0.0, tau: 0.0)
        var vmax = 4.0
        while vmax <= 13.0 {
            var tau = 0.3
            while tau <= 2.5 {
                var e = 0.0
                for p in s {
                    let r = sprintPosition(t: p.t, vmax: vmax, tau: tau) - p.d
                    e += r * r
                }
                if e < best.err { best = (e, vmax, tau) }
                tau += 0.005
            }
            vmax += 0.01
        }
        guard best.vmax > 0 else { return nil }

        // Air friction (Arsac & Locatelli): frontal area and drag
        let af = 0.2025 * pow(heightM, 0.725) * pow(mass, 0.425) * 0.266
        let k = 0.5 * 1.204 * af * 0.9
        let tEnd = max(s.map { $0.t }.max() ?? 4, 3)
        var pts: [(x: Double, y: Double)] = []
        var t = 0.1
        while t <= tEnd {
            let v = best.vmax * (1 - exp(-t / best.tau))
            let a = best.vmax / best.tau * exp(-t / best.tau)
            let f = mass * a + k * v * v
            pts.append((v, f))
            t += 0.1
        }
        guard let fit = linearFit(pts), fit.b < 0 else { return nil }
        let F0 = fit.a / mass
        let V0 = -fit.a / fit.b
        return SprintProfile(vmax: best.vmax, tau: best.tau, F0: F0, V0: V0, Pmax: F0 * V0 / 4, Sfv: -F0 / V0,
                             t10: sprintTime(distance: 10, vmax: best.vmax, tau: best.tau),
                             t30: sprintTime(distance: 30, vmax: best.vmax, tau: best.tau))
    }

    // MARK: Cardio

    /// Cooper test: VO2max (ml/kg/min) from the distance run in 12 minutes (m)
    static func cooperVO2(distance: Double) -> Double { (distance - 504.9) / 44.73 }

    /// Uth formula: VO2max ≈ 15.3 × HRmax / HRrest
    static func uthVO2(hrMax: Double, hrRest: Double) -> Double { hrRest > 0 ? 15.3 * hrMax / hrRest : 0 }

    /// Ruffier index and Ruffier-Dickson index from P0 (rest), P1 (just after 30 squats), P2 (1 min later)
    static func ruffier(p0: Double, p1: Double, p2: Double) -> (ruffier: Double, dickson: Double) {
        ((p0 + p1 + p2 - 200) / 10, ((p1 - 70) + 2 * (p2 - p0)) / 10)
    }

    static func ruffierLabel(_ r: Double) -> String {
        if r < 0 { return "Excellent" }
        if r < 5 { return "Très bon" }
        if r < 10 { return "Bon" }
        if r < 15 { return "Moyen" }
        return "Faible"
    }

    // MARK: Deceleration / transfer

    /// Mean deceleration (m/s²) to stop from speed v (m/s) over distance d (m)
    static func deceleration(speed v: Double, distance d: Double) -> Double { d > 0 ? v * v / (2 * d) : 0 }

    /// Share of the horizontal approach speed converted into extra vertical take-off speed (%)
    static func conversion(approachHeight: Double, standingHeight: Double, approachSpeed: Double) -> Double? {
        guard approachSpeed > 0 else { return nil }
        let gain = takeoffVelocity(approachHeight) - takeoffVelocity(standingHeight)
        return gain / approachSpeed * 100
    }
}
