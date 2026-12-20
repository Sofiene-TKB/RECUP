import SwiftUI
import SceneKit

private func wmix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }
private func wcol(_ v: SIMD3<Double>, _ a: Double = 1) -> Color { Color(red: v.x / 255, green: v.y / 255, blue: v.z / 255).opacity(a) }
private func wucol(_ v: SIMD3<Double>, _ a: Double = 1) -> UIColor { UIColor(red: v.x / 255, green: v.y / 255, blue: v.z / 255, alpha: a) }
private let wWhite = SIMD3<Double>(255, 255, 255)
private let wBlack = SIMD3<Double>(0, 0, 0)

extension IrisThemes {
    static func theme(_ k: ThemeKind) -> IrisTheme { all.first { $0.kind == k } ?? nectar }
    /// The universal nacre of the Nectar, for the pages that belong to no single theme
    static let nectar = IrisTheme(name: "Nectar", kind: .coach, pal: [SIMD3(58, 36, 84), SIMD3(214, 150, 226), SIMD3(255, 226, 244), SIMD3(140, 206, 255)])
}

/// Small capsule buttons, one lit
struct WorldPills<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var selection: T
    let tint: SIMD3<Double>
    var body: some View {
        HStack(spacing: 6) {
            ForEach(items, id: \.0) { v, label in
                let on = v == selection
                Button { withAnimation(.spring(response: 0.35)) { selection = v } } label: {
                    Text(label).font(.system(size: 12, weight: on ? .semibold : .light)).foregroundStyle(.white.opacity(on ? 1 : 0.65))
                        .padding(.vertical, 7).frame(maxWidth: .infinity)
                        .background(Capsule().fill(on ? wcol(tint, 0.45) : .white.opacity(0.06)))
                        .overlay(Capsule().strokeBorder(on ? wcol(wmix(tint, wWhite, 0.4), 0.7) : .clear))
                }
                .buttonStyle(.plain)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

// MARK: - A curve, in full, inside its world

struct WorldMetricView: View {
    let def: MetricDef
    let theme: IrisTheme
    @State private var period: ChartPeriod = .month
    @State private var offset = 0
    @State private var raw: [ValuePoint] = []
    @State private var pts: [ValuePoint] = []
    @State private var touched: Int?

    private var range: (start: Date, end: Date) { period.range(offset: offset) }

    var body: some View {
        let P = theme.pal
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                WorldPills(items: ChartPeriod.allCases.map { ($0, label($0)) }, selection: $period, tint: P[1])
                HStack {
                    Text(period.label(offset: offset)).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    nav("chevron.left") { offset += 1 }
                    nav("chevron.right") { offset = max(0, offset - 1) }
                }
                header(P)
                chart(P).frame(height: 260).worldCard(P[1])
                VStack(alignment: .leading, spacing: 8) {
                    Text("À propos").font(.system(size: 17, weight: .light, design: .serif)).foregroundStyle(.white)
                    Text(def.explanation).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.75))
                    Text("Fonction de bien-être et de sport, pas destinée à diagnostiquer ou traiter une maladie.")
                        .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.5))
                }
                .worldCard(P[0])
            }
            .padding(18)
        }
        .background { DepthBackdrop(theme: theme, focus: 120) }
        .navigationTitle(def.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .onAppear { recompute() }
        .onChange(of: period) { _, _ in offset = 0; touched = nil; recompute() }
        .onChange(of: offset) { _, _ in touched = nil; recompute() }
    }

    private func label(_ p: ChartPeriod) -> String {
        switch p {
        case .day: return "Jour"
        case .week: return "7 j"
        case .month: return "1 mois"
        case .quarter: return "3 mois"
        case .half: return "6 mois"
        case .year: return "1 an"
        }
    }

    private func recompute() {
        let r = range
        if period == .day, let f = def.intraday {
            let day = r.start
            DispatchQueue.global(qos: .userInitiated).async {
                let p = f(day)
                DispatchQueue.main.async { raw = p; pts = ValuePoint.thinned(p, max: 240) }
            }
        } else {
            let rr = def.inRange(r)
            raw = rr
            pts = ValuePoint.thinned(def.grouped(rr, by: period.chartGroup), max: 240)
        }
    }

    private func nav(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                .frame(width: 34, height: 34).background(Circle().fill(.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }

    private func header(_ P: [SIMD3<Double>]) -> some View {
        let sel = touched.flatMap { $0 < pts.count ? pts[$0] : nil }
        let v: Double? = sel?.value ?? def.summary(raw)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(v.map { def.format($0) } ?? "—").font(.system(size: 56, weight: .thin, design: .serif)).foregroundStyle(.white)
                    .contentTransition(.numericText())
                Text(def.unit + (sel == nil ? " · \(def.summaryLabel)" : "")).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.7))
            }
            .animation(.snappy, value: v)
            Text(sel.map { period == .day ? Fmt.time($0.date) : Fmt.day($0.date) } ?? sentence())
                .font(.system(size: 13, weight: .light)).foregroundStyle(wcol(wmix(P[2], wWhite, 0.4)))
        }
    }

    private func sentence() -> String {
        if raw.isEmpty { return "Pas de mesure sur cette période." }
        if let t = Metrics.weeklyTrend(raw), period != .day, raw.count >= 3 {
            return (t >= 0 ? "En hausse : +" : "En baisse : ") + String(format: "%.\(max(def.digits, 1))f", t) + " \(def.unit) par semaine"
        }
        return "\(raw.count) mesure\(raw.count > 1 ? "s" : "")"
    }

    private func chart(_ P: [SIMD3<Double>]) -> some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let vals = pts.map { $0.value }
            let lo = (vals.min() ?? 0), hi = max((vals.max() ?? 1), lo + 1)
            let pad = (hi - lo) * 0.15
            let y: (Double) -> CGFloat = { h - 16 - CGFloat(($0 - (lo - pad)) / ((hi + pad) - (lo - pad))) * (h - 32) }
            let x: (Int) -> CGFloat = { pts.count < 2 ? w / 2 : w * CGFloat($0) / CGFloat(pts.count - 1) }
            ZStack {
                Canvas { ctx, size in
                    for j in 0...3 {
                        let yy = 16 + (size.height - 32) * CGFloat(j) / 3
                        var g = Path(); g.move(to: CGPoint(x: 0, y: yy)); g.addLine(to: CGPoint(x: size.width, y: yy))
                        ctx.stroke(g, with: .color(.white.opacity(0.06)), lineWidth: 1)
                    }
                    guard pts.count > 1 else { return }
                    var line = Path()
                    for (i, p) in pts.enumerated() {
                        let pt = CGPoint(x: x(i), y: y(p.value))
                        if i == 0 { line.move(to: pt) } else {
                            let prev = CGPoint(x: x(i - 1), y: y(pts[i - 1].value))
                            line.addCurve(to: pt, control1: CGPoint(x: (prev.x + pt.x) / 2, y: prev.y), control2: CGPoint(x: (prev.x + pt.x) / 2, y: pt.y))
                        }
                    }
                    var area = line
                    area.addLine(to: CGPoint(x: x(pts.count - 1), y: size.height)); area.addLine(to: CGPoint(x: 0, y: size.height)); area.closeSubpath()
                    ctx.fill(area, with: .linearGradient(Gradient(colors: [wcol(P[1], 0.4), wcol(P[1], 0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                    var l = ctx
                    l.addFilter(.shadow(color: wcol(P[1]), radius: 8))
                    l.stroke(line, with: .linearGradient(Gradient(colors: [wcol(wmix(P[2], wWhite, 0.4)), wcol(wmix(P[3], wWhite, 0.3))]),
                                                         startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)),
                             style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    if let t = touched, t < pts.count {
                        let pt = CGPoint(x: x(t), y: y(pts[t].value))
                        var v = Path(); v.move(to: CGPoint(x: pt.x, y: 0)); v.addLine(to: CGPoint(x: pt.x, y: size.height))
                        ctx.stroke(v, with: .color(.white.opacity(0.3)), lineWidth: 1)
                        ctx.drawLayer { k in
                            k.addFilter(.shadow(color: wcol(P[1]), radius: 10))
                            k.fill(Path(ellipseIn: CGRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12)), with: .color(.white))
                        }
                    }
                }
                if pts.isEmpty {
                    Text("Pas de données").font(.system(size: 14, weight: .light)).foregroundStyle(.white.opacity(0.6))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                guard pts.count > 1 else { return }
                let i = Int((v.location.x / w * CGFloat(pts.count - 1)).rounded())
                touched = max(0, min(pts.count - 1, i))
            }.onEnded { _ in })
            .sensoryFeedback(.selection, trigger: touched)
        }
    }
}

// MARK: - Vitals of the night, inside the heart

struct WorldVitalsView: View {
    @EnvironmentObject var engine: AnalysisEngine
    let theme: IrisTheme

    var body: some View {
        let P = theme.pal
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Ta nuit comparée à ta normale personnelle (30 dernières nuits). Une valeur hors de ta normale peut venir d'un effort intense, d'alcool, de stress ou d'un début de maladie.")
                    .font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.75))
                ForEach(engine.vitals) { v in
                    let ok = v.inRange ?? true
                    let tint: SIMD3<Double> = ok ? P[2] : SIMD3(255, 170, 80)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(v.title).font(.system(size: 16, weight: .light, design: .serif)).foregroundStyle(.white)
                            Spacer()
                            Text(v.inRange == nil ? "Calibrage" : (ok ? "Dans ta normale" : "Hors normale"))
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(wcol(wmix(tint, wWhite, 0.3)))
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(v.value.map { String(format: "%.\(v.digits)f", $0) } ?? "—").font(.system(size: 38, weight: .thin, design: .serif)).foregroundStyle(.white)
                            Text(v.unit).font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7))
                        }
                        if let lo = v.low, let hi = v.high {
                            GeometryReader { geo in
                                let w = geo.size.width, span = (hi - lo) * 2, minV = lo - (hi - lo) / 2
                                ZStack(alignment: .leading) {
                                    Capsule().fill(.white.opacity(0.08)).frame(height: 8)
                                    Capsule().fill(LinearGradient(colors: [wcol(P[1], 0.6), wcol(P[2], 0.8)], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: w * CGFloat((hi - lo) / span), height: 8).offset(x: w * CGFloat((lo - minV) / span))
                                        .shadow(color: wcol(P[1], 0.8), radius: 6)
                                    if let val = v.value {
                                        Circle().fill(.white).frame(width: 14, height: 14).shadow(color: .white.opacity(0.8), radius: 6)
                                            .offset(x: max(0, min(w - 14, w * CGFloat((val - minV) / span) - 7)))
                                    }
                                }
                            }
                            .frame(height: 14)
                            Text(String(format: "Ta normale : %.\(v.digits)f – %.\(v.digits)f %@", lo, hi, v.unit))
                                .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
                        }
                    }
                    .worldCard(tint)
                }
                Text("SpO2 et température cutanée ne sont pas mesurées par la H10.").font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.5))
            }
            .padding(18)
        }
        .background { DepthBackdrop(theme: theme, focus: 120) }
        .navigationTitle("Signes vitaux")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
    }
}

