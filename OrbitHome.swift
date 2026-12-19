import SwiftUI

/// Home: an astrolabe. The fixed outer plate carries an engraved sky (hours, constellations);
/// the golden wheel inside carries the six themes as celestial bodies, around the Sun (your charge).
/// Turn the wheel with your finger like a real dial: it follows the finger exactly, keeps its momentum,
/// and clicks into place under the golden index at the top. Touch a body to dive into it.
struct OrbitHome: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @Namespace private var zoom

    @State private var path: [ThemeKind] = []
    @State private var active = true
    @State private var showHint = true
    @State private var showSettings = false
    @State private var showBelt = false
    @State private var showStart = false
    @State private var showLog = false

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                // a real 3D solar system: turn it in every direction with a finger, pinch to come closer,
                // touch a planet to land on it
                SolarSystemView(active: active, values: values) { k in path.append(k) }
                    .ignoresSafeArea()
                // invisible sources for the zoom transition: you dive from the centre of the system
                ForEach(ThemeKind.allCases) { k in
                    Color.clear.frame(width: 2, height: 2).matchedTransitionSource(id: k, in: zoom)
                }
                VStack(spacing: 12) {
                    topBar
                    Spacer()
                    if showHint {
                        Text("Fais tourner le système dans tous les sens · pince pour t'approcher · touche une planète")
                            .font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 30)
                            .transition(.opacity)
                    }
                    actions
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ThemeKind.self) { k in
                ThemePage(kind: k)
                    .navigationTransition(.zoom(sourceID: k, in: zoom))
            }
            .onAppear { active = true }
            .onDisappear { active = false }
            .task {
                try? await Task.sleep(nanoseconds: 7_000_000_000)
                withAnimation(.easeOut(duration: 1)) { showHint = false }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showBelt) { NavigationStack { BeltSheet() }.presentationDetents([.medium, .large]) }
            .sheet(isPresented: $showStart) { StartSheet() }
            .sheet(isPresented: $showLog) { LogPickerView() }
        }
    }

    /// Values written under each planet
    private var values: [ThemeKind: String] {
        var v: [ThemeKind: String] = [:]
        v[.recovery] = engine.todayCharge?.score.map { "\(Int($0.rounded()))" } ?? "—"
        if let hr = polar.currentHR { v[.heart] = "\(hr) bpm" } else { v[.heart] = engine.lastNight?.rhr.map { "\(Int($0.rounded())) bpm" } ?? "" }
        v[.breath] = BreathStore.shared.average(.all, days: 7).map { String(format: "%.0f /min", $0) } ?? ""
        if let n = engine.lastNight, n.found { v[.sleep] = Fmt.hours(Double(n.asleepMin) / 60) } else { v[.sleep] = "" }
        v[.effort] = engine.todayLoad?.effort.map { "\(Int($0.rounded())) / 100" } ?? ""
        v[.performance] = tests.best(.cmj, key: "h").map { String(format: "%.1f cm", $0) } ?? ""
        v[.coach] = "IA"
        return v
    }

    private var topBar: some View {
        HStack {
            Button { showBelt = true } label: {
                ZStack(alignment: .topTrailing) {
                    MachinedButtonFace(icon: "heart.text.square", size: 40)
                    BeltDot()
                }
            }
            .buttonStyle(PressableStyle())
            Spacer()
            VStack(spacing: 2) {
                Text("RÉCUP").font(.system(size: 12, weight: .medium)).tracking(7).foregroundStyle(Theme.goldGradient)
                Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.system(size: 11, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.8))
            }
            Spacer()
            Button { showSettings = true } label: { MachinedButtonFace(icon: "person.fill", size: 40) }
                .buttonStyle(PressableStyle())
        }
        .padding(.top, 6)
    }

    private var actions: some View {
        HStack(spacing: 0) {
            Button { showStart = true } label: { actionFace("Démarrer", "play.fill") }
                .buttonStyle(PressableStyle()).frame(maxWidth: .infinity)
            Button { showLog = true } label: { actionFace("Saisir", "square.and.pencil") }
                .buttonStyle(PressableStyle()).frame(maxWidth: .infinity)
            NavigationLink { PlannerView().environment(\.luxMetal, ThemeKind.recovery.metal) } label: { actionFace("Viser", "scope") }
                .buttonStyle(PressableStyle()).frame(maxWidth: .infinity)
        }
    }

    private func actionFace(_ title: String, _ icon: String) -> some View {
        VStack(spacing: 6) {
            MachinedButtonFace(icon: icon, size: 48)
            Text(title).luxLabel()
        }
    }
}

