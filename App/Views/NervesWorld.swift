import SwiftUI

private func nmix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }
private func ncol(_ v: SIMD3<Double>, _ a: Double = 1) -> Color { Color(red: v.x / 255, green: v.y / 255, blue: v.z / 255).opacity(a) }
private let nWhite = SIMD3<Double>(255, 255, 255)
private let warm = SIMD3<Double>(255, 120, 70)     // sympathetic: fire, action
private let cool = SIMD3<Double>(70, 220, 190)     // parasympathetic: calm, recovery

/// Where your nervous system stands: 0 fully sympathetic (alert, stress, effort) … 1 fully parasympathetic (rest, recovery)
struct AutonomicState {
    var balance: Double
    var live: Bool
    var rmssd: Double?
    var hr: Double?
    var word: String {
        if balance > 0.62 { return "Parasympathique" }
        if balance < 0.4 { return "Sympathique" }
        return "Équilibré"
    }
    var meaning: String {
        if balance > 0.62 { return "Ton corps est en mode repos et récupération : il répare, digère, recharge." }
        if balance < 0.4 { return "Ton corps est en mode action : vigilance, stress ou effort. Utile pour performer, épuisant s'il dure." }
        return "Ton système nerveux est entre les deux : disponible, ni tendu ni relâché."
    }

    @MainActor
    static func now(engine: AnalysisEngine, polar: PolarService) -> AutonomicState {
        let base = engine.hrvNormalMean
        let rest = engine.lastNight?.rhr ?? Prefs.lastRHR
        if let rm = LiveBody.shared.rmssd(window: 60), let hr = polar.currentHR {
            // awake values are lower than at night: compare to ~75 % of the night normal
            let ref = (base ?? 45) * 0.75
            let b = 0.5 + 0.5 * ((rm / max(ref, 5) - 1) * 1.1 - (Double(hr) - rest - 8) / 30)
            return AutonomicState(balance: max(0, min(1, b)), live: true, rmssd: rm, hr: Double(hr))
        }
        if let rm = engine.lastNight?.rmssd, let m = base, m > 0 {
            let b = 0.55 + (rm / m - 1) * 1.6
            return AutonomicState(balance: max(0, min(1, b)), live: false, rmssd: rm, hr: engine.lastNight?.rhr)
        }
        return AutonomicState(balance: 0.5, live: false, rmssd: nil, hr: nil)
    }
}