// MARK: - The world of breath

struct BreathCore: View {
    @EnvironmentObject var polar: PolarService
    let pal: [SIMD3<Double>]
    let level: Double
    let grade: String
    let rate: Double?
    @State private var feeling = false
    @State private var orb = NectarOrb()

    var body: some View {
        let live = LiveBody.shared.breathLive ? LiveBody.shared.breathRate : nil
        return VStack(spacing: 10) {
            TimelineView(.animation) { tl in
                Canvas { ctx, size in draw(&ctx, size: size, now: tl.date) }
            }
            .frame(height: 320)
            .contentShape(Circle())
            .onLongPressGesture(minimumDuration: 0.3, maximumDistance: 40, perform: {}, onPressingChanged: { p in
                if p { feeling = true; BodyHaptics.shared.start(.breath) } else { feeling = false; BodyHaptics.shared.stop() }
            })
            .overlay {
                VStack(spacing: 0) {
                    Text((live ?? rate).map { String(format: "%.0f", $0) } ?? "—")
                        .font(.system(size: 58, weight: .thin, design: .serif)).foregroundStyle(.white).shadow(color: .black.opacity(0.55), radius: 10)
                    Text(live != nil ? "respirations /min en direct" : "respirations /min la nuit")
                        .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.85)).shadow(color: .black.opacity(0.5), radius: 4)
                    Text("nectar \(grade.lowercased())").font(.system(size: 12, design: .serif).italic())
                        .foregroundStyle(Color(red: 1, green: 0.9, blue: 0.7)).shadow(color: .black.opacity(0.6), radius: 4).padding(.top, 6)
                }
                .allowsHitTesting(false)
            }
            Text(feeling ? "Tu sens ta respiration dans ta main" : "Les poumons se gonflent avec toi · maintiens pour le sentir · penche pour le faire couler")
                .font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
        }
        .onAppear { MotionHub.shared.start(); PolarService.shared.ensureAccelerometer() }
        .onDisappear { BodyHaptics.shared.stop(); MotionHub.shared.stop() }
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, now: Date) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let t = now.timeIntervalSinceReferenceDate
        let b: Double = LiveBody.shared.breathLive ? LiveBody.shared.breath(at: now.addingTimeInterval(0.1)) : sin(t * 2 * .pi / 5)
        orb.step(t, tilt: MotionHub.shared.tilt, pulse: 0)
        let R = min(size.width, size.height) * 0.36
        let core = R * 0.7
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - R * 1.7, y: c.y - R * 1.7, width: R * 3.4, height: R * 3.4)),
                 with: .radialGradient(Gradient(colors: [wcol(pal[1], 0.35 + 0.2 * (b + 1) / 2), wcol(pal[1], 0)]), center: c, startRadius: core * 0.8, endRadius: R * 1.7))
        var lay = ctx
        lay.blendMode = .plusLighter
        for j in 0..<4 {
            let k = (t / 6 + Double(j) / 4).truncatingRemainder(dividingBy: 1)
            let rr = core * (1.1 + k * 1.1)
            lay.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)), with: .color(wcol(pal[2], 0.18 * (1 - k))), lineWidth: 1)
        }
        // the lungs inflate with you, at once: the liquid inside is carried with them, no delay
        orb.draw(&ctx, c: c, r: core * 1.25 * (1 + 0.1 * b), level: max(0.15, min(0.85, level)), pal: pal, now: t, glow: 0.6 + 0.3 * (b + 1) / 2, shape: NectarVessel.lungs, key: NectarVessel.key(.breath))
    }
}