/// The plate under the astrolabe: name and live value of the body under the index
struct AstroPlate: View {
    let selected: Int
    let open: (ThemeKind) -> Void
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore

    var body: some View { plate }

    private var plate: some View {
        let k = ThemeKind.orbit[selected]
        return Button { open(k) } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(k.title).luxLabel()
                    Text(valueText(k).isEmpty ? "—" : valueText(k))
                        .font(Theme.numerals(32, .thin)).foregroundStyle(Theme.platinum)
                        .contentTransition(.numericText())
                    Text(subtitle(k)).font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.8)).lineLimit(2)
                }
                Spacer()
                Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .light)).foregroundStyle(k.metal.glowLight)
            }
            .tintCard()
        }
        .buttonStyle(PressableStyle())
        .animation(.easeOut(duration: 0.2), value: selected)
    }

    private func valueText(_ k: ThemeKind) -> String {
        switch k {
        case .heart:
            if let hr = polar.currentHR { return "\(hr) bpm" }
            return engine.lastNight?.rhr.map { "\(Int($0.rounded())) bpm" } ?? ""
        case .breath:
            if let r = LiveBody.shared.breathRate, LiveBody.shared.breathLive { return String(format: "%.0f /min", r) }
            return BreathStore.shared.average(.all, days: 7).map { String(format: "%.0f /min", $0) } ?? ""
        case .sleep:
            guard let n = engine.lastNight, n.found else { return "" }
            return Fmt.hours(Double(n.asleepMin) / 60)
        case .effort:
            return engine.todayLoad?.effort.map { "\(Int($0.rounded())) / 100" } ?? ""
        case .performance:
            return tests.best(.cmj, key: "h").map { String(format: "%.1f cm", $0) } ?? ""
        case .coach:
            return "IA"
        case .nutrition:
            return ""
        case .recovery:
            return engine.todayCharge?.score.map { "\(Int($0.rounded()))" } ?? ""
        }
    }

    private func subtitle(_ k: ThemeKind) -> String {
        switch k {
        case .heart: return polar.currentHR != nil ? "En direct : la planète bat avec ton cœur" : "FC de repos de la nuit"
        case .breath: return LiveBody.shared.breathLive ? "En direct : la planète respire avec toi" : "Moyenne des 7 derniers jours"
        case .sleep: return engine.lastNight?.sleepScore.map { "Score de la nuit : \($0)" } ?? "Dernière nuit"
        case .effort: return "Effort du jour"
        case .performance:
            if let f = JumpForecast.compute(results: tests.results, charges: engine.chargeMap, lastNight: engine.lastNight) {
                return String(format: "Record CMJ · prévu aujourd'hui ≈ %.1f cm", f.value)
            }
            return "Meilleur saut CMJ"
        case .coach: return "Pose une question sur tout ton historique"
        case .nutrition: return "Nutrition du jour"
        case .recovery: return "Charge du jour"
        }
    }
}

/// Small coloured dot: state of the belt signal
struct BeltDot: View {
    @EnvironmentObject var polar: PolarService
    var body: some View {
        Circle().fill(polar.quality.color).frame(width: 9, height: 9)
            .overlay(Circle().stroke(Color.black.opacity(0.8), lineWidth: 1.5))
    }
}

// MARK: - The wheel (kept apart so that turning it redraws nothing else)

