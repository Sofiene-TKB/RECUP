import SwiftUI

/// Home: your charge of the day is the core; the six themes orbit around it at different depths.
/// Turn the orbit with a finger (inertia, a detent each time a theme reaches the front),
/// touch a theme to dive into it.
struct OrbitHome: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var pedo: PedometerStore
    @Namespace private var zoom

    @State private var path: [ThemeKind] = []
    @State private var rot: Double = 0
    @State private var dragStartRot: Double?
    @State private var lastDragX: CGFloat = 0
    @State private var lastDragTime = Date()
    @State private var velocity: Double = 0
    @State private var inertia: Task<Void, Never>?
    @State private var front = 0
    @State private var showSettings = false
    @State private var showBelt = false
    @State private var showStart = false
    @State private var showLog = false

    private let bodies = ThemeKind.orbit
    private var step: Double { 2 * Double.pi / Double(bodies.count) }

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                ZStack {
                    VStack(spacing: 0) {
                        topBar
                        Spacer(minLength: 0)
                    }
                    orbit(width: w, height: h)
                    VStack(spacing: 14) {
                        Spacer(minLength: 0)
                        frontPlate
                        actions
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                }
            }
            .background(NebulaBackground(palette: ThemeKind.recovery.palette))
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ThemeKind.self) { k in
                ThemePage(kind: k)
                    .navigationTransition(.zoom(sourceID: k, in: zoom))
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showBelt) { NavigationStack { BeltSheet() }.presentationDetents([.medium, .large]) }
            .sheet(isPresented: $showStart) { StartSheet() }
            .sheet(isPresented: $showLog) { LogPickerView() }
        }
    }

    // MARK: top

    private var topBar: some View {
        HStack {
            Button { showBelt = true } label: {
                ZStack(alignment: .topTrailing) {
                    MachinedButtonFace(icon: "heart.text.square", size: 42)
                    Circle().fill(polar.quality.color).frame(width: 9, height: 9)
                        .overlay(Circle().stroke(Color.black.opacity(0.8), lineWidth: 1.5))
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
            Button { showSettings = true } label: { MachinedButtonFace(icon: "person.fill", size: 42) }
                .buttonStyle(PressableStyle())
        }
        .padding(.horizontal)
        .padding(.top, 6)
    }

    // MARK: orbit

    private func orbit(width w: CGFloat, height h: CGFloat) -> some View {
        let cx: CGFloat = w / 2
        let cy: CGFloat = h * 0.40
        let rx: CGFloat = w * 0.40
        let ry: CGFloat = w * 0.16
        return ZStack {
            // orbit path, faint, broken behind the core
            Ellipse()
                .stroke(LinearGradient(colors: [Theme.silver.opacity(0.05), Theme.silver.opacity(0.28)], startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 0.7, dash: [2, 5]))
                .frame(width: rx * 2, height: ry * 2)
                .position(x: cx, y: cy)
            ForEach(Array(bodies.enumerated()), id: \.element) { i, k in
                let a: Double = rot + Double(i) * step + Double.pi / 2
                let depth: Double = sin(a)
                let x: CGFloat = cx + rx * CGFloat(cos(a))
                let y: CGFloat = cy + ry * CGFloat(depth)
                let near: Double = (depth + 1) / 2
                Button { open(k) } label: {
                    OrbitBody(kind: k, value: valueText(k), size: 74)
                        .environment(\.luxMetal, k.metal)
                }
                .buttonStyle(PressableStyle())
                .matchedTransitionSource(id: k, in: zoom)
                .scaleEffect(0.52 + 0.48 * near)
                .opacity(0.45 + 0.55 * near)
                .blur(radius: depth < -0.2 ? CGFloat(-depth) * 1.6 : 0)
                .position(x: x, y: y)
                .zIndex(depth)
            }
            // the core: today's charge
            Button { open(.recovery) } label: { CoreDial() }
                .buttonStyle(PressableStyle())
                .matchedTransitionSource(id: ThemeKind.recovery, in: zoom)
                .position(x: cx, y: cy)
                .zIndex(0)
        }
        .frame(width: w, height: h)
        .contentShape(Rectangle())
        .gesture(spin(radius: rx))
        .sensoryFeedback(.selection, trigger: front)
    }

    private func open(_ k: ThemeKind) {
        inertia?.cancel()
        path.append(k)
    }

    private func spin(radius: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { g in
                inertia?.cancel()
                if dragStartRot == nil {
                    dragStartRot = rot
                    lastDragX = g.location.x
                    lastDragTime = Date()
                    velocity = 0
                }
                let now = Date()
                let dt: Double = max(now.timeIntervalSince(lastDragTime), 1.0 / 240)
                let dx: Double = Double(g.location.x - lastDragX)
                let instant: Double = -dx / Double(radius) / dt
                velocity = velocity * 0.6 + instant * 0.4
                lastDragX = g.location.x
                lastDragTime = now
                rot = (dragStartRot ?? rot) - Double(g.translation.width) / Double(radius)
                updateFront()
            }
            .onEnded { _ in
                dragStartRot = nil
                let v0 = velocity
                inertia = Task { @MainActor in
                    var v = v0
                    while abs(v) > 0.4 && !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 8_333_333)
                        rot += v / 120
                        v *= 0.955
                        updateFront()
                    }
                    guard !Task.isCancelled else { return }
                    // settle on the nearest theme
                    let target: Double = (rot / step).rounded() * step
                    withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) { rot = target }
                    updateFront()
                }
            }
    }

    private func updateFront() {
        let n = bodies.count
        let idx = Int((-rot / step).rounded())
        let f = ((idx % n) + n) % n
        if f != front { front = f }
    }

    // MARK: front plate and actions

    private var frontPlate: some View {
        let k = bodies[front]
        return Button { open(k) } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(k.title).luxLabel()
                    Text(valueText(k).isEmpty ? "—" : valueText(k))
                        .font(Theme.numerals(34, .thin)).foregroundStyle(Theme.platinum)
                        .contentTransition(.numericText())
                    Text(subtitle(k)).font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.8))
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .light)).foregroundStyle(k.metal.glowLight)
            }
            .tintCard()
            .environment(\.luxMetal, k.metal)
        }
        .buttonStyle(PressableStyle())
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: front)
    }

    private var actions: some View {
        HStack(spacing: 0) {
            actionButton("Démarrer", "play.fill") { showStart = true }
            actionButton("Saisir", "square.and.pencil") { showLog = true }
            NavigationLink { PlannerView().environment(\.luxMetal, ThemeKind.recovery.metal) } label: {
                actionFace("Viser", "scope")
            }
            .buttonStyle(PressableStyle())
            .frame(maxWidth: .infinity)
        }
    }

    private func actionButton(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { actionFace(title, icon) }
            .buttonStyle(PressableStyle())
            .frame(maxWidth: .infinity)
    }

    private func actionFace(_ title: String, _ icon: String) -> some View {
        VStack(spacing: 6) {
            MachinedButtonFace(icon: icon, size: 52)
            Text(title).luxLabel()
        }
    }

    // MARK: values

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
            return engine.todayLoad?.effort.map { "\(Int($0.rounded()))" } ?? ""
        case .performance:
            return tests.best(.cmj, key: "h").map { String(format: "%.1f cm", $0) } ?? ""
        case .coach:
            return "IA"
        case .recovery:
            return engine.todayCharge?.score.map { "\(Int($0.rounded()))" } ?? ""
        }
    }

    private func subtitle(_ k: ThemeKind) -> String {
        switch k {
        case .heart: return polar.currentHR != nil ? "En direct · le fond bat avec ton cœur" : "FC de repos de la nuit"
        case .breath: return LiveBody.shared.breathLive ? "En direct · le fond respire avec toi" : "Moyenne des 7 derniers jours"
        case .sleep: return engine.lastNight?.sleepScore.map { "Score de la nuit : \($0)" } ?? "Dernière nuit"
        case .effort: return "Effort du jour, sur 100"
        case .performance: return "Meilleur saut CMJ"
        case .coach: return "Pose une question sur tout ton historique"
        case .recovery: return "Charge du jour"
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

/// One theme of the orbit: a metal sphere in its own colour. Heart beats, breath swells, live.
struct OrbitBody: View {
    let kind: ThemeKind
    let value: String
    var size: CGFloat = 74
    @Environment(\.luxMetal) private var metal

    var body: some View {
        VStack(spacing: 6) {
            if kind == .heart || kind == .breath {
                TimelineView(.animation(minimumInterval: 1 / 60)) { ctx in
                    sphere.scaleEffect(liveScale(ctx.date))
                }
            } else {
                sphere
            }
            Text(kind.title).font(.system(size: 11, weight: .medium)).tracking(1.5).textCase(.uppercase)
                .foregroundStyle(metal.glowLight)
                .shadow(color: .black, radius: 3)
        }
    }

    private func liveScale(_ date: Date) -> CGFloat {
        if kind == .heart { return 1 + 0.09 * CGFloat(LiveBody.shared.pulse(at: date)) }
        return 1 + 0.07 * CGFloat(LiveBody.shared.breath(at: date))
    }

    private var sphere: some View {
        ZStack {
            Circle().fill(metal.glow.opacity(0.35)).frame(width: size * 1.25, height: size * 1.25).blur(radius: 14)
            Circle()
                .fill(RadialGradient(colors: [metal.light, metal.base, metal.dark, Color.black],
                                     center: UnitPoint(x: 0.34, y: 0.28), startRadius: 1, endRadius: size * 0.75))
            // brushed rings, like a machined bead
            MachinedDisc().opacity(0.25).blendMode(.overlay)
            Ellipse().fill(LinearGradient(colors: [Color.white.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.55, height: size * 0.3)
                .offset(x: -size * 0.08, y: -size * 0.26)
            Circle().stroke(metal.rim, lineWidth: 0.8)
            VStack(spacing: 1) {
                Image(systemName: kind.icon).font(.system(size: size * 0.24, weight: .light))
                if !value.isEmpty {
                    Text(value).font(.system(size: size * 0.13, weight: .regular).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .foregroundStyle(metal.ink)
            .padding(.horizontal, 6)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.7), radius: 12, y: 8)
    }
}

/// The core of the orbit: today's charge on a watch dial
struct CoreDial: View {
    @EnvironmentObject var engine: AnalysisEngine
    var body: some View {
        let c = engine.todayCharge
        VStack(spacing: 6) {
            LiquidOrb(value: c?.score, color: Theme.gold, size: 150)
                .environment(\.luxMetal, ThemeKind.recovery.metal)
            Text(c?.score == nil ? "CHARGE · CALIBRAGE" : "CHARGE").luxGoldLabel()
        }
    }
}
