import SwiftUI
import AVFoundation

private func xmix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }
private func xcol(_ v: SIMD3<Double>, _ a: Double = 1) -> Color { Color(red: v.x / 255, green: v.y / 255, blue: v.z / 255).opacity(a) }
private let xWhite = SIMD3<Double>(255, 255, 255)

// MARK: - The vessel of a theme, alive, at the top of its world

struct VesselHero: View {
    let kind: ThemeKind
    let level: Double
    var height: CGFloat = 300
    var scale: CGFloat = 0.42
    var pulse: () -> Double = { 0 }
    @State private var orb = NectarOrb()

    var body: some View {
        let P = IrisThemes.theme(kind).pal
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r = min(size.width, size.height) * scale
                let p = pulse()
                orb.step(t, tilt: 0, pulse: p)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 1.8, y: c.y - r * 1.8, width: r * 3.6, height: r * 3.6)),
                         with: .radialGradient(Gradient(colors: [xcol(P[1], 0.38), xcol(P[1], 0)]), center: c, startRadius: r * 0.5, endRadius: r * 1.8))
                var g = ctx
                g.blendMode = .plusLighter
                for i in 0..<110 {
                    let a = Double(i) * 2.399 + t * 0.03
                    let rr = r * (1.1 + 0.45 * abs(sin(Double(i) * 3.1)))
                    let tw = 0.3 + 0.7 * pow(0.5 + 0.5 * sin(t * (0.8 + Double(i % 7) * 0.3) + Double(i)), 3)
                    let s = 0.6 + 1.1 * tw
                    g.fill(Path(ellipseIn: CGRect(x: c.x + cos(a) * rr - s, y: c.y + sin(a) * rr - s, width: s * 2, height: s * 2)),
                           with: .color(Color(red: 1, green: 0.86, blue: 0.58).opacity(tw * 0.75)))
                }
                orb.draw(&ctx, c: c, r: r, level: level, pal: P, now: t, glow: 0.7 + 0.3 * p, shape: NectarVessel.shape(kind), key: NectarVessel.key(kind))
                if kind == .effort {
                    let tf = CGAffineTransform(scaleX: r, y: r).concatenating(CGAffineTransform(translationX: c.x, y: c.y))
                    var f = ctx
                    f.clip(to: NectarVessel.muscle.applying(tf))
                    f.blendMode = .plusLighter
                    f.stroke(NectarVessel.fibres.applying(tf), with: .color(xcol(xmix(P[2], xWhite, 0.5), 0.32)), lineWidth: 0.7)
                    var e = ctx
                    e.clip(to: NectarVessel.muscle.applying(tf))
                    e.stroke(NectarVessel.fibres.applying(tf), with: .color(.black.opacity(0.18)), lineWidth: 0.4)
                }
            }
        }
        .frame(height: height)
        .onAppear { MotionHub.shared.start() }
        .onDisappear { MotionHub.shared.stop() }
    }
}

private func worldLink<D: View>(_ title: String, _ icon: String, _ tint: SIMD3<Double>, @ViewBuilder dest: @escaping () -> D) -> some View {
    NavigationLink { dest() } label: {
        HStack {
            Image(systemName: icon).foregroundStyle(.white.opacity(0.85))
            Text(title).font(.system(size: 15, design: .serif)).foregroundStyle(.white)
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
        }
        .worldCard(tint)
    }
    .buttonStyle(.plain)
}

private func worldTile(_ title: String, _ value: String, _ unit: String, _ tint: SIMD3<Double>) -> some View {
    VStack(spacing: 4) {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value).font(.system(size: 28, weight: .thin, design: .serif)).foregroundStyle(.white)
            Text(unit).font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
        }
        Text(title).font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.7))
    }
    .frame(maxWidth: .infinity).worldCard(tint)
}

private extension View {
    func worldScreen(_ title: String, _ th: IrisTheme, focus: CGFloat = 190) -> some View {
        self.background { DepthBackdrop(theme: th, focus: focus) }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .preferredColorScheme(.dark)
    }
}

// MARK: - Sleep