struct AstrolabeWheel: View {
    let diameter: CGFloat
    @Binding var selected: Int
    let zoom: Namespace.ID
    let charge: Double?
    let open: (ThemeKind) -> Void

    @State private var angle: Double = 0          // degrees, clockwise
    @State private var lastTouchAngle: Double?
    @State private var travel: CGFloat = 0
    @State private var velocity: Double = 0        // degrees per second
    @State private var lastTime = Date()
    @State private var inertia: Task<Void, Never>?
    @State private var mater: UIImage?
    @State private var rete: UIImage?
    @State private var sprites: [ThemeKind: UIImage] = [:]
    @State private var sun: UIImage?
    @State private var feeling: ThemeKind?
    @State private var holdTask: Task<Void, Never>?

    private let bodies = ThemeKind.orbit
    private var r: CGFloat { diameter / 2 }
    private var socketR: CGFloat { diameter * 0.335 }
    private var spriteD: CGFloat { diameter * 0.15 }

    var body: some View {
        ZStack {
            if let m = mater { Image(uiImage: m).resizable().frame(width: diameter, height: diameter) }
            // shadow of the wheel on the plate (fixed: the wheel is round, its shadow never changes)
            Circle().stroke(Color.black.opacity(0.55), lineWidth: diameter * 0.05)
                .frame(width: socketR * 2 + diameter * 0.02, height: socketR * 2 + diameter * 0.02)
                .offset(y: 5)
                .blur(radius: 6)
            if let rt = rete {
                Image(uiImage: rt).resizable().frame(width: diameter * 0.86, height: diameter * 0.86)
                    .rotationEffect(.degrees(angle))
            }
            ForEach(Array(bodies.enumerated()), id: \.element) { i, k in
                let a: Double = (angle + Double(i) * 60) * Double.pi / 180
                let x: CGFloat = r + socketR * CGFloat(sin(a))
                let y: CGFloat = r - socketR * CGFloat(cos(a))
                PlanetSprite(kind: k, image: sprites[k], size: spriteD, active: i == selected || feeling == k)
                    .matchedTransitionSource(id: k, in: zoom)
                    .position(x: x, y: y)
            }
            // the Sun: your charge
            ZStack {
                if let s = sun { Image(uiImage: s).resizable().frame(width: diameter * 0.42, height: diameter * 0.42) }
                VStack(spacing: 0) {
                    Text(charge.map { "\(Int($0.rounded()))" } ?? "—")
                        .font(Theme.numerals(diameter * 0.085, .light)).foregroundStyle(Color(red: 0.25, green: 0.16, blue: 0.04))
                    Text("CHARGE").font(.system(size: 8, weight: .semibold)).tracking(2).foregroundStyle(Color(red: 0.3, green: 0.2, blue: 0.06))
                }
            }
            .matchedTransitionSource(id: ThemeKind.recovery, in: zoom)
            .position(x: r, y: r)
            // golden index at the top
            IndexPointer().frame(width: 22, height: 30).position(x: r, y: diameter * 0.075)
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .gesture(turn)
        .sensoryFeedback(.selection, trigger: selected)
        .onAppear(perform: prepare)
        .onChange(of: diameter) { _, _ in prepare() }
    }

    @State private var preparedFor: CGFloat = 0

    private func prepare() {
        // the first layout pass can give a size of 0: drawing then produced empty pictures that stayed
        let d = diameter.rounded()
        guard d > 120, abs(d - preparedFor) > 1 else { return }
        preparedFor = d
        mater = CelestialArt.image("mater-\(Int(d))", size: CGSize(width: d, height: d)) { AstrolabeMater() }
        rete = CelestialArt.image("rete-\(Int(d))", size: CGSize(width: d * 0.86, height: d * 0.86)) { AstrolabeRete() }
        var sp: [ThemeKind: UIImage] = [:]
        let sd = (d * 0.15).rounded()
        for k in bodies { sp[k] = CelestialArt.body(k, diameter: sd) }
        sprites = sp
        sun = CelestialArt.body(.recovery, diameter: (d * 0.42 / 1.9).rounded())
    }

    // MARK: turning

    private func touchAngle(_ p: CGPoint) -> Double {
        atan2(Double(p.x - r), Double(r - p.y)) * 180 / Double.pi
    }

    private var turn: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                inertia?.cancel()
                let a = touchAngle(g.location)
                let dist = hypot(g.location.x - r, g.location.y - r)
                if let last = lastTouchAngle {
                    var delta = a - last
                    if delta > 180 { delta -= 360 }
                    if delta < -180 { delta += 360 }
                    // near the centre the angle jumps: ignore those touches
                    if dist > diameter * 0.12 {
                        angle += delta
                        let now = Date()
                        let dt: Double = max(now.timeIntervalSince(lastTime), 1.0 / 240)
                        velocity = velocity * 0.5 + (delta / dt) * 0.5
                        lastTime = now
                        updateSelected()
                    }
                } else {
                    travel = 0
                    velocity = 0
                    lastTime = Date()
                    // holding the Heart or Breath body lets you feel it
                    if let k = bodyHit(g.location), k == .heart || k == .breath {
                        holdTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 400_000_000)
                            guard !Task.isCancelled, travel < 8, lastTouchAngle != nil else { return }
                            feeling = k
                            BodyHaptics.shared.start(k == .heart ? .heart : .breath)
                        }
                    }
                }
                travel = max(travel, hypot(g.translation.width, g.translation.height))
                if travel >= 8 { holdTask?.cancel() }
                lastTouchAngle = a
            }
            .onEnded { g in
                lastTouchAngle = nil
                holdTask?.cancel()
                if feeling != nil {
                    feeling = nil
                    BodyHaptics.shared.stop()
                    return
                }
                if travel < 8 {
                    tap(at: g.location)
                    return
                }
                let v0 = velocity
                inertia = Task { @MainActor in
                    var v = v0
                    while abs(v) > 25 && !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 8_333_333)
                        angle += v / 120
                        v *= 0.95
                        updateSelected()
                    }
                    guard !Task.isCancelled else { return }
                    let target = (angle / 60).rounded() * 60
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.72)) { angle = target }
                    updateSelected()
                }
            }
    }

    private func updateSelected() {
        var best = 0
        var bestD = 999.0
        for i in 0..<bodies.count {
            var a = (angle + Double(i) * 60).truncatingRemainder(dividingBy: 360)
            if a > 180 { a -= 360 }
            if a < -180 { a += 360 }
            if abs(a) < bestD { bestD = abs(a); best = i }
        }
        if best != selected { selected = best }
    }

    private func bodyHit(_ p: CGPoint) -> ThemeKind? {
        for (i, k) in bodies.enumerated() {
            let a: Double = (angle + Double(i) * 60) * Double.pi / 180
            let x: CGFloat = r + socketR * CGFloat(sin(a))
            let y: CGFloat = r - socketR * CGFloat(cos(a))
            if hypot(p.x - x, p.y - y) < spriteD * 0.75 { return k }
        }
        return nil
    }

    private func tap(at p: CGPoint) {
        if hypot(p.x - r, p.y - r) < diameter * 0.13 { open(.recovery); return }
        for (i, k) in bodies.enumerated() {
            let a: Double = (angle + Double(i) * 60) * Double.pi / 180
            let x: CGFloat = r + socketR * CGFloat(sin(a))
            let y: CGFloat = r - socketR * CGFloat(cos(a))
            if hypot(p.x - x, p.y - y) < spriteD * 0.75 {
                // bring it under the index, then dive in
                var target = -Double(i) * 60
                while target - angle > 180 { target -= 360 }
                while target - angle < -180 { target += 360 }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { angle = target }
                updateSelected()
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    open(k)
                }
                return
            }
        }
    }
}