struct BreathWorldPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    @ObservedObject private var store = BreathStore.shared
    @State private var days = 30
    @State private var situation: BreathSituation = .rest
    private let th = IrisThemes.theme(.breath)

    var body: some View {
        let P = th.pal
        let reading = NectarLab.reading(.breath, engine: engine, tests: tests, logs: logs, polar: polar)
        let lvl = reading?.level ?? 0.3
        let defs = Metrics.catalog(engine: engine, tests: tests)
        ScrollView {
            VStack(spacing: 18) {
                BreathCore(pal: P, level: lvl, grade: NectarGrade.names[NectarGrade.grade(lvl)],
                           rate: store.average(.night, days: 7) ?? store.average(.all, days: 7)).padding(.top, 4)
                HStack(spacing: 10) {
                    tile("La nuit, 7 j", store.average(.night, days: 7), P)
                    tile("Au repos, 7 j", store.average(.rest, days: 7), P)
                }
                WorldTitle(text: "Tes moyennes de respiration", tint: P[1])
                VStack(spacing: 14) {
                    WorldPills(items: [(7, "7 j"), (30, "1 mois"), (90, "3 mois"), (180, "6 mois"), (365, "1 an")], selection: $days, tint: P[1])
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(BreathSituation.allCases) { s in
                            let on = s == situation
                            Button { withAnimation(.spring(response: 0.35)) { situation = s } } label: {
                                VStack(spacing: 3) {
                                    Text(store.average(s, days: days).map { String(format: "%.1f", $0) } ?? "—")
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
                    WorldCurve(title: situation.title, values: store.series(situation, days: days).map { $0.value }, unit: "/min", tint: P[2])
                    TierSpine(scale: .resp(situation), value: store.average(situation, days: days), tint: P[1]).id(situation)
                    Text("Repos : éveillé et immobile. Nuit : pendant le sommeil. Activité : quand le cœur monte ou que tu bouges, si le rythme de la poitrine est net. Global : toutes les minutes mesurées.")
                        .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
                    if store.computing { ProgressView().tint(.white) }
                }
                .worldCard(P[1])
                WorldTitle(text: "Courbes", tint: P[1])
                if let d = defs.first(where: { $0.id == "respNight" }) {
                    NavigationLink { WorldMetricView(def: d, theme: th) } label: {
                        WorldCurve(title: "Respiration la nuit", values: engine.nights.suffix(30).compactMap { $0.resp }, unit: "/min", tint: P[1]).worldCard(P[1])
                    }
                    .buttonStyle(.plain)
                }
                if let d = defs.first(where: { $0.id == "respDay" }) {
                    NavigationLink { WorldMetricView(def: d, theme: th) } label: {
                        WorldCurve(title: "Respiration au repos", values: engine.loads.suffix(30).compactMap { $0.respRest }, unit: "/min", tint: P[2]).worldCard(P[2])
                    }
                    .buttonStyle(.plain)
                }
                WorldTitle(text: "Pratiquer", tint: P[1])
                link("Vers le calme : passer en parasympathique", "leaf", P) { BreathExerciseView() }
                link("Respiration guidée", "wind", P) { BreathingSessionView() }
                link("Étude détaillée de la respiration", "chart.xyaxis.line", P) { RespirationView() }
            }
            .padding(.horizontal, 18).padding(.bottom, 40)
        }
        .background { DepthBackdrop(theme: th, focus: 190) }
        .navigationTitle("Souffle")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .onAppear { store.refresh(nights: engine.nights); PolarService.shared.ensureAccelerometer() }
    }

    private func tile(_ title: String, _ v: Double?, _ P: [SIMD3<Double>]) -> some View {
        VStack(spacing: 4) {
            Text(v.map { String(format: "%.1f", $0) } ?? "—").font(.system(size: 30, weight: .thin, design: .serif)).foregroundStyle(.white)
            Text(title).font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity).worldCard(P[1])
    }

    private func link<D: View>(_ title: String, _ icon: String, _ P: [SIMD3<Double>], @ViewBuilder dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            HStack {
                Image(systemName: icon).foregroundStyle(.white.opacity(0.85))
                Text(title).font(.system(size: 15, design: .serif)).foregroundStyle(.white)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
            }
            .worldCard(P[0])
        }
        .buttonStyle(.plain)
    }
}

// MARK: - The world of the body: fatigue, muscle by muscle

/// How tired each part of the body is, 0 fresh … 1 very loaded
struct BodyFatigue {
    var legs = 0.0, calves = 0.0, core = 0.0, arms = 0.0, nerves = 0.0

    @MainActor
    static func compute(engine: AnalysisEngine, tests: TestStore) -> BodyFatigue {
        var f = BodyFatigue()
        let keys = (0..<4).map { DayKey.key(Date().addingTimeInterval(-Double($0) * 86400)) }
        let w = [1.0, 0.6, 0.3, 0.12]
        var load = 0.0
        for (i, k) in keys.enumerated() {
            if let d = engine.loads.first(where: { $0.key == k }), let e = d.effort { load += e / 100 * w[i] }
        }
        let since = Date().addingTimeInterval(-48 * 3600)
        let jumps = tests.results.filter { $0.date > since && [.cmj, .sj, .approach, .dropJump, .fvJump].contains($0.kind) }.count
        let sprints = tests.results.filter { $0.date > since && [.sprint, .braking].contains($0.kind) }.count
        f.legs = min(1, load * 0.8 + Double(jumps) * 0.06 + Double(sprints) * 0.08)
        f.calves = min(1, load * 0.6 + Double(jumps) * 0.09 + Double(sprints) * 0.05)
        f.core = min(1, load * 0.45 + Double(jumps) * 0.02)
        f.arms = min(1, load * 0.3)
        if let rm = engine.lastNight?.rmssd, let mean = engine.hrvNormalMean, mean > 0 {
            f.nerves = max(0, min(1, 0.45 - (rm / mean - 1) * 2.2))
        } else { f.nerves = 0.3 }
        return f
    }

    func value(_ zone: String) -> Double {
        switch zone {
        case "Jambes": return legs
        case "Mollets": return calves
        case "Tronc": return core
        case "Bras": return arms
        default: return nerves
        }
    }
}

/// A body of glass that turns slowly; each part glows from cool (fresh) to fire (loaded)
struct BodyScanView: UIViewRepresentable {
    let fatigue: BodyFatigue
    let tint: SIMD3<Double>
    @Binding var picked: String?

    func makeCoordinator() -> Coord { Coord(self) }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.backgroundColor = .clear
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 120
        v.allowsCameraControl = true
        v.defaultCameraController.interactionMode = .orbitTurntable
        v.defaultCameraController.maximumVerticalAngle = 20
        v.defaultCameraController.minimumVerticalAngle = -10
        v.scene = buildScene()
        v.autoenablesDefaultLighting = false
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coord.tap(_:)))
        v.addGestureRecognizer(tap)
        context.coordinator.view = v
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        context.coordinator.parent = self
        guard let root = v.scene?.rootNode else { return }
        root.enumerateChildNodes { n, _ in
            guard let z = n.name, let m = n.geometry?.firstMaterial else { return }
            let col = color(for: fatigue.value(z), picked: picked == z)
            m.emission.contents = col
        }
    }

    private func color(for f: Double, picked: Bool) -> UIColor {
        let fresh = SIMD3<Double>(90, 210, 255), mid = SIMD3<Double>(255, 196, 90), hot = SIMD3<Double>(255, 60, 70)
        let c = f < 0.5 ? wmix(fresh, mid, f * 2) : wmix(mid, hot, (f - 0.5) * 2)
        return wucol(c, 1).withAlphaComponent(1).multiplied(picked ? 1.0 : 0.62)
    }

    private func buildScene() -> SCNScene {
        let s = SCNScene()
        let body = SCNNode()
        body.name = "body"
        func part(_ g: SCNGeometry, _ zone: String, _ pos: SCNVector3, _ rot: SCNVector3 = SCNVector3Zero) {
            let m = SCNMaterial()
            m.lightingModel = .physicallyBased
            m.diffuse.contents = UIColor(white: 0.06, alpha: 1)
            m.metalness.contents = 0.6
            m.roughness.contents = 0.18
            m.transparency = 0.92
            m.emission.contents = UIColor.cyan
            m.emission.intensity = 0.9
            g.firstMaterial = m
            let n = SCNNode(geometry: g)
            n.name = zone
            n.position = pos
            n.eulerAngles = rot
            body.addChildNode(n)
        }
        if let scan = BodyModelStore.node(fatigue: fatigue, colors: { color(for: $0, picked: true) }) {
            body.addChildNode(scan)
        } else {
        part(SCNSphere(radius: 0.11), "Nerfs", SCNVector3(0, 1.62, 0))
        part(SCNCapsule(capRadius: 0.045, height: 0.14), "Nerfs", SCNVector3(0, 1.48, 0))
        part(SCNCapsule(capRadius: 0.16, height: 0.55), "Tronc", SCNVector3(0, 1.17, 0))
        part(SCNCapsule(capRadius: 0.14, height: 0.3), "Tronc", SCNVector3(0, 0.88, 0))
        for side in [-1.0, 1.0] {
            let sx = Float(side)
            part(SCNCapsule(capRadius: 0.05, height: 0.33), "Bras", SCNVector3(0.24 * sx, 1.24, 0), SCNVector3(0, 0, 0.12 * sx))
            part(SCNCapsule(capRadius: 0.042, height: 0.3), "Bras", SCNVector3(0.28 * sx, 0.95, 0.02), SCNVector3(0, 0, 0.05 * sx))
            part(SCNCapsule(capRadius: 0.085, height: 0.46), "Jambes", SCNVector3(0.1 * sx, 0.55, 0))
            part(SCNCapsule(capRadius: 0.06, height: 0.42), "Mollets", SCNVector3(0.1 * sx, 0.18, -0.01))
            part(SCNCapsule(capRadius: 0.035, height: 0.16), "Mollets", SCNVector3(0.1 * sx, -0.04, 0.05), SCNVector3(Float.pi / 2, 0, 0))
        }
        }
        body.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 24)))
        s.rootNode.addChildNode(body)
        let cam = SCNNode()
        cam.camera = SCNCamera()
        cam.camera?.fieldOfView = 32
        cam.camera?.wantsHDR = true
        cam.camera?.bloomIntensity = 1.2
        cam.camera?.bloomThreshold = 0.4
        cam.camera?.bloomBlurRadius = 10
        cam.position = SCNVector3(0, 0.85, 3.4)
        cam.look(at: SCNVector3(0, 0.82, 0))
        s.rootNode.addChildNode(cam)
        let key = SCNNode(); key.light = SCNLight(); key.light?.type = .directional; key.light?.intensity = 900
        key.eulerAngles = SCNVector3(-0.6, 0.5, 0); s.rootNode.addChildNode(key)
        let rim = SCNNode(); rim.light = SCNLight(); rim.light?.type = .directional; rim.light?.intensity = 1200
        rim.light?.color = wucol(wmix(tint, wWhite, 0.5)); rim.eulerAngles = SCNVector3(0.2, Float.pi, 0); s.rootNode.addChildNode(rim)
        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 150; s.rootNode.addChildNode(amb)
        return s
    }

    final class Coord: NSObject {
        var parent: BodyScanView
        weak var view: SCNView?
        init(_ p: BodyScanView) { parent = p }
        @objc func tap(_ g: UITapGestureRecognizer) {
            guard let v = view else { return }
            let hits = v.hitTest(g.location(in: v), options: nil)
            var z = hits.first?.node.name
            if z == "scan", let w = hits.first?.worldCoordinates {
                let h = (Double(w.y) + 0.12) / 1.75
                z = h > 0.86 ? "Nerfs" : h > 0.52 ? "Tronc" : h > 0.28 ? "Jambes" : "Mollets"
            }
            DispatchQueue.main.async { self.parent.picked = (z == "body") ? nil : z }
        }
    }
}