struct SleepWorldPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    private let th = IrisThemes.theme(.sleep)

    var body: some View {
        let P = th.pal
        let n = engine.lastNight
        let reading = NectarLab.reading(.sleep, engine: engine, tests: tests, logs: logs, polar: polar)
        let defs = Metrics.catalog(engine: engine, tests: tests)
        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    VesselHero(kind: .sleep, level: reading?.level ?? 0.3)
                    VStack(spacing: 2) {
                        Text(n.map { Fmt.hours(Double($0.asleepMin) / 60) } ?? "—").font(.system(size: 46, weight: .thin, design: .serif)).foregroundStyle(.white)
                        Text(n?.sleepScore.map { "score \($0)" } ?? "dernière nuit").font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.8))
                        Text("nectar \(NectarGrade.names[NectarGrade.grade(reading?.level ?? 0.3)].lowercased())").font(.system(size: 12, design: .serif).italic())
                            .foregroundStyle(Color(red: 1, green: 0.88, blue: 0.62)).padding(.top, 4)
                    }
                    .shadow(color: .black.opacity(0.6), radius: 8).allowsHitTesting(false)
                }
                NightRecapCard(tint: P[1])
                if let n = n, n.found {
                    HStack(spacing: 10) {
                        worldTile("Coucher", Fmt.time(n.startDate), "", P[1])
                        worldTile("Réveil", Fmt.time(n.endDate), "", P[1])
                    }
                    WorldTitle(text: "Tes phases", tint: P[1])
                    VStack(alignment: .leading, spacing: 12) {
                        Hypnogram(hypno: n.hypno ?? "", start: n.startDate, pal: P)
                        HStack(spacing: 8) {
                            phase("Profond", n.deepMin, P[0])
                            phase("Paradoxal", n.remMin, P[3])
                            phase("Léger", n.lightMin, P[2])
                            phase("Éveil", n.awakeMin, SIMD3(255, 190, 120))
                        }
                    }
                    .worldCard(P[1])
                    HStack(spacing: 10) {
                        worldTile("Cœur au repos", n.rhr.map { "\(Int($0.rounded()))" } ?? "—", "bpm", P[1])
                        worldTile("Respiration", n.resp.map { String(format: "%.1f", $0) } ?? "—", "/min", P[1])
                    }
                }
                let scores = engine.nights.filter { $0.found }.suffix(7).compactMap { $0.sleepScore }
                let avgS = scores.isEmpty ? nil : Double(scores.reduce(0, +)) / Double(scores.count)
                WorldTitle(text: "Objectif de sommeil", tint: P[1])
                TierSpine(scale: .sleepScore, value: avgS, tint: P[1]).worldCard(P[1])
                let debt = engine.sleepDebt
                VStack(alignment: .leading, spacing: 6) {
                    Text("Dette de sommeil").font(.system(size: 17, weight: .light, design: .serif)).foregroundStyle(.white)
                    Text(Fmt.hours(debt.debtMin / 60)).font(.system(size: 34, weight: .thin, design: .serif)).foregroundStyle(.white)
                    Text("Besoin estimé cette nuit : \(Fmt.hours(debt.needTonightMin / 60))").font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7))
                }
                .worldCard(P[0])
                WorldTitle(text: "Courbes", tint: P[1])
                ForEach(["sleep", "sleepScore", "deep", "rem"], id: \.self) { id in
                    if let d = defs.first(where: { $0.id == id }) {
                        NavigationLink { WorldMetricView(def: d, theme: th) } label: {
                            WorldCurve(title: d.title, values: d.inRange(ChartPeriod.month.range(offset: 0)).map { $0.value }, unit: d.unit, tint: P[1]).worldCard(P[1])
                        }
                        .buttonStyle(.plain)
                    }
                }
                worldLink("Détail de chaque nuit", "moon.stars", P[0]) { NightView() }
            }
            .padding(.horizontal, 18).padding(.bottom, 40)
        }
        .worldScreen("Sommeil", th)
    }

    private func phase(_ name: String, _ min: Int?, _ c: SIMD3<Double>) -> some View {
        VStack(spacing: 3) {
            Circle().fill(xcol(c)).frame(width: 8, height: 8).shadow(color: xcol(c), radius: 4)
            Text(min.map { Fmt.hours(Double($0) / 60) } ?? "—").font(.system(size: 13, weight: .light)).foregroundStyle(.white)
            Text(name).font(.system(size: 10, weight: .light)).foregroundStyle(.white.opacity(0.65))
        }
        .frame(maxWidth: .infinity)
    }
}

/// The night as a line of light that goes down into deep sleep and up into wake. Slide a finger along it to read each minute.
struct Hypnogram: View {
    let hypno: String
    let start: Date
    let pal: [SIMD3<Double>]
    @State private var at: CGFloat?
    @State private var width: CGFloat = 1

    private static func level(_ c: Character) -> Double? { switch c { case "W": return 0; case "R": return 1; case "L": return 2; case "D": return 3; default: return nil } }
    private static func name(_ c: Character) -> String { switch c { case "W": return "Éveil"; case "R": return "Paradoxal"; case "L": return "Léger"; case "D": return "Profond"; default: return "Non mesuré" } }
    private func colour(_ c: Character) -> SIMD3<Double> { switch c { case "W": return SIMD3(255, 190, 120); case "R": return pal[3]; case "L": return pal[2]; default: return pal[1] } }