/// A theme's celestial body on the wheel. Heart beats and Breath breathes, live.
struct PlanetSprite: View {
    let kind: ThemeKind
    let image: UIImage?
    let size: CGFloat
    var active = false

    var body: some View {
        ZStack {
            Circle().stroke(kind.metal.glowLight.opacity(active ? 0.9 : 0), lineWidth: 1.2)
                .frame(width: size * 1.25, height: size * 1.25)
                .shadow(color: kind.metal.glow.opacity(active ? 0.9 : 0), radius: 6)
            if kind == .heart || kind == .breath {
                TimelineView(.animation(minimumInterval: 1 / 60)) { ctx in
                    planet.scaleEffect(scale(ctx.date))
                }
            } else {
                planet
            }
        }
        .frame(width: size * 1.4, height: size * 1.4)
        .animation(.easeOut(duration: 0.2), value: active)
    }

    private var planet: some View {
        Group {
            if let img = image { Image(uiImage: img).resizable().frame(width: size * 1.9, height: size * 1.9) }
        }
    }

    private func scale(_ date: Date) -> CGFloat {
        if kind == .heart { return 1 + 0.1 * CGFloat(LiveBody.shared.pulse(at: date)) }
        return 1 + 0.08 * CGFloat(LiveBody.shared.breath(at: date))
    }
}