private extension UIColor {
    func multiplied(_ k: Double) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: r * CGFloat(k), green: g * CGFloat(k), blue: b * CGFloat(k), alpha: a)
    }
}

struct PhysiqueWorldPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    @ObservedObject private var aims = AimStore.shared
    @State private var target: Double = AimStore.shared.target(.effort) ?? 55
    @State private var zone = 2
    @State private var picked: String?
    @State private var startSport = false
    private let th = IrisThemes.theme(.effort)

    @State private var scanning = false
    @State private var scanVersion = 0
    @State private var page = 0

    var body: some View {
        let P = th.pal
        let fat = BodyFatigue.compute(engine: engine, tests: tests)
        TabView(selection: $page) {
            bodyPage(fat, P).tag(0)
            infoPage(P).tag(1)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .background { DepthBackdrop(theme: th, focus: 260) }
        .navigationTitle(page == 0 ? "Corps" : "Physique")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .navigationDestination(isPresented: $startSport) { SportPickerView() }
        .fullScreenCover(isPresented: $scanning, onDismiss: { scanVersion += 1 }) { BodyCaptureView() }
    }

    private func bodyPage(_ fat: BodyFatigue, _ P: [SIMD3<Double>]) -> some View {
        ZStack {
            BodyScanView(fatigue: fat, tint: P[1], picked: $picked).id(scanVersion).ignoresSafeArea()
            VStack(spacing: 10) {
                legend.padding(.horizontal, 30).padding(.top, 8)
                Spacer()
                zoneCard(fat, P).padding(.horizontal, 16)
                HStack(spacing: 10) {
                    Button { scanning = true } label: {
                        Label(BodyModelStore.exists ? "Refaire mon scan" : "Scanner mon corps", systemImage: "viewfinder")
                            .font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                            .padding(.horizontal, 18).padding(.vertical, 12)
                            .background(Capsule().fill(.ultraThinMaterial)).overlay(Capsule().strokeBorder(.white.opacity(0.35)))
                    }
                    .buttonStyle(PressableStyle())
                    Spacer()
                    Text("glisse à gauche · infos →").font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
                }
                .padding(.horizontal, 18).padding(.bottom, 44)
            }
        }
    }

    private func infoPage(_ P: [SIMD3<Double>]) -> some View {
        let now = engine.todayLoad?.effort ?? 0
        let defs = Metrics.catalog(engine: engine, tests: tests)
        return ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    VesselHero(kind: .effort, level: min(1, max(0.1, now / max(target, 1))), height: 330, scale: 0.46)
                    VStack(spacing: 2) {
                        Text("nectar de l'effort").font(.system(size: 12, design: .serif).italic()).foregroundStyle(Color(red: 1, green: 0.86, blue: 0.6))
                    }
                    .offset(y: 158).allowsHitTesting(false)
                }
                CardiacLoadCard(tint: P[1])
                WorldTitle(text: "Effort du jour", tint: P[1])
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(Int(now.rounded()))").font(.system(size: 56, weight: .thin, design: .serif)).foregroundStyle(.white)
                        Text("/ 100 · cible \(Int(target))").font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.7))
                    }
                    GeometryReader { geo in
                        let w = geo.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.08)).frame(height: 10)
                            Capsule().fill(LinearGradient(colors: [wcol(P[1]), wcol(P[3])], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(10, w * CGFloat(min(1, now / 100))), height: 10).shadow(color: wcol(P[1]), radius: 8)
                            Circle().fill(.white).frame(width: 22, height: 22).shadow(color: wcol(P[3], 0.9), radius: 8)
                                .offset(x: w * CGFloat(target / 100) - 11)
                                .gesture(DragGesture().onChanged { v in target = max(0, min(100, (Double(v.location.x / w) * 100).rounded())) }
                                    .onEnded { _ in aims.set(.effort, target) })
                        }
                    }
                    .frame(height: 22)
                    .sensoryFeedback(.selection, trigger: Int(target / 5))
                    Text("Fais glisser la perle pour fixer ta cible d'effort du jour.").font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
                }
                .worldCard(P[1])
                WorldTitle(text: "Zones cardiaques", tint: P[1])
                zones(P)
                Button { startSport = true } label: {
                    HStack { Image(systemName: "play.fill"); Text("Démarrer une séance").font(.system(size: 16, weight: .medium)) }
                        .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(Capsule().fill(LinearGradient(colors: [wcol(P[1]), wcol(P[2])], startPoint: .leading, endPoint: .trailing)))
                        .shadow(color: wcol(P[1], 0.7), radius: 16)
                }
                .buttonStyle(PressableStyle())
                WorldTitle(text: "Courbes et historique", tint: P[1])
                if let d = defs.first(where: { $0.id == "effort" }) {
                    NavigationLink { WorldMetricView(def: d, theme: th) } label: {
                        WorldCurve(title: "Effort", values: engine.loads.suffix(30).compactMap { $0.effort }, unit: "", tint: P[1]).worldCard(P[1])
                    }
                    .buttonStyle(.plain)
                }
                link("Séances détectées", "list.bullet", P) { WorkoutsListView() }
                link("Séances sport (GPS, sauts)", "figure.basketball", P) { SportHistoryView() }
                link("Comment l'effort est calculé", "function", P) { EffortDetailView() }
            }
            .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 60)
        }
    }

    private func zoneCard(_ f: BodyFatigue, _ P: [SIMD3<Double>]) -> some View {
        let z = picked ?? "Jambes"
        let v = f.value(z)
        let word = v > 0.7 ? "très chargé" : v > 0.45 ? "chargé" : v > 0.2 ? "légèrement sollicité" : "frais"
        let advice: String = {
            switch z {
            case "Nerfs": return v > 0.5 ? "Ton système nerveux récupère : évite l'explosivité maximale aujourd'hui." : "Système nerveux disponible : bon jour pour l'explosivité."
            case "Jambes", "Mollets": return v > 0.5 ? "Laisse 24 à 48 h avant de nouveaux sauts ou sprints." : "Prêtes pour des sauts et des sprints."
            default: return v > 0.5 ? "Mobilité et récupération active conseillées." : "Disponible pour travailler."
            }
        }()
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(z == "Nerfs" ? "Système nerveux" : z).font(.system(size: 17, weight: .light, design: .serif)).foregroundStyle(.white)
                Spacer()
                Text("\(Int((v * 100).rounded())) % · \(word)").font(.system(size: 12, weight: .medium)).foregroundStyle(wcol(wmix(P[3], wWhite, 0.3)))
            }
            Text(advice).font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.75))
            if picked == nil { Text("Touche une partie du corps · glisse pour le faire tourner").font(.system(size: 10, weight: .light)).foregroundStyle(.white.opacity(0.5)) }
        }
        .worldCard(P[1])
    }

    private var legend: some View {
        HStack(spacing: 8) {
            Text("frais").font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.7))
            Capsule().fill(LinearGradient(colors: [Color(red: 0.35, green: 0.82, blue: 1), Color(red: 1, green: 0.77, blue: 0.35), Color(red: 1, green: 0.24, blue: 0.27)],
                                          startPoint: .leading, endPoint: .trailing)).frame(height: 6)
            Text("chargé").font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.7))
        }
        .padding(.horizontal, 8)
    }

    private func zones(_ P: [SIMD3<Double>]) -> some View {
        let lo: Double = [0.5, 0.6, 0.7, 0.8, 0.9][zone - 1]
        let names = ["Récupération", "Endurance", "Tempo", "Seuil", "Maximum"]
        let effects = ["Récupérer activement, sans fatigue", "Fond, endurance, brûler les graisses", "Tenir un rythme soutenu plus longtemps",
                       "Repousser ton seuil, efforts de match", "Vitesse et puissance maximales, très court"]
        return VStack(alignment: .leading, spacing: 12) {
            WorldPills(items: (1...5).map { ($0, "Z\($0)") }, selection: $zone, tint: P[1])
            Text(names[zone - 1]).font(.system(size: 22, weight: .light, design: .serif)).foregroundStyle(.white)
            Text("\(AimMath.bpm(lo)) – \(AimMath.bpm(lo + 0.1)) bpm").font(.system(size: 26, weight: .thin, design: .serif)).foregroundStyle(wcol(wmix(P[2], wWhite, 0.3)))
            Text(effects[zone - 1]).font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.75))
        }
        .worldCard(P[2])
    }

    private func link<D: View>(_ title: String, _ icon: String, _ P: [SIMD3<Double>], @ViewBuilder dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            HStack {
                Image(systemName: icon).foregroundStyle(.white.opacity(0.85))
                Text(title).font(.system(size: 15, design: .serif)).foregroundStyle(.white)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
            }
            .worldCard(P[0])
        }
        .buttonStyle(.plain)
    }
}