/// A balance between fire and calm; the needle leans with your nervous system
struct AutonomicGauge: View {
    let state: AutonomicState
    let pal: [SIMD3<Double>]

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                let c = CGPoint(x: size.width / 2, y: size.height * 0.78)
                let R = min(size.width * 0.44, size.height * 0.72)
                // arc from sympathetic (left) to parasympathetic (right)
                for i in 0..<120 {
                    let k = Double(i) / 119
                    let a = .pi + k * .pi
                    var p = Path()
                    p.addArc(center: c, radius: R, startAngle: .radians(a), endAngle: .radians(a + .pi / 118), clockwise: false)
                    ctx.stroke(p, with: .color(ncol(nmix(warm, cool, k), 0.85)), lineWidth: 14)
                }
                var glow = ctx
                glow.blendMode = .plusLighter
                glow.addFilter(.blur(radius: 10))
                var arc = Path()
                arc.addArc(center: c, radius: R, startAngle: .radians(.pi), endAngle: .radians(2 * .pi), clockwise: false)
                glow.stroke(arc, with: .linearGradient(Gradient(colors: [ncol(warm, 0.5), ncol(cool, 0.5)]), startPoint: CGPoint(x: c.x - R, y: 0), endPoint: CGPoint(x: c.x + R, y: 0)), lineWidth: 18)
                for j in 0...10 {
                    let a = .pi + Double(j) / 10 * .pi
                    var tick = Path()
                    tick.move(to: CGPoint(x: c.x + cos(a) * (R - 16), y: c.y + sin(a) * (R - 16)))
                    tick.addLine(to: CGPoint(x: c.x + cos(a) * (R - (j % 5 == 0 ? 28 : 22)), y: c.y + sin(a) * (R - (j % 5 == 0 ? 28 : 22))))
                    ctx.stroke(tick, with: .color(.white.opacity(0.45)), lineWidth: 1)
                }
                // the needle breathes slightly: the system is alive
                let b = state.balance + (state.live ? 0.01 * sin(t * 1.3) : 0)
                let a = .pi + b * .pi
                let tip = CGPoint(x: c.x + cos(a) * (R - 6), y: c.y + sin(a) * (R - 6))
                ctx.drawLayer { n in
                    n.addFilter(.shadow(color: ncol(nmix(warm, cool, b)), radius: 12))
                    var needle = Path()
                    needle.move(to: CGPoint(x: c.x + cos(a + .pi / 2) * 4, y: c.y + sin(a + .pi / 2) * 4))
                    needle.addLine(to: tip)
                    needle.addLine(to: CGPoint(x: c.x + cos(a - .pi / 2) * 4, y: c.y + sin(a - .pi / 2) * 4))
                    needle.closeSubpath()
                    n.fill(needle, with: .color(.white))
                    n.fill(Path(ellipseIn: CGRect(x: c.x - 10, y: c.y - 10, width: 20, height: 20)),
                           with: .radialGradient(Gradient(colors: [.white, ncol(nmix(warm, cool, b))]), center: CGPoint(x: c.x - 3, y: c.y - 3), startRadius: 1, endRadius: 11))
                }
                ctx.draw(Text("sympathique").font(.system(size: 11, weight: .light)).foregroundColor(ncol(nmix(warm, nWhite, 0.3))), at: CGPoint(x: c.x - R + 10, y: c.y + 18))
                ctx.draw(Text("parasympathique").font(.system(size: 11, weight: .light)).foregroundColor(ncol(nmix(cool, nWhite, 0.3))), at: CGPoint(x: c.x + R - 22, y: c.y + 18))
            }
        }
    }
}