/// Golden index (the "alidade" pointer) at the top of the plate
struct IndexPointer: View {
    var body: some View {
        ZStack {
            Path { p in
                p.move(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: 22, y: 0)); p.addLine(to: CGPoint(x: 11, y: 26)); p.closeSubpath()
            }
            .fill(LinearGradient(colors: [Theme.goldLight, Theme.gold, Theme.goldDeep], startPoint: .leading, endPoint: .trailing))
            Path { p in p.move(to: CGPoint(x: 11, y: 2)); p.addLine(to: CGPoint(x: 11, y: 24)) }
                .stroke(Color.white.opacity(0.7), lineWidth: 0.6)
        }
        .shadow(color: Theme.gold.opacity(0.8), radius: 5)
        .shadow(color: .black.opacity(0.7), radius: 2, y: 2)
    }
}

/// The fixed outer plate: bevelled champagne rim, engraved hour scale, a lacquered sky with constellations
struct AstrolabeMater: View {
    var body: some View {
        Canvas { ctx, s in
            let c = CGPoint(x: s.width / 2, y: s.height / 2)
            let R: CGFloat = s.width / 2
            func circle(_ rr: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: 2 * rr, height: 2 * rr)) }
            let gold = Theme.gold, light = Theme.goldLight, deep = Theme.goldDeep