    @ViewBuilder
    private func readout(_ chars: [Character]) -> some View {
        if let a = at, chars.count > 1 {
            let span = phaseSpan(chars, a)
            let c = chars[span.i]
            HStack(spacing: 8) {
                Circle().fill(xcol(colour(c))).frame(width: 8, height: 8)
                Text("\(Fmt.time(start.addingTimeInterval(Double(span.i) * 60))) · \(Hypnogram.name(c))").font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                Spacer()
                Text("de \(Fmt.time(start.addingTimeInterval(Double(span.j) * 60))) à \(Fmt.time(start.addingTimeInterval(Double(span.e + 1) * 60))) · \(span.e - span.j + 1) min")
                    .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.7))
            }
        } else {
            Text("Glisse le doigt sur la courbe pour lire chaque minute de ta nuit").font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.55))
        }
    }

    private func phaseSpan(_ chars: [Character], _ a: CGFloat) -> (i: Int, j: Int, e: Int) {
        let i = max(0, min(chars.count - 1, Int(a / max(1, width) * CGFloat(chars.count - 1))))
        let c = chars[i]
        var j = i; while j > 0 && chars[j - 1] == c { j -= 1 }
        var e = i; while e < chars.count - 1 && chars[e + 1] == c { e += 1 }
        return (i, j, e)
    }

    var body: some View {
        let chars = Array(hypno)
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let w = geo.size.width
                let idx: Int? = at.map { chars.isEmpty ? 0 : max(0, min(chars.count - 1, Int($0 / max(1, w) * CGFloat(chars.count - 1)))) }
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, size in
                        guard chars.count > 1 else { return }
                        for j in 0...3 {
                            let y = size.height * (0.1 + 0.8 * CGFloat(j) / 3)
                            var g = Path(); g.move(to: CGPoint(x: 0, y: y)); g.addLine(to: CGPoint(x: size.width, y: y))
                            ctx.stroke(g, with: .color(.white.opacity(0.06)), lineWidth: 1)
                        }
                        var l = ctx
                        l.addFilter(.shadow(color: xcol(pal[1]), radius: 5))
                        var prev: CGPoint?
                        for (i, c) in chars.enumerated() {
                            guard let lv = Hypnogram.level(c) else { prev = nil; continue }
                            let p = CGPoint(x: size.width * CGFloat(i) / CGFloat(chars.count - 1), y: size.height * (0.1 + 0.8 * CGFloat(lv) / 3))
                            if let q = prev {
                                var seg = Path(); seg.move(to: q); seg.addLine(to: CGPoint(x: p.x, y: q.y)); seg.addLine(to: p)
                                l.stroke(seg, with: .color(xcol(xmix(colour(c), xWhite, 0.2))), lineWidth: 2)
                            }
                            prev = p
                        }
                        if let i = idx {
                            let x = size.width * CGFloat(i) / CGFloat(chars.count - 1)
                            var line = Path(); line.move(to: CGPoint(x: x, y: 0)); line.addLine(to: CGPoint(x: x, y: size.height))
                            ctx.stroke(line, with: .color(.white.opacity(0.7)), lineWidth: 1)
                            if let lv = Hypnogram.level(chars[i]) {
                                let y = size.height * (0.1 + 0.8 * CGFloat(lv) / 3)
                                var gl = ctx
                                gl.addFilter(.shadow(color: xcol(colour(chars[i])), radius: 8))
                                gl.fill(Path(ellipseIn: CGRect(x: x - 5, y: y - 5, width: 10, height: 10)), with: .color(.white))
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(["Éveil", "Paradoxal", "Léger", "Profond"], id: \.self) { t in
                            Text(t).font(.system(size: 9, weight: .light)).foregroundStyle(.white.opacity(0.35)).frame(height: geo.size.height * 0.8 / 3, alignment: .top)
                        }
                    }
                    .offset(y: geo.size.height * 0.1 - 12)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in width = w; at = max(0, min(w, v.location.x)) }.onEnded { _ in withAnimation(.easeOut(duration: 0.4)) { at = nil } })
                .sensoryFeedback(.selection, trigger: idx.map { Hypnogram.name(chars[$0]) } ?? "")
            }
            .frame(height: 130)
            readout(chars)
            .frame(height: 20)
        }
    }
}

// MARK: - Performance

