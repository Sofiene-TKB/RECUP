import SwiftUI

private func rmix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }
private func rcol(_ v: SIMD3<Double>, _ a: Double = 1) -> Color { Color(red: v.x / 255, green: v.y / 255, blue: v.z / 255).opacity(a) }

private func median(_ a: [Double]) -> Double? {
    guard !a.isEmpty else { return nil }
    let s = a.sorted()
    return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
}

// MARK: - Cardiac load: what the heart has had to carry, today against what it is used to

/// Daily cardiac load = TRIMP (minutes weighted by how hard the heart worked, Banister).
/// Acute = mean of the last 7 days, chronic = mean of the last 28; their ratio tells if you are building up, holding, or overreaching.
struct CardiacLoad {
    var today: Double
    var acute: Double
    var chronic: Double
    var last14: [Double]
    var ratio: Double? { chronic > 1 ? acute / chronic : nil }

    static func compute(_ loads: [DayLoad]) -> CardiacLoad {
        var byKey: [String: Double] = [:]
        for l in loads { byKey[l.key] = l.trimp }
        func day(_ i: Int) -> Double { byKey[DayKey.key(Date().addingTimeInterval(-Double(i) * 86400))] ?? 0 }
        let a = (0..<7).map(day).reduce(0, +) / 7
        let c = (0..<28).map(day).reduce(0, +) / 28
        return CardiacLoad(today: day(0), acute: a, chronic: c, last14: (0..<14).reversed().map(day))
    }

    var zone: (String, String, SIMD3<Double>) {
        guard let r = ratio else { return ("En calibration", "Il faut environ deux semaines de port de la ceinture pour comparer ta charge récente à ton habitude.", SIMD3(200, 200, 210)) }
        switch r {
        case ..<0.8: return ("Désentraînement", "Tu en fais moins que d'habitude : bien pour récupérer quelques jours, mais au-delà ta forme baisse.", SIMD3(120, 190, 255))
        case ..<1.3: return ("Zone idéale", "Ta charge récente suit ton habitude : c'est là que le corps progresse le plus en se blessant le moins.", SIMD3(110, 230, 160))
        case ..<1.5: return ("Montée rapide", "Tu charges plus que d'habitude : ça peut faire progresser, à condition de bien dormir et de garder un jour léger.", SIMD3(255, 200, 100))
        default: return ("Surcharge", "Charge récente bien au-dessus de ton habitude : c'est la zone où les blessures et la fatigue grimpent. Allège 2 à 3 jours.", SIMD3(255, 110, 100))
        }
    }
}

struct CardiacLoadCard: View {
    @EnvironmentObject var engine: AnalysisEngine
    let tint: SIMD3<Double>