            // rim: thick bevelled metal, lit from the top left
            let rimW: CGFloat = R * 0.13
            ctx.stroke(circle(R - rimW / 2 - 1), with: .linearGradient(Gradient(colors: [light, gold, deep, Color(red: 0.25, green: 0.2, blue: 0.13), gold]),
                                                                        startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: s.width, y: s.height)), lineWidth: rimW)
            ctx.stroke(circle(R - 1.5), with: .linearGradient(Gradient(colors: [Color.white.opacity(0.9), .clear, Color.black.opacity(0.6)]),
                                                              startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: s.width, y: s.height)), lineWidth: 1.2)
            ctx.stroke(circle(R - rimW), with: .linearGradient(Gradient(colors: [Color.black.opacity(0.8), .clear, Color.white.opacity(0.5)]),
                                                               startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: s.width, y: s.height)), lineWidth: 1.4)
            // engraved hour scale on the rim
            for i in 0..<120 {
                let a: Double = Double(i) * 3 * Double.pi / 180
                let major = i % 10 == 0
                let r1: CGFloat = R - rimW * 0.18
                let r2: CGFloat = major ? R - rimW * 0.62 : R - rimW * 0.38
                var tick = Path()
                tick.move(to: CGPoint(x: c.x + r1 * CGFloat(sin(a)), y: c.y - r1 * CGFloat(cos(a))))
                tick.addLine(to: CGPoint(x: c.x + r2 * CGFloat(sin(a)), y: c.y - r2 * CGFloat(cos(a))))
                ctx.stroke(tick, with: .color(Color(red: 0.2, green: 0.14, blue: 0.06).opacity(0.85)), lineWidth: major ? 1.3 : 0.6)
            }
            let numerals = ["XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
            for (i, n) in numerals.enumerated() {
                let a: Double = Double(i) * 30 * Double.pi / 180 + 15 * Double.pi / 180
                let rr: CGFloat = R - rimW * 0.55
                var g = ctx
                g.translateBy(x: c.x + rr * CGFloat(sin(a)), y: c.y - rr * CGFloat(cos(a)))
                g.rotate(by: .radians(a))
                g.draw(Text(n).font(.system(size: rimW * 0.36, weight: .semibold, design: .serif))
                        .foregroundColor(Color(red: 0.22, green: 0.15, blue: 0.06)), at: .zero)
            }

            // lacquered sky
            let skyR: CGFloat = R - rimW
            ctx.fill(circle(skyR), with: .radialGradient(Gradient(colors: [Color(red: 0.07, green: 0.07, blue: 0.1), Color(red: 0.015, green: 0.015, blue: 0.025)]),
                                                         center: CGPoint(x: c.x - R * 0.2, y: c.y - R * 0.25), startRadius: 0, endRadius: skyR * 1.2))
            // tropics and equator, engraved in silver
            for k in [0.93, 0.62, 0.36] as [CGFloat] {
                ctx.stroke(circle(skyR * k), with: .color(Theme.silver.opacity(0.22)), lineWidth: 0.6)
            }
            // twelve houses
            for i in 0..<12 {
                let a: Double = Double(i) * 30 * Double.pi / 180
                var line = Path()
                line.move(to: CGPoint(x: c.x + skyR * 0.36 * CGFloat(sin(a)), y: c.y - skyR * 0.36 * CGFloat(cos(a))))
                line.addLine(to: CGPoint(x: c.x + skyR * CGFloat(sin(a)), y: c.y - skyR * CGFloat(cos(a))))
                ctx.stroke(line, with: .color(gold.opacity(0.28)), lineWidth: 0.6)
            }
            // invented constellations in each house
            var rng = SeededRandom(seed: 77)
            for i in 0..<12 {
                let base: Double = (Double(i) * 30 + 15) * Double.pi / 180
                var pts: [CGPoint] = []
                for _ in 0..<5 {
                    let a: Double = base + Double(rng.next() - 0.5) * 0.4
                    let rr: CGFloat = skyR * (0.45 + rng.next() * 0.45)
                    pts.append(CGPoint(x: c.x + rr * CGFloat(sin(a)), y: c.y - rr * CGFloat(cos(a))))
                }
                var lines = Path()
                lines.move(to: pts[0])
                for p in pts.dropFirst() { lines.addLine(to: p) }
                ctx.stroke(lines, with: .color(Theme.silver.opacity(0.25)), lineWidth: 0.5)
                for p in pts {
                    let sr: CGFloat = 0.8 + rng.next() * 1.4
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - sr, y: p.y - sr, width: 2 * sr, height: 2 * sr)), with: .color(light.opacity(0.85)))
                }
            }
            // inner shadow of the sky under the rim (depth)
            ctx.stroke(circle(skyR - 4), with: .color(Color.black.opacity(0.6)), lineWidth: 8)
        }
    }
}

