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
                WorldTitle(text: "Ta VFC", tint: P[1])
                HStack(spacing: 10) {
                    tile("Nuit", engine.lastNight?.rmssd.map { "\(Int($0.rounded()))" } ?? "—", "ms", P)
                    tile("Ta normale", engine.hrvNormalMean.map { "\(Int($0.rounded()))" } ?? "—", "ms", P)
                }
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
                NavigationLink { RecoveryPage() } label: {
                    HStack {
                        Image(systemName: "drop").foregroundStyle(.white.opacity(0.85))
                        Text("Récupération et bilan du jour").font(.system(size: 15, design: .serif)).foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                    }
                    .worldCard(P[0])
                }
                .buttonStyle(.plain)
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

/// Breathe slowly with the nectar; watch your nervous system tip towards calm, live from the strap
struct BreathExerciseView: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @State private var started: Date?
    @State private var orb = NectarOrb()
    @State private var startRM: Double?
    @State private var startHR: Double?
    @State private var lastPhase = -1
    private let th = IrisThemes.theme(.breath)
    private let inhale = 4.0, exhale = 6.0, total = 180.0
    private let soft = UIImpactFeedbackGenerator(style: .soft)

    var body: some View {
        let P = th.pal
        GeometryReader { geo in
            TimelineView(.animation) { tl in
                let now = tl.date
                let el = started.map { now.timeIntervalSince($0) } ?? 0
                let cyc = el.truncatingRemainder(dividingBy: inhale + exhale)
                let inPh = cyc < inhale
                let guide = started == nil ? 0.4 : (inPh ? 0.25 + 0.5 * easeInOut(cyc / inhale) : 0.75 - 0.5 * easeInOut((cyc - inhale) / exhale))
                let st = AutonomicState.now(engine: engine, polar: polar)
                let clarity = started == nil ? 0.4 : max(0.2, st.balance)
                ZStack {
                    Canvas { ctx, size in
                        let c = CGPoint(x: size.width / 2, y: size.height * 0.42)
                        let r = min(size.width, size.height) * 0.3
                        let t = now.timeIntervalSinceReferenceDate
                        orb.step(t, tilt: MotionHub.shared.tilt, pulse: 0)
                        let calm = (0..<4).map { nmix(P[$0], nmix(SIMD3(255, 214, 140), nWhite, 0.2), (clarity - 0.4) * 0.8) }
                        for j in 0..<5 {
                            let k = (t / 8 + Double(j) / 5).truncatingRemainder(dividingBy: 1)
                            let rr = r * (1.05 + k * 1.2)
                            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)), with: .color(ncol(calm[2], 0.2 * (1 - k))), lineWidth: 1)
                        }
                        let rg = r * (1.0 + 0.12 * (guide - 0.5) * 2)
                        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rg - 14, y: c.y - rg - 14, width: (rg + 14) * 2, height: (rg + 14) * 2)), with: .color(.white.opacity(0.35)), lineWidth: 1.5)
                        orb.draw(&ctx, c: c, r: r, level: guide, pal: calm, now: t, glow: 0.5 + 0.5 * clarity)
                    }
                    VStack(spacing: 10) {
                        Spacer().frame(height: geo.size.height * 0.68)
                        Text(started == nil ? "Prêt ?" : (el >= total ? "Terminé" : (inPh ? "Inspire" : "Expire")))
                            .font(.system(size: 36, weight: .thin, design: .serif)).foregroundStyle(.white)
                        if let s = started, el < total {
                            Text(String(format: "%d:%02d · %@", Int(total - el) / 60, Int(total - el) % 60, st.live ? "\(st.word.lowercased())" : "mets la ceinture pour voir l'effet"))
                                .font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7))
                                .onChange(of: inPh) { _, v in soft.impactOccurred(intensity: v ? 0.9 : 0.5) }
                            let _ = s
                        } else if started != nil {
                            Text(result(st)).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center).padding(.horizontal)
                        } else {
                            Text("Inspire 4 secondes, expire 6 secondes, pendant 3 minutes.\nLe nectar s'éclaircit quand tu passes en parasympathique.")
                                .font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center).padding(.horizontal)
                        }
                        Button {
                            started = Date(); startRM = LiveBody.shared.rmssd(window: 60); startHR = polar.currentHR.map(Double.init); soft.prepare()
                        } label: {
                            Text(started == nil ? "Commencer" : "Recommencer").font(.system(size: 16, weight: .medium)).foregroundStyle(.white)
                                .padding(.horizontal, 40).padding(.vertical, 14)
                                .background(Capsule().fill(ncol(P[1], 0.6))).overlay(Capsule().strokeBorder(.white.opacity(0.4)))
                        }
                        .buttonStyle(PressableStyle())
                        Spacer()
                    }
                }
            }
        }
        .background { DepthBackdrop(theme: th, focus: 300) }
        .navigationTitle("Vers le calme")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .onAppear { MotionHub.shared.start(); PolarService.shared.ensureAccelerometer() }
        .onDisappear { MotionHub.shared.stop() }
    }

    private func easeInOut(_ x: Double) -> Double { 0.5 - 0.5 * cos(.pi * max(0, min(1, x))) }

    private func result(_ st: AutonomicState) -> String {
        var parts: [String] = []
        if let a = startRM, let b = st.rmssd { parts.append(String(format: "VFC %.0f → %.0f ms", a, b)) }
        if let a = startHR, let b = st.hr { parts.append(String(format: "cœur %.0f → %.0f bpm", a, b)) }
        let head = st.balance > 0.62 ? "Tu es passé en parasympathique." : "Ton système se calme : recommence une fois si besoin."
        return parts.isEmpty ? head : head + "\n" + parts.joined(separator: " · ")
    }
}