struct NervesWorldPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @State private var tick = 0
    private let th = IrisThemes.theme(.recovery)
    private let timer = Timer.publish(every: 5, on: .main, in: .common).autoconnect()

    var body: some View {
        let P = th.pal
        let st = AutonomicState.now(engine: engine, polar: polar)
        let defs = Metrics.catalog(engine: engine, tests: tests)
        ScrollView {
            VStack(spacing: 18) {
                VesselHero(kind: .recovery, level: 0.2 + 0.7 * st.balance, height: 250, scale: 0.4)
                VStack(spacing: 6) {
                    Text(st.live ? "En direct" : "Ce matin, d'après ta nuit").font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7))
                    Text(st.word).font(.system(size: 40, weight: .thin, design: .serif)).foregroundStyle(ncol(nmix(nmix(warm, cool, st.balance), nWhite, 0.25)))
                        .contentTransition(.numericText()).animation(.easeInOut, value: st.word)
                    AutonomicGauge(state: st, pal: P).frame(height: 190)
                    Text(st.meaning).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center).padding(.horizontal, 10)
                    if let rm = st.rmssd {
                        Text(String(format: "VFC %.0f ms%@", rm, st.hr.map { String(format: " · cœur %.0f bpm", $0) } ?? ""))
                            .font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.6))
                    }
                }
                .padding(.top, 8)
                NervesRecapCard(tint: P[1])
                WorldTitle(text: "Passer en parasympathique", tint: P[1])
                VStack(alignment: .leading, spacing: 12) {
                    step("1", "Respire lentement : environ 6 respirations par minute, expiration plus longue que l'inspiration.")
                    step("2", "Relâche les épaules et la mâchoire, respire par le nez, par le ventre.")
                    step("3", "Trois minutes suffisent pour faire pencher l'aiguille vers le calme.")
                    NavigationLink { BreathExerciseView() } label: {
                        HStack { Image(systemName: "wind"); Text("Exercice dans le monde Souffle").font(.system(size: 16, weight: .medium)) }
                            .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 15)
                            .background(Capsule().fill(LinearGradient(colors: [ncol(P[1]), ncol(IrisThemes.theme(.breath).pal[1])], startPoint: .leading, endPoint: .trailing)))
                            .shadow(color: ncol(P[1], 0.7), radius: 14)
                    }
                    .buttonStyle(PressableStyle())
                }
                .worldCard(P[1])
                let ratio = AutonomicRatio.week(engine.loads)
                WorldTitle(text: "Objectif d'équilibre", tint: P[1])
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(ratio.map { String(format: "%.2f", $0.ratio) } ?? "—").font(.system(size: 40, weight: .thin, design: .serif)).foregroundStyle(.white)
                        Text("sympathique / parasympathique").font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7))
                    }
                    Text(ratio.map { "Sur 7 jours : \($0.calm) h calmes, \($0.tense) h en tension, mesurées au repos." } ?? "Garde la ceinture la journée et la nuit pour calculer ton équilibre.")
                        .font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7))
                    TierSpine(scale: .autonomic, value: ratio?.ratio, tint: P[1])
                }
                .worldCard(P[1])
                WorldTitle(text: "Ta VFC", tint: P[1])
                HStack(spacing: 10) {
                    tile("Nuit", engine.lastNight?.rmssd.map { "\(Int($0.rounded()))" } ?? "—", "ms", P)
                    tile("Ta normale", engine.hrvNormalMean.map { "\(Int($0.rounded()))" } ?? "—", "ms", P)
                }
                let week = engine.nights.filter { $0.found }.suffix(7).compactMap { $0.rmssd }.sorted()
                let hrv7 = week.count >= 3 ? week[week.count / 2] : nil
                WorldTitle(text: "Objectif de VFC", tint: P[1])
                TierSpine(scale: .hrv(age: Prefs.age), value: hrv7, tint: P[1]).worldCard(P[1])
                if let d = defs.first(where: { $0.id == "hrv" }) {
                    NavigationLink { WorldMetricView(def: d, theme: th) } label: {
                        WorldCurve(title: "Variabilité cardiaque", values: engine.nights.suffix(30).compactMap { $0.rmssd }, unit: "ms", tint: P[1]).worldCard(P[1])
                    }
                    .buttonStyle(.plain)
                }
                WorldTitle(text: "Mesures", tint: P[1])
                HRVMeasureCard()
                StressDayCard()
                OrthostaticCard()
            }
            .padding(.horizontal, 18).padding(.bottom, 40)
            .id(tick)
        }
        .background { DepthBackdrop(theme: th, focus: 160) }
        .navigationTitle("Nerfs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .onReceive(timer) { _ in tick &+= 1 }
    }

    private func step(_ n: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(n).font(.system(size: 18, weight: .thin, design: .serif)).foregroundStyle(.white).frame(width: 18)
            Text(text).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.8))
        }
    }

    private func tile(_ title: String, _ value: String, _ unit: String, _ P: [SIMD3<Double>]) -> some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 30, weight: .thin, design: .serif)).foregroundStyle(.white)
                Text(unit).font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
            }
            Text(title).font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity).worldCard(P[1])
    }
}