    var body: some View {
        let L = CardiacLoad.compute(engine.loads)
        let z = L.zone
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Charge cardiaque").font(.system(size: 18, weight: .light, design: .serif)).foregroundStyle(.white)
                    Text("ce que ton cœur a porté, comparé à ton habitude").font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                Text(z.0).font(.system(size: 12, weight: .semibold)).foregroundStyle(rcol(z.2))
                    .padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(rcol(z.2, 0.15)))
            }
            HStack(spacing: 0) {
                stat("Aujourd'hui", L.today)
                stat("7 jours", L.acute)
                stat("28 jours", L.chronic)
                VStack(spacing: 2) {
                    Text(L.ratio.map { String(format: "%.2f", $0) } ?? "—").font(.system(size: 24, weight: .thin, design: .serif)).foregroundStyle(.white)
                    Text("rapport").font(.system(size: 10, weight: .light)).foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity)
            }
            RatioBand(ratio: L.ratio)
                .frame(height: 30)
            Canvas { ctx, size in
                let mx = max(L.last14.max() ?? 1, L.chronic * 1.5, 1)
                let w = size.width / 14
                let cy = size.height - CGFloat(L.chronic / mx) * size.height
                for (i, v) in L.last14.enumerated() {
                    let h = max(2, CGFloat(v / mx) * size.height)
                    let rect = CGRect(x: CGFloat(i) * w + w * 0.2, y: size.height - h, width: w * 0.6, height: h)
                    var g = ctx
                    g.addFilter(.shadow(color: rcol(tint, 0.8), radius: 4))
                    g.fill(Path(roundedRect: rect, cornerRadius: 3), with: .linearGradient(Gradient(colors: [rcol(rmix(tint, SIMD3(255, 255, 255), 0.4)), rcol(tint, 0.4)]),
                                                                                           startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: size.height)))
                }
                var line = Path(); line.move(to: CGPoint(x: 0, y: cy)); line.addLine(to: CGPoint(x: size.width, y: cy))
                ctx.stroke(line, with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .frame(height: 70)
            Text("Barres : charge de chaque jour (14 j). Pointillés : ton habitude sur 28 jours.").font(.system(size: 10, weight: .light)).foregroundStyle(.white.opacity(0.5))
            Text(z.1).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            Text("La charge d'un jour compte les minutes passées à chaque intensité cardiaque, les minutes intenses pesant beaucoup plus (méthode TRIMP). Le rapport 7 j / 28 j est le repère utilisé par les préparateurs : entre 0,8 et 1,3, le corps progresse ; au-dessus de 1,5, le risque de blessure et de fatigue augmente.")
                .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
        }
        .worldCard(tint)
    }

    private func stat(_ t: String, _ v: Double) -> some View {
        VStack(spacing: 2) {
            Text("\(Int(v.rounded()))").font(.system(size: 24, weight: .thin, design: .serif)).foregroundStyle(.white)
            Text(t).font(.system(size: 10, weight: .light)).foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
    }
}

/// The 0.5 – 2 band with its zones and a pearl where you are
struct RatioBand: View {
    let ratio: Double?
    var body: some View {
        Canvas { ctx, size in
            let lo = 0.5, hi = 2.0
            func x(_ v: Double) -> CGFloat { CGFloat((min(hi, max(lo, v)) - lo) / (hi - lo)) * size.width }
            let y = size.height * 0.4, h: CGFloat = 6
            let zones: [(Double, Double, SIMD3<Double>)] = [(0.5, 0.8, SIMD3(120, 190, 255)), (0.8, 1.3, SIMD3(110, 230, 160)), (1.3, 1.5, SIMD3(255, 200, 100)), (1.5, 2.0, SIMD3(255, 110, 100))]
            for z in zones {
                ctx.fill(Path(roundedRect: CGRect(x: x(z.0) + 1, y: y - h / 2, width: x(z.1) - x(z.0) - 2, height: h), cornerRadius: 3), with: .color(rcol(z.2, 0.65)))
            }
            for v in [0.8, 1.3, 1.5] {
                ctx.draw(Text(String(format: "%.1f", v)).font(.system(size: 9, weight: .light)).foregroundColor(.white.opacity(0.5)), at: CGPoint(x: x(v), y: y + 13))
            }
            if let r = ratio {
                let p = CGPoint(x: x(r), y: y)
                var g = ctx
                g.addFilter(.shadow(color: .white, radius: 6))
                g.fill(Path(ellipseIn: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)), with: .color(.white))
            }
        }
    }
}

// MARK: - Last night, told in a few lines

struct NightRecap {
    var headline: String
    var lines: [String]
    var advice: String
    var tone: SIMD3<Double>