struct PerformanceWorldPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    private let th = IrisThemes.theme(.performance)

    var body: some View {
        let P = th.pal
        let reading = NectarLab.reading(.performance, engine: engine, tests: tests, logs: logs, polar: polar)
        let f = JumpForecast.compute(results: tests.results, charges: engine.chargeMap, lastNight: engine.lastNight)
        let best = tests.best(.cmj, key: "h")
        let cmjs = tests.results.filter { $0.kind == .cmj }.sorted { $0.date < $1.date }.suffix(30).compactMap { $0.values["h"] }
        let recent = tests.results.sorted { $0.date > $1.date }.prefix(6)
        let defs = Metrics.catalog(engine: engine, tests: tests)
        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    VesselHero(kind: .performance, level: reading?.level ?? 0.3)
                    VStack(spacing: 2) {
                        Text(f.map { String(format: "%.1f", $0.todayActual ?? $0.value) } ?? "—").font(.system(size: 46, weight: .thin, design: .serif)).foregroundStyle(.white)
                        Text(f?.todayActual != nil ? "cm mesurés aujourd'hui" : "cm prévus aujourd'hui").font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.8))
                    }
                    .shadow(color: .black.opacity(0.7), radius: 8).allowsHitTesting(false)
                }
                HStack(spacing: 10) {
                    worldTile("Record CMJ", best.map { String(format: "%.1f", $0) } ?? "—", "cm", P[1])
                    worldTile("Marge du jour", f.map { String(format: "± %.1f", $0.band) } ?? "—", "cm", P[1])
                }
                if cmjs.count > 1, let d = defs.first(where: { $0.id == "cmj" }) {
                    NavigationLink { WorldMetricView(def: d, theme: th) } label: {
                        WorldCurve(title: "Détente (CMJ)", values: Array(cmjs), unit: "cm", tint: P[1]).worldCard(P[1])
                    }
                    .buttonStyle(.plain)
                }
                WorldTitle(text: "Derniers tests", tint: P[1])
                VStack(spacing: 10) {
                    if recent.isEmpty {
                        Text("Aucun test encore : lance ton premier saut.").font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.7))
                    }
                    ForEach(Array(recent)) { r in
                        HStack {
                            Text(r.kind.title).font(.system(size: 14, design: .serif)).foregroundStyle(.white)
                            Spacer()
                            Text(r.values[r.kind.mainKey].map { String(format: "%.1f", $0) } ?? "—").font(.system(size: 15, weight: .light)).foregroundStyle(.white)
                            Text(Fmt.day(r.date)).font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.55))
                        }
                    }
                }
                .worldCard(P[1])
                worldLink("Lancer un test (sauts, sprint, Cooper…)", "figure.jumprope", P[1]) { TestsView() }
                worldLink("Outils de calcul", "function", P[0]) { AtelierView() }
                worldLink("Séances sport (GPS, sauts)", "figure.basketball", P[0]) { SportHistoryView() }
            }
            .padding(.horizontal, 18).padding(.bottom, 40)
        }
        .worldScreen("Performance", th)
    }
}

// MARK: - Nutrition