/// Measures of the vagus at work, from the beats of the strap
enum VagalMeter {
    static func hr(since t0: Double, until t1: Double = .infinity) -> [(Double, Double)] {
        LiveBody.shared.rrHist.filter { $0.0 >= t0 && $0.0 <= t1 && $0.1 > 300 && $0.1 < 2000 }.map { ($0.0, 60000 / $0.1) }
    }
    static func rmssd(from t0: Double, to t1: Double) -> Double? {
        let rr = LiveBody.shared.rrHist.filter { $0.0 >= t0 && $0.0 <= t1 }.map { $0.1 }
        guard rr.count >= 20 else { return nil }
        var s = 0.0, n = 0
        for i in 1..<rr.count { let d = rr[i] - rr[i - 1]; if abs(d) < 200 { s += d * d; n += 1 } }
        return n >= 15 ? (s / Double(n)).squareRoot() : nil
    }
    /// Respiratory sinus arrhythmia: how much the heart speeds up and slows down within each breath (bpm)
    static func rsa(from t0: Double, to t1: Double, cycle: Double = 10) -> Double? {
        let s = hr(since: t0, until: t1)
        guard s.count >= 12 else { return nil }
        var amps: [Double] = []
        var w = t0
        while w + cycle <= t1 {
            let seg = s.filter { $0.0 >= w && $0.0 < w + cycle }.map { $0.1 }
            if seg.count >= 5, let lo = seg.min(), let hi = seg.max() { amps.append(hi - lo) }
            w += cycle
        }
        guard !amps.isEmpty else { return nil }
        return amps.sorted()[amps.count / 2]
    }
    /// 0…1: how well the heart follows the guided breath over the last 30 s (best lag 0–4 s)
    static func coherence(now: Double, start: Double, period: Double) -> Double? {
        let s = hr(since: now - 30)
        guard s.count >= 20 else { return nil }
        var grid: [Double] = []
        var t = now - 30
        var j = 0
        while t < now {
            while j < s.count - 1 && s[j + 1].0 < t { j += 1 }
            grid.append(s[j].1); t += 0.5
        }
        let m = grid.reduce(0, +) / Double(grid.count)
        var best = 0.0
        for lagStep in 0...8 {
            let lag = Double(lagStep) * 0.5
            var sxy = 0.0, sxx = 0.0, syy = 0.0
            for (i, v) in grid.enumerated() {
                let tt = now - 30 + Double(i) * 0.5 - lag
                let g = -cos(2 * .pi * (tt - start) / period)
                sxy += (v - m) * g; sxx += (v - m) * (v - m); syy += g * g
            }
            if sxx > 0 && syy > 0 { best = max(best, sxy / (sxx * syy).squareRoot()) }
        }
        return max(0, best)
    }
}