/// The turning wheel: a golden ring with six bezels, filigree and star pointers
struct AstrolabeRete: View {
    var body: some View {
        Canvas { ctx, s in
            let c = CGPoint(x: s.width / 2, y: s.height / 2)
            let R: CGFloat = s.width / 2
            func circle(_ rr: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: 2 * rr, height: 2 * rr)) }
            let shade = GraphicsContext.Shading.linearGradient(Gradient(colors: [Theme.goldLight, Theme.gold, Theme.goldDeep]),
                                                               startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: s.width, y: s.height))
            let ringR: CGFloat = s.width * 0.335 / 0.86      // same radius as the bodies on the wheel
            // main ring, double edged for relief
            ctx.stroke(circle(ringR), with: shade, lineWidth: R * 0.035)
            ctx.stroke(circle(ringR + R * 0.018), with: .color(Color.white.opacity(0.45)), lineWidth: 0.6)
            ctx.stroke(circle(ringR - R * 0.018), with: .color(Color.black.opacity(0.55)), lineWidth: 0.8)
            // inner ring around the Sun
            ctx.stroke(circle(R * 0.3), with: shade, lineWidth: R * 0.02)
            for i in 0..<6 {
                let a: Double = Double(i) * 60 * Double.pi / 180
                let mid: Double = a + 30 * Double.pi / 180
                // spokes in filigree: curved arms from the inner ring to the next socket
                var arm = Path()
                let p0 = CGPoint(x: c.x + R * 0.3 * CGFloat(sin(a)), y: c.y - R * 0.3 * CGFloat(cos(a)))
                let p1 = CGPoint(x: c.x + ringR * CGFloat(sin(a + 60 * Double.pi / 180)), y: c.y - ringR * CGFloat(cos(a + 60 * Double.pi / 180)))
                let ctrl = CGPoint(x: c.x + R * 0.62 * CGFloat(sin(a + 10 * Double.pi / 180)), y: c.y - R * 0.62 * CGFloat(cos(a + 10 * Double.pi / 180)))
                arm.move(to: p0)
                arm.addQuadCurve(to: p1, control: ctrl)
                ctx.stroke(arm, with: shade, lineWidth: 1.4)
                // star pointer (flame) between two sockets, pointing outward
                let tipR: CGFloat = R * 0.97
                let baseR: CGFloat = ringR + R * 0.02
                var flame = Path()
                flame.move(to: CGPoint(x: c.x + tipR * CGFloat(sin(mid)), y: c.y - tipR * CGFloat(cos(mid))))
                flame.addLine(to: CGPoint(x: c.x + baseR * CGFloat(sin(mid - 0.06)), y: c.y - baseR * CGFloat(cos(mid - 0.06))))
                flame.addLine(to: CGPoint(x: c.x + baseR * CGFloat(sin(mid + 0.06)), y: c.y - baseR * CGFloat(cos(mid + 0.06))))
                flame.closeSubpath()
                ctx.fill(flame, with: shade)
                ctx.stroke(flame, with: .color(Color.black.opacity(0.4)), lineWidth: 0.5)
                // bezel of the socket
                let sx: CGFloat = c.x + ringR * CGFloat(sin(a)), sy: CGFloat = c.y - ringR * CGFloat(cos(a))
                let br: CGFloat = R * 0.2
                let bez = Path(ellipseIn: CGRect(x: sx - br, y: sy - br, width: 2 * br, height: 2 * br))
                ctx.fill(bez, with: .color(Color.black.opacity(0.55)))
                ctx.stroke(bez, with: shade, lineWidth: R * 0.03)
                ctx.stroke(Path(ellipseIn: CGRect(x: sx - br - R * 0.016, y: sy - br - R * 0.016, width: 2 * (br + R * 0.016), height: 2 * (br + R * 0.016))),
                           with: .color(Color.white.opacity(0.35)), lineWidth: 0.6)
            }
        }
    }
}

/// A round button face in machined metal with an engraved symbol
struct MachinedButtonFace: View {
    let icon: String
    var size: CGFloat = 44
    @Environment(\.luxMetal) private var metal
    var body: some View {
        ZStack {
            RecessedWell(shape: Circle()).frame(width: size + 8, height: size + 8)
            MachinedDisc()
                .frame(width: size, height: size)
                .overlay(Circle().stroke(metal.rim, lineWidth: 0.6))
                .shadow(color: .black.opacity(0.6), radius: 5, y: 3)
            Image(systemName: icon).font(.system(size: size * 0.36, weight: .regular)).foregroundStyle(metal.ink)
        }
    }
}