struct NutritionWorldPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    @State private var scanning = false
    @State private var manual = false
    @State private var editing: NutriKey?
    @State private var removed: LogEntry?
    @ObservedObject private var goalsN = NutritionGoals.shared
    private let th = IrisThemes.theme(.nutrition)

    var body: some View {
        let P = th.pal
        let key = DayKey.key(Date())
        let training = (engine.todayLoad?.effort ?? 0) > 35
        let d = Nutrition.day(key, load: engine.todayLoad, logs: logs)
        let t = Nutrition.targets(trainingDay: training)
        let lvl = Nutrition.level(d, trainingDay: training) ?? 0.15
        let week = (0..<14).reversed().map { i -> Double in
            Nutrition.day(DayKey.key(Date().addingTimeInterval(-Double(i) * 86400)), load: nil, logs: logs).kcalIn
        }
        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    VesselHero(kind: .nutrition, level: lvl)
                    VStack(spacing: 2) {
                        Text(d.meals > 0 ? "\(Int(d.kcalIn))" : "—").font(.system(size: 46, weight: .thin, design: .serif)).foregroundStyle(.white)
                        Text("kcal mangées · \(Int(d.kcalOut)) dépensées").font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.85))
                    }
                    .shadow(color: .black.opacity(0.7), radius: 8).allowsHitTesting(false)
                }
                Button { scanning = true } label: {
                    HStack { Image(systemName: "camera.viewfinder"); Text("Scanner mon repas").font(.system(size: 17, weight: .medium)) }
                        .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 17)
                        .background(Capsule().fill(LinearGradient(colors: [xcol(P[1]), xcol(P[3])], startPoint: .leading, endPoint: .trailing)))
                        .shadow(color: xcol(P[1], 0.7), radius: 16)
                }
                .buttonStyle(PressableStyle())
                Button("Saisir à la main") { manual = true }.font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.75))
                WorldTitle(text: training ? "Jour d'entraînement" : "Jour de repos", tint: P[1])
                VStack(spacing: 14) {
                    macro("Protéines", d.protein, t.protein, "g", P[1], .protein)
                    macro("Glucides", d.carbs, t.carbs, "g", P[2], .carbs)
                    macro("Lipides", d.fat, t.fat, "g", P[3], .fat)
                    Text("Cibles calculées pour toi (poids, entraînement du jour). Touche une ligne pour la changer.")
                        .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.55)).frame(maxWidth: .infinity, alignment: .leading)
                }
                .worldCard(P[1])
                WorldTitle(text: "Hydratation", tint: P[1])
                VStack(alignment: .leading, spacing: 12) {
                    macro("Eau", d.water / 1000, t.water / 1000, "L", SIMD3(90, 190, 255), .water)
                    HStack(spacing: 8) {
                        Button { removeLastWater() } label: {
                            Image(systemName: "minus").font(.system(size: 14, weight: .medium)).foregroundStyle(.white).frame(width: 44).padding(.vertical, 10)
                                .background(Capsule().fill(.white.opacity(0.08))).overlay(Capsule().strokeBorder(.white.opacity(0.25)))
                        }
                        .buttonStyle(PressableStyle())
                        .disabled(d.water <= 0)
                        ForEach([250, 330, 500], id: \.self) { ml in
                            Button { logs.add(LogEntry(type: .water, date: Date(), values: ["ml": Double(ml)])) } label: {
                                Text("+\(ml) ml").font(.system(size: 13, weight: .medium)).foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 10)
                                    .background(Capsule().fill(.white.opacity(0.08))).overlay(Capsule().strokeBorder(.white.opacity(0.25)))
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                    .sensoryFeedback(.success, trigger: d.water)
                }
                .worldCard(SIMD3(90, 190, 255))
                WorldTitle(text: "Paliers", tint: P[1])
                VStack(spacing: 18) {
                    TierSpine(scale: Nutrition.proteinScale, value: d.protein / max(Prefs.massKg, 30), tint: P[1])
                    TierSpine(scale: Nutrition.waterScale, value: d.water / max(t.water, 1) * 100, tint: SIMD3(90, 190, 255))
                }
                .worldCard(P[0])
                WorldTitle(text: "Aujourd'hui", tint: P[1])
                todayList(P)
                WorldCurve(title: "Calories mangées, 14 jours", values: week, unit: "kcal", tint: P[2]).worldCard(P[2])
            }
            .padding(.horizontal, 18).padding(.bottom, 40)
        }
        .worldScreen("Nutrition", th)
        .fullScreenCover(isPresented: $scanning) { MealScanView() }
        .sheet(isPresented: $manual) { LogFormView(type: .food) }
        .sheet(item: $editing) { k in TargetEditor(key: k, training: training, tint: P[1]).presentationDetents([.medium]).presentationBackground(.clear) }
        .overlay(alignment: .bottom) {
            if let r = removed {
                HStack {
                    Text(r.type == .water ? "\(Int(r.values["ml"] ?? 0)) ml retirés" : "Repas supprimé").font(.system(size: 14)).foregroundStyle(.white)
                    Spacer()
                    Button("Annuler") { logs.add(r); withAnimation { removed = nil } }.font(.system(size: 14, weight: .semibold)).foregroundStyle(xcol(xmix(P[2], xWhite, 0.3)))
                }
                .padding(.horizontal, 18).padding(.vertical, 14)
                .background(Capsule().fill(.ultraThinMaterial)).overlay(Capsule().strokeBorder(.white.opacity(0.2)))
                .padding(.horizontal, 18).padding(.bottom, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: r.id) { try? await Task.sleep(nanoseconds: 5_000_000_000); withAnimation { if removed?.id == r.id { removed = nil } } }
            }
        }
    }

    private func todayEntries() -> [LogEntry] {
        let key = DayKey.key(Date())
        return logs.entries.filter { ($0.type == .food || $0.type == .water) && DayKey.key($0.date) == key }.sorted { $0.date > $1.date }
    }

    private func remove(_ e: LogEntry) {
        logs.delete(e)
        withAnimation(.spring(response: 0.35)) { removed = e }
    }

    private func removeLastWater() {
        if let last = todayEntries().first(where: { $0.type == .water }) { remove(last) }
    }

    @ViewBuilder
    private func todayList(_ P: [SIMD3<Double>]) -> some View {
        let list = todayEntries()
        VStack(spacing: 12) {
            if list.isEmpty {
                Text("Rien de saisi aujourd'hui.").font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.65))
            }
            ForEach(list) { e in
                HStack(spacing: 12) {
                    Image(systemName: e.type == .water ? "drop.fill" : "fork.knife").font(.system(size: 13))
                        .foregroundStyle(e.type == .water ? Color(red: 0.4, green: 0.75, blue: 1) : xcol(xmix(P[2], xWhite, 0.3))).frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.type == .water ? "Eau" : (e.note.isEmpty ? "Repas" : e.note)).font(.system(size: 14, design: .serif)).foregroundStyle(.white).lineLimit(2)
                        Text(Fmt.time(e.date) + (e.type == .food ? " · P \(Int(e.values["protein"] ?? 0)) · G \(Int(e.values["carbs"] ?? 0)) · L \(Int(e.values["fat"] ?? 0)) g" : ""))
                            .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                    Text(e.type == .water ? "\(Int(e.values["ml"] ?? 0)) ml" : "\(Int(e.values["kcal"] ?? 0)) kcal").font(.system(size: 13, weight: .light)).foregroundStyle(.white)
                    Button { remove(e) } label: {
                        Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                            .frame(width: 28, height: 28).background(Circle().fill(.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .worldCard(P[0])
        .sensoryFeedback(.impact(weight: .light), trigger: removed?.id)
    }

    private func macro(_ name: String, _ v: Double, _ target: Double, _ unit: String, _ c: SIMD3<Double>, _ key: NutriKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name).font(.system(size: 14, design: .serif)).foregroundStyle(.white)
                if !goalsN.isAuto(key) { Text("perso").font(.system(size: 9, weight: .medium)).foregroundStyle(xcol(xmix(c, xWhite, 0.5))).padding(.horizontal, 5).padding(.vertical, 2).background(Capsule().fill(xcol(c, 0.25))) }
                Image(systemName: "slider.horizontal.3").font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                Spacer()
                Text(unit == "L" ? String(format: "%.1f / %.1f L", v, target) : "\(Int(v)) / \(Int(target)) \(unit)")
                    .font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.8))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.07))
                    Capsule().fill(LinearGradient(colors: [xcol(c, 0.7), xcol(xmix(c, xWhite, 0.35))], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(6, geo.size.width * CGFloat(min(1, v / max(target, 0.01))))).shadow(color: xcol(c), radius: 6)
                }
            }
            .frame(height: 8)
        }
        .contentShape(Rectangle())
        .onTapGesture { editing = key }
    }
}

