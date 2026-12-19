import SwiftUI

/// Where you can go from the hive
enum HiveRoute: Hashable {
    case theme(ThemeKind)
    case atelier
    case observatory
}

/// Home: the golden hive. Your body produces nectars; the hive stores today's.
/// The royal cell holds the élixir of the day (your charge); the six cells around hold each nectar,
/// filled to today's level, sealed with golden wax when its goal is reached.
struct HiveHome: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var polar: PolarService
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    @Namespace private var zoom

    @State private var path: [HiveRoute] = []
    @State private var showSettings = false
    @State private var showBelt = false
    @State private var showStart = false
    @State private var showLog = false

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { geo in
                let w: CGFloat = geo.size.width
                let R: CGFloat = min(w / 5.3, geo.size.height * 0.105)
                VStack(spacing: 14) {
                    topBar
                    verdict
                    Spacer(minLength: 0)
                    hive(R: R).frame(width: R * 5.2, height: R * 5.4)
                    Spacer(minLength: 0)
                    doors
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .background(CelestialBackground(kind: .recovery, showBody: false).ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HiveRoute.self) { r in
                switch r {
                case .theme(let k):
                    ThemePage(kind: k).navigationTransition(.zoom(sourceID: k, in: zoom))
                case .atelier:
                    AtelierHub()
                case .observatory:
                    ObservatoryView()
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showBelt) { NavigationStack { BeltSheet() }.presentationDetents([.medium, .large]) }
            .sheet(isPresented: $showStart) { StartSheet() }
            .sheet(isPresented: $showLog) { LogPickerView() }
            .onAppear { BreathStore.shared.refresh(nights: engine.nights) }
        }
    }

    // MARK: top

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

    /// The verdict of the day, always readable at once
    private var verdict: some View {
        let read = engine.dayRead
        return VStack(spacing: 4) {
            Text(engine.todayCharge?.score == nil ? "Élixir en préparation" : read.level)
                .font(.system(size: 26, weight: .thin)).foregroundStyle(Theme.platinum)
            Text(engine.todayCharge?.score == nil ? "Porte la ceinture une nuit pour distiller ton premier élixir." : read.message)
                .font(.system(size: 13, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.85))
                .multilineTextAlignment(.center).lineLimit(3)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: hive

    private func hive(R: CGFloat) -> some View {
        let cx: CGFloat = R * 2.6
        let cy: CGFloat = R * 2.7
        let d: CGFloat = R * 1.732 + 4                     // distance between neighbour centres (+ a gap)
        return ZStack {
            ForEach(Array(ThemeKind.orbit.enumerated()), id: \.element) { i, k in
                let a: Double = (-90 + Double(i) * 60) * Double.pi / 180
                Button { path.append(.theme(k)) } label: {
                    HexCell(kind: k, reading: reading(k), R: R)
                }
                .buttonStyle(PressableStyle())
                .matchedTransitionSource(id: k, in: zoom)
                .position(x: cx + d * CGFloat(cos(a)), y: cy + d * CGFloat(sin(a)))
            }
            Button { path.append(.theme(.recovery)) } label: {
                HexCell(kind: .recovery, reading: reading(.recovery), R: R, royal: true)
            }
            .buttonStyle(PressableStyle())
            .matchedTransitionSource(id: ThemeKind.recovery, in: zoom)
            .position(x: cx, y: cy)
        }
    }

    private func reading(_ k: ThemeKind) -> NectarReading? {
        NectarLab.reading(k, engine: engine, tests: tests, logs: logs, polar: polar)
    }

    // MARK: doors

    private var doors: some View {
        HStack(spacing: 0) {
            Button { path.append(.atelier) } label: { door("Atelier", "flask") }
                .buttonStyle(PressableStyle()).frame(maxWidth: .infinity)
            Button { showStart = true } label: { door("Démarrer", "play.fill") }
                .buttonStyle(PressableStyle()).frame(maxWidth: .infinity)
            Button { showLog = true } label: { door("Saisir", "square.and.pencil") }
                .buttonStyle(PressableStyle()).frame(maxWidth: .infinity)
            Button { path.append(.observatory) } label: { door("Temps", "clock.arrow.circlepath") }
                .buttonStyle(PressableStyle()).frame(maxWidth: .infinity)
        }
    }

    private func door(_ title: String, _ icon: String) -> some View {
        VStack(spacing: 6) {
            MachinedButtonFace(icon: icon, size: 44)
            Text(title).luxLabel()
        }
    }
}

// MARK: - A cell of the hive

struct HexShape: InsettableShape {
    var insetAmount: CGFloat = 0
    /// flat-top regular hexagon
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY)
        let R = min(r.width / 2, r.height / 1.732) - insetAmount
        var p = Path()
        for i in 0..<6 {
            let a = Double(i) * Double.pi / 3
            let pt = CGPoint(x: c.x + R * CGFloat(cos(a)), y: c.y + R * CGFloat(sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
    func inset(by amount: CGFloat) -> HexShape {
        var s = self
        s.insetAmount += amount
        return s
    }
}

struct HexCell: View {
    let kind: ThemeKind
    let reading: NectarReading?
    let R: CGFloat
    var royal = false

    var body: some View {
        let w: CGFloat = R * 2
        let h: CGFloat = R * 1.732
        ZStack {
            // dark glass
            HexShape().fill(LinearGradient(colors: [Color(white: 0.10).opacity(0.92), Color(white: 0.03).opacity(0.95)],
                                           startPoint: .top, endPoint: .bottom))
            // the nectar
            if kind == .heart || kind == .breath {
                TimelineView(.animation(minimumInterval: 1 / 60)) { ctx in
                    NectarLiquid(kind: kind, level: liveLevel(ctx.date), height: h)
                }
                .clipShape(HexShape())
            } else {
                NectarLiquid(kind: kind, level: reading?.level ?? 0, height: h)
                    .clipShape(HexShape())
            }
            // golden wax seal: goal reached
            if reading?.sealed == true {
                HexShape().fill(RadialGradient(colors: [Theme.goldLight.opacity(0.35), Theme.gold.opacity(0.12), .clear],
                                               center: UnitPoint(x: 0.35, y: 0.25), startRadius: 2, endRadius: R))
                Image(systemName: "seal.fill").font(.system(size: R * 0.2)).foregroundStyle(Theme.goldGradient)
                    .shadow(color: .black.opacity(0.6), radius: 2)
                    .offset(x: R * 0.55, y: -h * 0.3)
            }
            // bevelled golden frame
            HexShape().stroke(LinearGradient(colors: [Theme.goldLight, Theme.gold, Theme.goldDeep, Theme.gold],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: royal ? 4 : 3)
            HexShape().inset(by: royal ? 5 : 4).stroke(Color.white.opacity(0.12), lineWidth: 0.6)
            // engraved text
            VStack(spacing: 2) {
                Text(royal ? "ÉLIXIR" : kind.title.uppercased())
                    .font(.system(size: max(8, R * 0.13), weight: .medium)).tracking(1.5)
                    .foregroundStyle(kind.metal.glowLight)
                Text(reading?.value ?? "—")
                    .font(Theme.numerals(royal ? R * 0.42 : R * 0.26, .light))
                    .foregroundStyle(Theme.platinum)
                    .lineLimit(1).minimumScaleFactor(0.5)
                if let r = reading {
                    Text(royal ? r.detail : NectarGrade.names[r.grade])
                        .font(.system(size: max(8, R * 0.12), weight: .light)).foregroundStyle(Theme.chrome)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .shadow(color: .black.opacity(0.9), radius: 3)
            .padding(.horizontal, R * 0.2)
        }
        .frame(width: w, height: h)
        .shadow(color: (royal ? Theme.gold : kind.metal.glow).opacity(royal ? 0.45 : 0.25), radius: royal ? 18 : 10)
    }

    private func liveLevel(_ date: Date) -> Double {
        let base = reading?.level ?? 0
        if kind == .heart { return base + 0.04 * LiveBody.shared.pulse(at: date) }
        return base + 0.05 * LiveBody.shared.breathTarget()
    }
}

/// Liquid of a nectar in its vessel: colour of the theme, a bright meniscus, a soft inner light
struct NectarLiquid: View {
    let kind: ThemeKind
    let level: Double
    let height: CGFloat

    var body: some View {
        let p = kind.palette
        let top = CelestialArt.color(p.hot), mid = CelestialArt.color(p.mid), deep = CelestialArt.color(p.deep)
        let fill: CGFloat = height * CGFloat(max(0, min(1, level)))
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            ZStack(alignment: .top) {
                LinearGradient(colors: [mid.opacity(0.95), deep.opacity(0.95), Color.black.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                // meniscus
                Rectangle().fill(top.opacity(0.85)).frame(height: 1.5).blur(radius: 0.6)
                LinearGradient(colors: [top.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom).frame(height: 10)
            }
            .frame(height: fill)
        }
    }
}
