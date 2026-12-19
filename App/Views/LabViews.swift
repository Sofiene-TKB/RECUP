import SwiftUI

/// Top of each nectar page: the living apparatus that produces this nectar, the nectar's grade,
/// and the glass tubes telling what feeds it and what it feeds.
struct LabHeader: View {
    let kind: ThemeKind
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var tests: TestStore
    @EnvironmentObject var logs: LogStore
    @EnvironmentObject var polar: PolarService

    var body: some View {
        let r = NectarLab.reading(kind, engine: engine, tests: tests, logs: logs, polar: polar)
        VStack(spacing: 12) {
            LabApparatus(kind: kind, level: r?.level ?? 0)
                .frame(height: 190)
            VStack(spacing: 3) {
                Text(kind.nectar).luxLabel()
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(r?.value ?? "—").font(Theme.numerals(40)).foregroundStyle(Theme.platinum)
                    if let r = r {
                        Text(NectarGrade.names[r.grade]).font(.system(size: 15, weight: .light)).foregroundStyle(kind.metal.glowLight)
                    }
                }
                if let r = r {
                    Text(r.detail).font(.system(size: 12, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.85))
                }
                GradeStrip(grade: r?.grade, color: kind.metal.glow).padding(.top, 4)
            }
            NectarTubes(kind: kind)
        }
    }
}

/// Seven small vials, Brut → Doré; the current grade is filled
struct GradeStrip: View {
    let grade: Int?
    let color: Color
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<7, id: \.self) { g in
                let on = grade.map { g <= $0 } ?? false
                Capsule()
                    .fill(on ? (g == 6 ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(color.opacity(0.35 + 0.1 * Double(g)))) : AnyShapeStyle(Color.white.opacity(0.06)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 0.5))
                    .frame(width: 18, height: 6)
            }
        }
    }
}

/// What feeds this nectar and what it feeds (the glass tubes of the lab)
struct NectarTubes: View {
    let kind: ThemeKind
    private var inputs: [ThemeKind] {
        switch kind {
        case .recovery: return [.sleep, .heart, .breath]
        case .sleep: return [.effort, .nutrition]
        case .heart: return [.sleep, .breath]
        case .breath: return [.sleep]
        case .effort: return [.recovery, .nutrition]
        case .performance: return [.recovery, .nutrition, .sleep]
        case .nutrition: return []
        case .coach: return []
        }
    }
    private var outputs: [ThemeKind] {
        switch kind {
        case .recovery: return [.effort, .performance]
        case .sleep: return [.recovery, .heart, .performance]
        case .heart: return [.recovery]
        case .breath: return [.heart, .recovery]
        case .effort: return [.sleep, .performance]
        case .performance: return []
        case .nutrition: return [.effort, .performance, .sleep]
        case .coach: return []
        }
    }
    var body: some View {
        VStack(spacing: 6) {
            if !inputs.isEmpty { row("Nourri par", inputs, incoming: true) }
            if !outputs.isEmpty { row("Nourrit", outputs, incoming: false) }
        }
    }
    private func row(_ title: String, _ ks: [ThemeKind], incoming: Bool) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 10, weight: .medium)).tracking(1.2).textCase(.uppercase)
                .foregroundStyle(Theme.chrome.opacity(0.7)).frame(width: 74, alignment: .leading)
            ForEach(ks) { k in
                HStack(spacing: 4) {
                    if incoming { Image(systemName: "arrow.right").font(.system(size: 8)) }
                    Circle().fill(CelestialArt.color(k.palette.mid)).frame(width: 7, height: 7)
                    Text(k.title).font(.system(size: 11, weight: .light))
                    if !incoming { Image(systemName: "arrow.right").font(.system(size: 8)) }
                }
                .foregroundStyle(Theme.platinum)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Capsule().fill(Color.white.opacity(0.06)).overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 0.5)))
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - The apparatus of each nectar