    static func make(_ engine: AnalysisEngine) -> NightRecap? {
        guard let n = engine.lastNight, n.found else { return nil }
        let past = engine.nights.filter { $0.found && $0.key != n.key }.suffix(14)
        var lines: [String] = []
        let hours = Double(n.asleepMin) / 60
        let usual = median(past.map { Double($0.asleepMin) / 60 })
        var durLine = "Tu as dormi \(Fmt.hours(hours))"
        if let u = usual { durLine += abs(hours - u) < 0.25 ? ", comme d'habitude" : hours > u ? ", \(Fmt.hours(hours - u)) de plus que d'habitude" : ", \(Fmt.hours(u - hours)) de moins que d'habitude" }
        lines.append(durLine + " (\(Fmt.time(n.startDate)) → \(Fmt.time(n.endDate))).")
        let total = Double(max(1, n.asleepMin))
        if let d = n.deepMin, let r = n.remMin {
            let dp = Double(d) / total * 100, rp = Double(r) / total * 100
            var s = "Profond \(Int(dp)) %, paradoxal \(Int(rp)) %"
            if dp < 13 { s += " : peu de sommeil profond, la récupération physique a été limitée" }
            else if rp < 18 { s += " : peu de paradoxal, la récupération mentale a été limitée" }
            else { s += " : bonne architecture de nuit" }
            lines.append(s + ".")
        }
        if let w = n.wakeBouts { lines.append(w <= 2 ? "Nuit continue (\(w) réveil\(w > 1 ? "s" : ""))." : "\(w) réveils, dont \(n.awakeMin) min éveillé.") }
        if let rm = n.rmssd, let u = median(past.compactMap { $0.rmssd }) {
            let pct = (rm / u - 1) * 100
            lines.append(abs(pct) < 8 ? "Variabilité cardiaque normale (\(Int(rm)) ms)." : pct > 0 ? "Variabilité cardiaque \(Int(pct)) % au-dessus de ta normale : ton système nerveux a bien récupéré." : "Variabilité cardiaque \(Int(-pct)) % sous ta normale : ton corps est encore en charge.")
        }
        if let h = n.rhr, let u = median(past.compactMap { $0.rhr }) {
            let d = h - u
            if abs(d) >= 3 { lines.append(d > 0 ? "Cœur au repos \(Int(d)) bpm plus haut que d'habitude : signe de fatigue, d'alcool, de chaleur ou de maladie." : "Cœur au repos \(Int(-d)) bpm plus bas que d'habitude : très bon signe.") }
        }
        let score = n.sleepScore ?? 0
        let headline: String
        let tone: SIMD3<Double>
        switch score {
        case 85...: headline = "Excellente nuit"; tone = SIMD3(110, 230, 160)
        case 75..<85: headline = "Bonne nuit"; tone = SIMD3(150, 210, 255)
        case 60..<75: headline = "Nuit correcte"; tone = SIMD3(255, 210, 120)
        default: headline = n.sleepScore == nil ? "Ta nuit" : "Nuit difficile"; tone = SIMD3(255, 130, 110)
        }
        var advice: String
        if score >= 80 { advice = "Tu peux t'entraîner fort aujourd'hui." }
        else if score >= 65 { advice = "Séance normale possible ; garde l'intensité maximale pour un jour mieux reposé." }
        else { advice = "Privilégie une journée légère, et vise un coucher 30 à 45 min plus tôt ce soir." }
        if let d = n.deepMin, Double(d) / total < 0.13 { advice += " Pour plus de sommeil profond : chambre fraîche, pas d'alcool, sport plutôt en journée." }
        return NightRecap(headline: headline + (n.sleepScore.map { " · \($0)/100" } ?? ""), lines: lines, advice: advice, tone: tone)
    }
}

struct NightRecapCard: View {
    @EnvironmentObject var engine: AnalysisEngine
    let tint: SIMD3<Double>
    var body: some View {
        if let r = NightRecap.make(engine) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "moon.stars.fill").foregroundStyle(rcol(r.tone))
                    Text(r.headline).font(.system(size: 19, weight: .light, design: .serif)).foregroundStyle(.white)
                }
                ForEach(r.lines, id: \.self) { l in
                    HStack(alignment: .top, spacing: 8) {
                        Circle().fill(rcol(rmix(tint, SIMD3(255, 255, 255), 0.4))).frame(width: 4, height: 4).padding(.top, 7)
                        Text(l).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text(r.advice).font(.system(size: 13, weight: .medium)).foregroundStyle(rcol(rmix(r.tone, SIMD3(255, 255, 255), 0.35)))
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 2)
            }
            .worldCard(r.tone)
        } else {
            Text("Porte la ceinture cette nuit : demain matin, ton récap s'affichera ici.").font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.75)).worldCard(tint)
        }
    }
}