// MARK: - Scan a meal: camera + LiDAR depth for the volume, Gemini for what is in the plate

final class MealCamera: NSObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private(set) var hasDepth = false
    var onPhoto: ((UIImage, Double?) -> Void)?

    func configure() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        let dev = AVCaptureDevice.default(.builtInLiDARDepthCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        if let d = dev, let input = try? AVCaptureDeviceInput(device: d), session.canAddInput(input) { session.addInput(input) }
        if session.canAddOutput(output) { session.addOutput(output) }
        hasDepth = output.isDepthDataDeliverySupported
        output.isDepthDataDeliveryEnabled = hasDepth
        session.commitConfiguration()
        let s = session
        DispatchQueue.global(qos: .userInitiated).async { s.startRunning() }
    }

    func stop() { let s = session; DispatchQueue.global().async { s.stopRunning() } }

    func capture() {
        let st = AVCapturePhotoSettings()
        st.isDepthDataDeliveryEnabled = hasDepth
        output.capturePhoto(with: st, delegate: self)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation(), let img = UIImage(data: data) else { return }
        let vol = photo.depthData.flatMap { MealCamera.volume($0) }
        DispatchQueue.main.async { self.onPhoto?(img, vol) }
    }

    /// Volume of what stands above the table, in cm³: the table is the depth at the edges of the picture
    static func volume(_ raw: AVDepthData) -> Double? {
        let d = raw.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32)
        let map = d.depthDataMap
        CVPixelBufferLockBaseAddress(map, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(map, .readOnly) }
        let w = CVPixelBufferGetWidth(map), h = CVPixelBufferGetHeight(map)
        guard let base = CVPixelBufferGetBaseAddress(map), let cal = d.cameraCalibrationData else { return nil }
        let row = CVPixelBufferGetBytesPerRow(map)
        func at(_ x: Int, _ y: Int) -> Float { base.advanced(by: y * row + x * 4).assumingMemoryBound(to: Float.self).pointee }
        var border: [Float] = []
        for x in stride(from: 0, to: w, by: 4) { border.append(at(x, 2)); border.append(at(x, h - 3)) }
        for y in stride(from: 0, to: h, by: 4) { border.append(at(2, y)); border.append(at(w - 3, y)) }
        border = border.filter { $0.isFinite && $0 > 0.1 && $0 < 2 }.sorted()
        guard !border.isEmpty else { return nil }
        let plane = border[border.count / 2]
        let fx = cal.intrinsicMatrix.columns.0.x * Float(w) / Float(cal.intrinsicMatrixReferenceDimensions.width)
        guard fx > 0 else { return nil }
        var vol: Float = 0
        for y in Int(Double(h) * 0.1)..<Int(Double(h) * 0.9) {
            for x in Int(Double(w) * 0.1)..<Int(Double(w) * 0.9) {
                let z = at(x, y)
                guard z.isFinite, z > 0.1, z < plane - 0.006 else { continue }
                let px = z / fx
                vol += (plane - z) * px * px
            }
        }
        return Double(vol) * 1_000_000
    }
}