struct LabApparatus: View {
    let kind: ThemeKind
    let level: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !animated)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            Canvas { g, size in
                draw(g, size: size, t: t, date: ctx.date)
            }
        }
    }

    private var animated: Bool { true }

    private func draw(_ g: GraphicsContext, size: CGSize, t: Double, date: Date) {
        let p = kind.palette
        let mid = CelestialArt.color(p.mid), deep = CelestialArt.color(p.deep), hot = CelestialArt.color(p.hot)
        let glass = Color.white.opacity(0.35)
        let gold = Theme.gold
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let lvl = CGFloat(max(0, min(1, level)))

        func liquid(_ path: Path, level l: CGFloat, top: CGFloat, bottom: CGFloat, wave: CGFloat = 0) {
            var gg = g
            gg.clip(to: path)
            let surface = bottom - (bottom - top) * l
            var w = Path()
            w.move(to: CGPoint(x: 0, y: surface))
            let steps = 24
            for i in 0...steps {
                let x = size.width * CGFloat(i) / CGFloat(steps)
                let y = surface + wave * CGFloat(sin(Double(i) / 3 + t * 2.2))
                w.addLine(to: CGPoint(x: x, y: y))
            }
            w.addLine(to: CGPoint(x: size.width, y: size.height)); w.addLine(to: CGPoint(x: 0, y: size.height)); w.closeSubpath()
            gg.fill(w, with: .linearGradient(Gradient(colors: [mid, deep, Color.black.opacity(0.9)]),
                                             startPoint: CGPoint(x: 0, y: surface), endPoint: CGPoint(x: 0, y: bottom)))
            gg.stroke(Path { q in q.move(to: CGPoint(x: 0, y: surface)); q.addLine(to: CGPoint(x: size.width, y: surface)) },
                      with: .color(hot.opacity(0.7)), lineWidth: 1)
        }

        switch kind {
        case .heart:
            // a round-bottomed vessel that pumps with each heartbeat; a drop climbs the tube on each beat
            let pulse = CGFloat(LiveBody.shared.pulse(at: date))
            let r: CGFloat = 62 * (1 + 0.06 * pulse)
            let body = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r + 20, width: 2 * r, height: 2 * r))
            liquid(body, level: 0.35 + 0.5 * lvl, top: c.y - r + 20, bottom: c.y + r + 20, wave: 2 + 4 * pulse)
            g.stroke(body, with: .color(glass), lineWidth: 1.4)
            let tube = Path(CGRect(x: c.x - 6, y: 0, width: 12, height: c.y - r + 22))
            g.stroke(tube, with: .color(glass), lineWidth: 1)
            let phase = CGFloat(1 - LiveBody.shared.pulse(at: date))
            let dropY = (c.y - r + 18) * (1 - phase)
            g.fill(Path(ellipseIn: CGRect(x: c.x - 4, y: dropY, width: 8, height: 10)), with: .color(mid.opacity(Double(pulse > 0.02 || phase < 0.98 ? 0.9 : 0))))
            g.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.55, y: c.y - r * 0.4 + 20, width: r * 0.35, height: r * 0.2)), with: .color(Color.white.opacity(0.25)))
        case .breath:
            // bellows opening with your breath
            let b = CGFloat(LiveBody.shared.breathTarget())
            let open: CGFloat = 0.25 + 0.2 * (b + 1) / 2
            for side in [-1.0, 1.0] as [CGFloat] {
                var leaf = Path()
                leaf.move(to: CGPoint(x: c.x, y: c.y + 70))
                leaf.addQuadCurve(to: CGPoint(x: c.x + side * 120 * open * 2.2, y: c.y - 40),
                                  control: CGPoint(x: c.x + side * 140 * open * 2.2, y: c.y + 50))
                leaf.addLine(to: CGPoint(x: c.x + side * 20, y: c.y - 70))
                leaf.closeSubpath()
                g.fill(leaf, with: .linearGradient(Gradient(colors: [mid.opacity(0.75), deep.opacity(0.9)]),
                                                   startPoint: CGPoint(x: c.x, y: c.y - 70), endPoint: CGPoint(x: c.x, y: c.y + 70)))
                g.stroke(leaf, with: .color(gold.opacity(0.8)), lineWidth: 1.2)
            }
            g.fill(Path(ellipseIn: CGRect(x: c.x - 8, y: c.y + 62, width: 16, height: 16)), with: .color(gold))
        case .sleep:
            // clepsydra: the night dripped from the top bulb into the bottom one
            let top = Path(ellipseIn: CGRect(x: c.x - 50, y: 8, width: 100, height: 70))
            let bottom = Path(ellipseIn: CGRect(x: c.x - 60, y: 100, width: 120, height: 84))
            liquid(top, level: 1 - lvl * 0.9, top: 8, bottom: 78)
            liquid(bottom, level: lvl, top: 100, bottom: 184, wave: 1)
            g.stroke(top, with: .color(glass), lineWidth: 1.2)
            g.stroke(bottom, with: .color(glass), lineWidth: 1.2)
            g.stroke(Path { q in q.move(to: CGPoint(x: c.x, y: 78)); q.addLine(to: CGPoint(x: c.x, y: 100)) }, with: .color(glass), lineWidth: 2)
            let dy = CGFloat((t * 0.8).truncatingRemainder(dividingBy: 1)) * 22
            g.fill(Path(ellipseIn: CGRect(x: c.x - 2.5, y: 78 + dy, width: 5, height: 7)), with: .color(mid))
        case .effort:
            // alembic over a burner: the flame follows today's effort, bubbles rise
            let flask = Path(ellipseIn: CGRect(x: c.x - 58, y: 30, width: 116, height: 110))
            liquid(flask, level: 0.45 + 0.4 * lvl, top: 30, bottom: 140, wave: 1.5)
            g.stroke(flask, with: .color(glass), lineWidth: 1.2)
            for i in 0..<6 {
                let ph = CGFloat((t * (0.5 + Double(lvl)) + Double(i) / 6).truncatingRemainder(dividingBy: 1))
                let x = c.x - 30 + CGFloat(i) * 12
                g.fill(Path(ellipseIn: CGRect(x: x, y: 130 - ph * 60, width: 4, height: 4)), with: .color(hot.opacity(Double(1 - ph))))
            }
            let flameH: CGFloat = 16 + 34 * lvl
            for k in 0..<3 {
                let f = CGFloat(sin(t * 9 + Double(k))) * 3
                var flame = Path()
                flame.move(to: CGPoint(x: c.x - 16 + CGFloat(k) * 16, y: 182))
                flame.addQuadCurve(to: CGPoint(x: c.x - 8 + CGFloat(k) * 8 + f, y: 182 - flameH),
                                   control: CGPoint(x: c.x - 22 + CGFloat(k) * 18, y: 170 - flameH * 0.4))
                flame.addQuadCurve(to: CGPoint(x: c.x + CGFloat(k) * 16 - 4, y: 182),
                                   control: CGPoint(x: c.x + CGFloat(k) * 14, y: 172 - flameH * 0.3))
                g.fill(flame, with: .linearGradient(Gradient(colors: [hot, mid, deep.opacity(0)]),
                                                    startPoint: CGPoint(x: 0, y: 182), endPoint: CGPoint(x: 0, y: 182 - flameH)))
            }
        case .performance:
            // a spring and its piston: the higher your jump today, the higher the piston
            let pistonY: CGFloat = 150 - 110 * lvl + CGFloat(sin(t * 3)) * 2
            var spring = Path()
            let coils = 9
            for i in 0...coils * 2 {
                let y = 182 - (182 - pistonY - 16) * CGFloat(i) / CGFloat(coils * 2)
                let x = c.x + (i % 2 == 0 ? -28 : 28)
                if i == 0 { spring.move(to: CGPoint(x: c.x, y: 182)) } else { spring.addLine(to: CGPoint(x: x, y: y)) }
            }
            g.stroke(spring, with: .linearGradient(Gradient(colors: [Theme.silver, Theme.chromeDark]), startPoint: CGPoint(x: c.x - 30, y: 0), endPoint: CGPoint(x: c.x + 30, y: 0)), lineWidth: 2.5)
            let piston = Path(roundedRect: CGRect(x: c.x - 44, y: pistonY, width: 88, height: 16), cornerRadius: 4)
            g.fill(piston, with: .linearGradient(Gradient(colors: [mid, deep]), startPoint: CGPoint(x: 0, y: pistonY), endPoint: CGPoint(x: 0, y: pistonY + 16)))
            g.stroke(piston, with: .color(gold.opacity(0.8)), lineWidth: 1)
            g.stroke(Path { q in q.move(to: CGPoint(x: c.x - 70, y: 40)); q.addLine(to: CGPoint(x: c.x + 70, y: 40)) },
                     with: .color(Theme.gold.opacity(0.5)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        case .nutrition:
            // a precision balance: what you ate on one side, what you spent on the other
            let tilt: CGFloat = CGFloat((level - 0.5)) * 0.25
            g.stroke(Path { q in q.move(to: CGPoint(x: c.x, y: 180)); q.addLine(to: CGPoint(x: c.x, y: 60)) }, with: .color(gold), lineWidth: 3)
            var gg = g
            gg.translateBy(x: c.x, y: 60)
            gg.rotate(by: .radians(Double(tilt)))
            gg.stroke(Path { q in q.move(to: CGPoint(x: -110, y: 0)); q.addLine(to: CGPoint(x: 110, y: 0)) }, with: .color(gold), lineWidth: 3)
            for side in [-1.0, 1.0] as [CGFloat] {
                let x = side * 100
                gg.stroke(Path { q in q.move(to: CGPoint(x: x, y: 0)); q.addLine(to: CGPoint(x: x - 26, y: 60)); q.move(to: CGPoint(x: x, y: 0)); q.addLine(to: CGPoint(x: x + 26, y: 60)) },
                          with: .color(gold.opacity(0.6)), lineWidth: 1)
                let pan = Path(ellipseIn: CGRect(x: x - 34, y: 56, width: 68, height: 14))
                gg.fill(pan, with: .color(side < 0 ? mid : deep.opacity(0.9)))
                gg.stroke(pan, with: .color(gold), lineWidth: 1)
            }
            g.fill(Path(ellipseIn: CGRect(x: c.x - 7, y: 53, width: 14, height: 14)), with: .color(gold))
        case .recovery, .coach:
            // the great flask of the élixir
            var flask = Path()
            flask.move(to: CGPoint(x: c.x - 14, y: 10))
            flask.addLine(to: CGPoint(x: c.x - 14, y: 60))
            flask.addQuadCurve(to: CGPoint(x: c.x, y: 184), control: CGPoint(x: c.x - 110, y: 150))
            flask.addQuadCurve(to: CGPoint(x: c.x + 14, y: 60), control: CGPoint(x: c.x + 110, y: 150))
            flask.addLine(to: CGPoint(x: c.x + 14, y: 10))
            flask.closeSubpath()
            liquid(flask, level: lvl * 0.85, top: 40, bottom: 184, wave: 1.5)
            g.stroke(flask, with: .color(glass), lineWidth: 1.4)
            for i in 0..<8 {
                let ph = CGFloat((t * 0.25 + Double(i) / 8).truncatingRemainder(dividingBy: 1))
                let x = c.x - 40 + CGFloat(i) * 11
                let y = 180 - ph * (180 - (184 - 144 * lvl * 0.85))
                g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2.5, height: 2.5)), with: .color(hot.opacity(Double(0.8 * (1 - ph)))))
            }
        }
    }
}