// MARK: - The nervous system, in words, under the gauge

struct NervesRecapCard: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    let tint: SIMD3<Double>

    var body: some View {
        let lines = make()
        VStack(alignment: .leading, spacing: 10) {
            Text("État de ton système nerveux").font(.system(size: 17, weight: .light, design: .serif)).foregroundStyle(.white)
            ForEach(lines.0, id: \.self) { l in
                HStack(alignment: .top, spacing: 8) {
                    Circle().fill(rcol(rmix(tint, SIMD3(255, 255, 255), 0.4))).frame(width: 4, height: 4).padding(.top, 7)
                    Text(l).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                }
            }
            Text(lines.1).font(.system(size: 13, weight: .medium)).foregroundStyle(rcol(rmix(tint, SIMD3(255, 255, 255), 0.45))).fixedSize(horizontal: false, vertical: true)
        }
        .worldCard(tint)
    }

    private func make() -> ([String], String) {
        var out: [String] = []
        let st = AutonomicState.now(engine: engine, polar: polar)
        out.append((st.live ? "En ce moment : " : "Ce matin : ") + st.word.lowercased() + " (équilibre \(Int(st.balance * 100)) %, 0 = tout sympathique, 100 = tout parasympathique).")
        let past = engine.nights.filter { $0.found }.suffix(15)
        if let last = past.last?.rmssd, let u = median(past.dropLast().compactMap { $0.rmssd }) {
            let pct = (last / u - 1) * 100
            out.append(abs(pct) < 8 ? "Récupération nerveuse de la nuit dans ta normale (VFC \(Int(last)) ms)." :
                        pct > 0 ? "VFC de la nuit \(Int(pct)) % au-dessus de ta normale : frein parasympathique bien rechargé." :
                        "VFC de la nuit \(Int(-pct)) % sous ta normale : ton système nerveux n'a pas fini de récupérer.")
        }
        let trend = past.suffix(7).compactMap { $0.rmssd }, before = past.dropLast(7).compactMap { $0.rmssd }
        if trend.count >= 4, before.count >= 4, let a = median(Array(trend)), let b = median(Array(before)) {
            let d = (a / b - 1) * 100
            if abs(d) >= 5 { out.append(d > 0 ? "Tendance de la semaine : en hausse (+\(Int(d)) %), tu t'adaptes bien." : "Tendance de la semaine : en baisse (\(Int(d)) %), la fatigue s'accumule.") }
        }
        if let h = engine.todayLoad?.stressHourly {
            let measured = h.filter { $0 >= 0 }
            let tense = measured.filter { $0 > 150 }.count
            if !measured.isEmpty { out.append("Aujourd'hui : \(tense) h en tension sur \(measured.count) h mesurées au repos.") }
        }
        if let r = AutonomicRatio.week(engine.loads) {
            out.append(String(format: "Rapport sympathique / parasympathique sur 7 jours : %.2f", r.ratio) + (r.ratio <= 1 ? ", ton corps récupère plus qu'il ne se tend." : ", la tension domine encore."))
        }
        let advice: String
        if st.balance < 0.4 { advice = "Pour basculer en parasympathique maintenant : 5 minutes de respiration à 6 par minute (bouton ci-dessous), ou le visage dans l'eau froide 30 secondes." }
        else if st.balance < 0.62 { advice = "Équilibre correct. Une pause respiration en fin de journée t'aidera à bien t'endormir." }
        else { advice = "Ton frein parasympathique est actif : bon moment pour une séance intense ou un travail concentré." }
        return (out, advice)
    }
}