struct MealCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    final class V: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> V { let v = V(); v.preview.session = session; v.preview.videoGravity = .resizeAspectFill; return v }
    func updateUIView(_ uiView: V, context: Context) {}
}

struct MealItem: Identifiable {
    let id = UUID()
    var name: String
    var grams: Double
    var kcal: Double
    var protein: Double
    var carbs: Double
    var fat: Double
}

struct MealScanView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var logs: LogStore
    @State private var cam = MealCamera()
    @State private var photo: UIImage?
    @State private var volume: Double?
    @State private var items: [MealItem] = []
    @State private var note = ""
    @State private var thinking = false
    @State private var error: String?
    @State private var portion = 1.0
    private let th = IrisThemes.theme(.nutrition)

    var body: some View {
        let P = th.pal
        ZStack {
            Color.black.ignoresSafeArea()
            if let img = photo {
                ScrollView {
                    VStack(spacing: 16) {
                        Image(uiImage: img).resizable().scaledToFill().frame(height: 240).clipShape(RoundedRectangle(cornerRadius: 24))
                        if let v = volume { Text(String(format: "Volume mesuré par le LiDAR : %.0f cm³", v)).font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7)) }
                        if thinking {
                            HStack(spacing: 10) {
                                ProgressView().tint(.white)
                                Text("Analyse en cours…").font(.system(size: 14, weight: .light)).foregroundStyle(.white)
                            }
                            .padding(24)
                        } else if let e = error {
                            Text(e).font(.system(size: 13, weight: .light)).foregroundStyle(Color(red: 1, green: 0.7, blue: 0.5))
                        } else if !items.isEmpty {
                            VStack(spacing: 10) {
                                ForEach(items) { it in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(it.name).font(.system(size: 15, design: .serif)).foregroundStyle(.white)
                                            Text("\(Int(it.grams * portion)) g").font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
                                        }
                                        Spacer()
                                        Text("\(Int(it.kcal * portion)) kcal").font(.system(size: 14, weight: .light)).foregroundStyle(.white)
                                    }
                                }
                                Divider().overlay(.white.opacity(0.2))
                                let tot = total()
                                HStack {
                                    Text("Total").font(.system(size: 16, design: .serif)).foregroundStyle(.white)
                                    Spacer()
                                    Text("\(Int(tot.kcal)) kcal · P \(Int(tot.p)) g · G \(Int(tot.c)) g · L \(Int(tot.f)) g").font(.system(size: 12, weight: .light)).foregroundStyle(.white)
                                }
                                HStack {
                                    Text("Portion mangée").font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.7))
                                    Slider(value: $portion, in: 0.25...1.5, step: 0.05).tint(xcol(P[1]))
                                    Text("\(Int(portion * 100)) %").font(.system(size: 12)).foregroundStyle(.white).frame(width: 46)
                                }
                                if !note.isEmpty { Text(note).font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6)) }
                            }
                            .worldCard(P[1])
                            Button { save() } label: {
                                Text("Ajouter au journal").font(.system(size: 16, weight: .medium)).foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 15)
                                    .background(Capsule().fill(LinearGradient(colors: [xcol(P[1]), xcol(P[3])], startPoint: .leading, endPoint: .trailing)))
                            }
                        }
                        Button("Reprendre une photo") { photo = nil; items = []; error = nil }.foregroundStyle(.white.opacity(0.75))
                    }
                    .padding(18)
                }
            } else {
                MealCameraPreview(session: cam.session).ignoresSafeArea()
                VStack {
                    Text("Vise ton assiette de dessus, à 30–40 cm, en entier dans le cadre").font(.system(size: 13, weight: .light)).foregroundStyle(.white)
                        .padding(12).background(Capsule().fill(.black.opacity(0.55))).padding(.top, 16)
                    Spacer()
                    RoundedRectangle(cornerRadius: 30).strokeBorder(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [8, 6])).frame(width: 290, height: 290)
                    Spacer()
                    HStack {
                        Button("Fermer") { dismiss() }.foregroundStyle(.white)
                        Spacer()
                        Button { cam.capture() } label: {
                            Circle().fill(.white).frame(width: 74, height: 74).overlay(Circle().stroke(.white.opacity(0.5), lineWidth: 4).padding(-6))
                        }
                        Spacer()
                        Text(cam.hasDepth ? "LiDAR" : "").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.8)).frame(width: 50)
                    }
                    .padding(.horizontal, 30).padding(.bottom, 30)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            cam.onPhoto = { img, vol in photo = img; volume = vol; analyse(img, vol) }
            cam.configure()
            Task { await GeminiClient.shared.warmUp() }
        }
        .onDisappear { cam.stop() }
    }

    private func total() -> (kcal: Double, p: Double, c: Double, f: Double) {
        items.reduce((0, 0, 0, 0)) { ($0.0 + $1.kcal * portion, $0.1 + $1.protein * portion, $0.2 + $1.carbs * portion, $0.3 + $1.fat * portion) }
    }

    private func analyse(_ img: UIImage, _ vol: Double?) {
        thinking = true; error = nil
        let side: CGFloat = 768
        let s = min(1, side / max(img.size.width, img.size.height))
        let small = UIGraphicsImageRenderer(size: CGSize(width: img.size.width * s, height: img.size.height * s)).image { _ in img.draw(in: CGRect(origin: .zero, size: CGSize(width: img.size.width * s, height: img.size.height * s))) }
        guard let jpg = small.jpegData(compressionQuality: 0.7) else { thinking = false; return }
        let volText = vol.map { String(format: "Le capteur LiDAR mesure un volume total d'aliments d'environ %.0f cm³ (au-dessus de l'assiette ou de la table). Sers-toi de ce volume et des densités usuelles des aliments pour estimer les grammes, au lieu de deviner les portions.", $0) } ?? "Pas de mesure de profondeur : estime les portions d'après la taille de l'assiette (environ 26 cm de diamètre)."
        let prompt = """
        Analyse ce repas vu de dessus. \(volText)
        Identifie chaque aliment séparément, estime sa masse en grammes, puis ses valeurs nutritionnelles avec la table Ciqual de l'ANSES (aliments tels que préparés).
        Réponds uniquement avec ce JSON, sans texte autour :
        {"aliments":[{"nom":"...","grammes":0,"kcal":0,"proteines":0,"glucides":0,"lipides":0}],"remarque":"une phrase courte sur la fiabilité ou un conseil"}
        """
        let contents: [[String: Any]] = [["role": "user", "parts": [["inline_data": ["mime_type": "image/jpeg", "data": jpg.base64EncodedString()]], ["text": prompt]]]]
        Task {
            do {
                let c = try await GeminiClient.shared.generateFast(system: "Tu es un nutritionniste précis. Tu réponds en JSON strict.", contents: contents)
                let text = ((c["parts"] as? [[String: Any]]) ?? []).compactMap { $0["text"] as? String }.joined()
                let clean = text.replacingOccurrences(of: "```json", with: "").replacingOccurrences(of: "```", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard let start = clean.firstIndex(of: "{"), let end = clean.lastIndex(of: "}"),
                      let obj = try? JSONSerialization.jsonObject(with: Data(clean[start...end].utf8)) as? [String: Any],
                      let list = obj["aliments"] as? [[String: Any]] else { throw GeminiError.empty }
                func num(_ d: [String: Any], _ k: String) -> Double { (d[k] as? Double) ?? Double((d[k] as? Int) ?? 0) }
                let parsed = list.map { MealItem(name: ($0["nom"] as? String) ?? "Aliment", grams: num($0, "grammes"), kcal: num($0, "kcal"),
                                                 protein: num($0, "proteines"), carbs: num($0, "glucides"), fat: num($0, "lipides")) }
                await MainActor.run { items = parsed; note = (obj["remarque"] as? String) ?? ""; thinking = false }
            } catch {
                await MainActor.run { self.error = "L'analyse n'a pas abouti (vérifie ta clé Gemini dans les réglages). \(error.localizedDescription)"; thinking = false }
            }
        }
    }

    private func save() {
        let t = total()
        logs.add(LogEntry(type: .food, date: Date(), values: ["kcal": t.kcal, "protein": t.p, "carbs": t.c, "fat": t.f],
                          note: items.map { "\($0.name) \(Int($0.grams * portion)) g" }.joined(separator: ", ")))
        dismiss()
    }
}