/// Towards calm: 60 s of baseline, then 5 min of slow breathing at 6 per minute, then the proof, measured.
/// Or the express way: cold water on the face (diving reflex).
struct BreathExerciseView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    enum Phase { case intro, baseline, practice, result, diveBase, dive, diveResult }
    @State private var phase: Phase = .intro
    @State private var phaseStart = Date()
    @State private var base: (rm: Double?, rsa: Double?, hr: Double?) = (nil, nil, nil)
    @State private var after: (rm: Double?, rsa: Double?, hr: Double?, coh: Double?) = (nil, nil, nil, nil)
    @State private var cohSum = 0.0
    @State private var cohN = 0
    @State private var diveMin: Double?
    @State private var orb = NectarOrb()
    private let th = IrisThemes.theme(.breath)
    private let inhale = 4.0, exhale = 6.0, practiceLen = 300.0, baseLen = 60.0
    private let soft = UIImpactFeedbackGenerator(style: .soft)

    var body: some View {
        let P = th.pal
        TimelineView(.animation) { tl in
            let now = tl.date
            let el = now.timeIntervalSince(phaseStart)
            let tnow = now.timeIntervalSince1970
            let practicing = phase == .practice
            let cyc = el.truncatingRemainder(dividingBy: inhale + exhale)
            let inPh = cyc < inhale
            let guide = practicing ? (inPh ? 0.25 + 0.5 * ease(cyc / inhale) : 0.75 - 0.5 * ease((cyc - inhale) / exhale)) : 0.45
            let coh = practicing ? VagalMeter.coherence(now: tnow, start: phaseStart.timeIntervalSince1970, period: inhale + exhale) : nil
            let clarity = practicing ? (coh ?? 0.2) : (phase == .result ? 0.9 : 0.25)
            VStack(spacing: 14) {
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    let r = min(size.width, size.height) * 0.38
                    let t = now.timeIntervalSinceReferenceDate
                    orb.step(t, tilt: 0, pulse: 0)
                    let calm = (0..<4).map { nmix(P[$0], SIMD3(255, 222, 150), max(0, clarity - 0.3) * 0.9) }
                    for j in 0..<5 {
                        let k = (t / 8 + Double(j) / 5).truncatingRemainder(dividingBy: 1)
                        let rr = r * (1.05 + k * 0.9)
                        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)), with: .color(ncol(calm[2], 0.2 * (1 - k))), lineWidth: 1)
                    }
                    orb.draw(&ctx, c: c, r: r * (0.9 + 0.18 * guide), level: 0.55, pal: calm, now: t, glow: 0.4 + 0.6 * clarity, shape: NectarVessel.lungs, key: NectarVessel.key(.breath))
                }
                .frame(height: 300)
                .onChange(of: inPh) { _, v in if practicing { soft.impactOccurred(intensity: v ? 0.9 : 0.45) } }
                panel(el: el, tnow: tnow, inPh: inPh, coh: coh, P: P)
                    .onChange(of: Int(el)) { _, _ in tickPhase(el: el, tnow: tnow, coh: coh) }
            }
            .padding(.horizontal, 18)
        }
        .background { DepthBackdrop(theme: th, focus: 200) }
        .navigationTitle("Vers le calme")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .onAppear { MotionHub.shared.start(); soft.prepare() }
        .onDisappear { MotionHub.shared.stop() }
    }

    private func ease(_ x: Double) -> Double { 0.5 - 0.5 * cos(.pi * max(0, min(1, x))) }

    private func go(_ p: Phase) { phase = p; phaseStart = Date() }

    private func tickPhase(el: Double, tnow: Double, coh: Double?) {
        switch phase {
        case .baseline where el >= baseLen:
            let t0 = tnow - baseLen
            base = (VagalMeter.rmssd(from: t0, to: tnow), VagalMeter.rsa(from: t0, to: tnow), VagalMeter.hr(since: t0).map { $0.1 }.average)
            cohSum = 0; cohN = 0
            go(.practice)
        case .practice:
            if let c = coh, el > 40 { cohSum += c; cohN += 1 }
            if el >= practiceLen {
                let t0 = tnow - 120
                after = (VagalMeter.rmssd(from: t0, to: tnow), VagalMeter.rsa(from: t0, to: tnow, cycle: inhale + exhale),
                         VagalMeter.hr(since: t0).map { $0.1 }.average, cohN > 0 ? cohSum / Double(cohN) : nil)
                go(.result)
            }
        case .diveBase where el >= 20:
            base = (VagalMeter.rmssd(from: tnow - 20, to: tnow), nil, VagalMeter.hr(since: tnow - 20).map { $0.1 }.average)
            diveMin = nil
            go(.dive)
        case .dive:
            if let m = VagalMeter.hr(since: tnow - 3).map({ $0.1 }).min() { diveMin = min(diveMin ?? m, m) }
            if el >= 40 { go(.diveResult) }
        default: break
        }
    }

    @ViewBuilder
    private func panel(el: Double, tnow: Double, inPh: Bool, coh: Double?, P: [SIMD3<Double>]) -> some View {
        let live = polar.currentHR != nil
        VStack(spacing: 12) {
            switch phase {
            case .intro:
                Text("Passer en parasympathique").font(.system(size: 26, weight: .thin, design: .serif)).foregroundStyle(.white)
                Text("Respirer lentement, autour de 6 respirations par minute, active le nerf vague : ton cœur se met à accélérer à l'inspiration et ralentir à l'expiration, et ta VFC monte. L'app mesure d'abord ton état de départ, puis la preuve.")
                    .font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                if !live { Text("Mets la ceinture : sans elle, l'exercice marche mais rien n'est mesuré.").font(.system(size: 12, weight: .medium)).foregroundStyle(Color(red: 1, green: 0.8, blue: 0.5)) }
                big("Respiration lente · 6 min") { go(.baseline) }
                Button { go(.diveBase) } label: {
                    Text("Express : réflexe de plongée · 1 min").font(.system(size: 14, weight: .light)).foregroundStyle(.white.opacity(0.85)).underline()
                }
            case .baseline:
                Text("Mesure de départ").font(.system(size: 24, weight: .thin, design: .serif)).foregroundStyle(.white)
                Text("Assis, immobile, respire normalement.").font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.8))
                Text("\(Int(max(0, baseLen - el))) s").font(.system(size: 34, weight: .thin, design: .serif)).foregroundStyle(.white)
            case .practice:
                Text(inPh ? "Inspire par le nez" : "Expire lentement").font(.system(size: 30, weight: .thin, design: .serif)).foregroundStyle(.white)
                Text(String(format: "%d:%02d", Int(practiceLen - el) / 60, Int(practiceLen - el) % 60)).font(.system(size: 14, weight: .light)).foregroundStyle(.white.opacity(0.7))
                if live {
                    HRWave(start: phaseStart.timeIntervalSince1970, period: inhale + exhale, tint: P[2]).frame(height: 70)
                    Text(coh.map { "Cohérence cœur-souffle : \(Int($0 * 100)) %" } ?? "Calibrage de la cohérence…")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(ncol(nmix(P[2], nWhite, 0.4)))
                    Text("Quand ton cœur suit le guide, le nerf vague travaille : le nectar s'éclaircit.").font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
                }
            case .result:
                verdict()
                big("Recommencer") { go(.intro) }
            case .diveBase:
                Text("Prépare un bol d'eau froide").font(.system(size: 24, weight: .thin, design: .serif)).foregroundStyle(.white)
                Text("Ou une serviette mouillée très froide. Reste assis, immobile, pendant la mesure de départ.").font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                Text("\(Int(max(0, 20 - el))) s").font(.system(size: 34, weight: .thin, design: .serif)).foregroundStyle(.white)
            case .dive:
                Text("Visage dans l'eau froide").font(.system(size: 26, weight: .thin, design: .serif)).foregroundStyle(.white)
                Text("Ou serviette froide sur le front, les yeux et les joues. Respire calmement par la bouche si besoin.").font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                Text("\(Int(max(0, 40 - el))) s").font(.system(size: 34, weight: .thin, design: .serif)).foregroundStyle(.white)
                if let m = diveMin, let b = base.hr { Text(String(format: "Cœur : %.0f → %.0f bpm", b, m)).font(.system(size: 13, weight: .medium)).foregroundStyle(ncol(nmix(P[2], nWhite, 0.4))) }
            case .diveResult:
                let drop = (base.hr ?? 0) - (diveMin ?? base.hr ?? 0)
                Text(drop >= 6 ? "Réflexe vagal déclenché" : "Réaction faible").font(.system(size: 26, weight: .thin, design: .serif)).foregroundStyle(.white)
                Text(String(format: "Ton cœur est descendu de %.0f bpm (%.0f → %.0f).", drop, base.hr ?? 0, diveMin ?? 0))
                    .font(.system(size: 14, weight: .light)).foregroundStyle(.white.opacity(0.85))
                Text(drop >= 6 ? "C'est la signature du nerf vague : ton corps est passé en mode calme en quelques secondes." : "L'eau doit être vraiment froide (10 à 15 °C) et couvrir le front, les yeux et les joues.")
                    .font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
                Text("À éviter en cas de problème cardiaque.").font(.system(size: 10, weight: .light)).foregroundStyle(.white.opacity(0.5))
                big("Terminer") { go(.intro) }
            }
        }
        .frame(maxWidth: .infinity)
        .worldCard(P[1])
    }

    @ViewBuilder
    private func verdict() -> some View {
        let rmUp = (after.rm ?? 0) / max(1, base.rm ?? 9999)
        let rsaUp = (after.rsa ?? 0) / max(0.5, base.rsa ?? 9999)
        let ok = rmUp >= 1.1 || rsaUp >= 1.4 || (after.coh ?? 0) >= 0.5
        Text(ok ? "Tu es passé en parasympathique" : "Ton corps commence à se calmer").font(.system(size: 26, weight: .thin, design: .serif)).foregroundStyle(.white).multilineTextAlignment(.center)
        VStack(alignment: .leading, spacing: 6) {
            if let a = base.rm, let b = after.rm { line("VFC (RMSSD)", String(format: "%.0f → %.0f ms (%+.0f %%)", a, b, (b / a - 1) * 100)) }
            if let a = base.rsa, let b = after.rsa { line("Arythmie respiratoire", String(format: "%.1f → %.1f bpm", a, b)) }
            if let c = after.coh { line("Cohérence", "\(Int(c * 100)) %") }
            if let a = base.hr, let b = after.hr { line("Cœur moyen", String(format: "%.0f → %.0f bpm", a, b)) }
        }
        Text(ok ? "Le nerf vague a pris la main : tes battements suivent ta respiration, c'est la preuve physiologique du mode repos."
             : "Recommence en expirant plus lentement, épaules relâchées, et reste bien immobile pendant la mesure de départ.")
            .font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
    }

    private func line(_ a: String, _ b: String) -> some View {
        HStack { Text(a).foregroundStyle(.white.opacity(0.7)); Spacer(); Text(b).foregroundStyle(.white) }.font(.system(size: 13, weight: .light))
    }

    private func big(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 16, weight: .medium)).foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(Capsule().fill(ncol(th.pal[1], 0.65))).overlay(Capsule().strokeBorder(.white.opacity(0.4)))
        }
        .buttonStyle(PressableStyle())
    }
}

/// Your heart rate over the last 30 s, drawn over the guide: when they move together, the vagus is at work
struct HRWave: View {
    let start: Double
    let period: Double
    let tint: SIMD3<Double>
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
            Canvas { ctx, size in
                let now = tl.date.timeIntervalSince1970
                let s = VagalMeter.hr(since: now - 30)
                var g = Path()
                for i in 0...60 {
                    let t = now - 30 + Double(i) * 0.5
                    let y = size.height / 2 + cos(2 * .pi * (t - start) / period) * size.height * 0.35
                    let pt = CGPoint(x: size.width * CGFloat(i) / 60, y: y)
                    if i == 0 { g.move(to: pt) } else { g.addLine(to: pt) }
                }
                ctx.stroke(g, with: .color(.white.opacity(0.25)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                guard s.count > 3, let lo = s.map({ $0.1 }).min(), let hi = s.map({ $0.1 }).max() else { return }
                let span = max(4, hi - lo)
                var p = Path()
                for (i, v) in s.enumerated() {
                    let pt = CGPoint(x: size.width * CGFloat((v.0 - (now - 30)) / 30), y: size.height * (0.9 - 0.8 * CGFloat((v.1 - lo) / span)))
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                var l = ctx
                l.addFilter(.shadow(color: ncol(tint), radius: 6))
                l.stroke(p, with: .color(ncol(nmix(tint, nWhite, 0.3))), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

private extension Array where Element == Double {
    var average: Double? { isEmpty ? nil : reduce(0, +) / Double(count) }
}


/// Hours at rest in tension (Baevsky index above 150) against calm hours, over the last days
enum AutonomicRatio {
    static func week(_ loads: [DayLoad], days: Int = 7) -> (ratio: Double, calm: Int, tense: Int)? {
        let since = DayKey.key(Date().addingTimeInterval(-Double(days) * 86400))
        var calm = 0, tense = 0
        for l in loads where l.key >= since {
            for v in l.stressHourly ?? [] where v >= 0 {
                if v > 150 { tense += 1 } else { calm += 1 }
            }
        }
        guard calm + tense >= 6 else { return nil }
        return (Double(tense) / Double(max(calm, 1)), calm, tense)
    }
}
