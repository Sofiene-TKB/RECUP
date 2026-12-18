import SwiftUI

/// Rotary knob with mechanical detents (haptic click at every step) and inertia after a flick.
struct RotaryKnob: View {
    @Environment(\.luxMetal) private var metal
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var label: String = ""
    var unit: String = ""
    var digits: Int = 0
    var size: CGFloat = 120
    /// Degrees of rotation for one step
    var degreesPerStep: Double = 0

    @State private var angle: Double = 0          // visual rotation of the knob cap
    @State private var lastDragAngle: Double?
    @State private var velocity: Double = 0       // degrees per second
    @State private var lastTime = Date()
    @State private var inertia: Task<Void, Never>?
    @State private var accum: Double = 0          // degrees not yet turned into steps

    private var perStep: Double {
        if degreesPerStep > 0 { return degreesPerStep }
        let steps = (range.upperBound - range.lowerBound) / step
        return max(6, min(30, 300 / max(steps, 1)))
    }

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                // milled bay with a scale engraved around it
                RecessedWell(shape: Circle()).frame(width: size + 30, height: size + 30)
                // engraved scale; the steps already reached glow (one drawing, not 41 views)
                Canvas { ctx, sz in
                    let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                    let r1: CGFloat = size / 2 + 22
                    for i in 0...40 {
                        let on = Double(i) / 40 <= fraction + 0.0001
                        let major = i % 10 == 0
                        let a: Double = (-135 + Double(i) * 270 / 40) * Double.pi / 180
                        let r2: CGFloat = r1 - (major ? 7 : 4)
                        var t = Path()
                        t.move(to: CGPoint(x: c.x + r1 * CGFloat(sin(a)), y: c.y - r1 * CGFloat(cos(a))))
                        t.addLine(to: CGPoint(x: c.x + r2 * CGFloat(sin(a)), y: c.y - r2 * CGFloat(cos(a))))
                        ctx.stroke(t, with: .color(on ? metal.glowLight : Theme.silver.opacity(0.22)), lineWidth: major ? 1.6 : 0.8)
                    }
                }
                .frame(width: size + 50, height: size + 50)
                // fixed shadow under the knob (a turning shadow would be recomputed every frame)
                Circle().fill(Color.black.opacity(0.7)).frame(width: size, height: size).offset(y: 7).blur(radius: 8)
                // knurled edge (watch crown), turning with the knob
                ZStack {
                    Circle()
                        .fill(AngularGradient(colors: [metal.light, metal.dark, metal.light, metal.dark, metal.light], center: .center))
                    Canvas { ctx, sz in
                        let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                        let r1: CGFloat = sz.width / 2
                        let r2: CGFloat = r1 - size * 0.06
                        for i in 0..<72 {
                            let a: Double = Double(i) * 5 * Double.pi / 180
                            var t = Path()
                            t.move(to: CGPoint(x: c.x + r1 * CGFloat(sin(a)), y: c.y - r1 * CGFloat(cos(a))))
                            t.addLine(to: CGPoint(x: c.x + r2 * CGFloat(sin(a)), y: c.y - r2 * CGFloat(cos(a))))
                            ctx.stroke(t, with: .color(Color.black.opacity(0.35)), lineWidth: 0.8)
                        }
                    }
                }
                .frame(width: size, height: size)
                .rotationEffect(.degrees(angle))
                // machined top, concentric brushing; the light stays still while the knob turns
                MachinedDisc(lightAngle: -angle * 0.15)
                    .frame(width: size * 0.86, height: size * 0.86)
                    .overlay(Circle().stroke(LinearGradient(colors: [.white, Theme.chromeDark], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
                    .overlay(
                        // engraved index with a small champagne light
                        Capsule().fill(metal.glowLight)
                            .frame(width: 2.2, height: size * 0.1)
                            .shadow(color: metal.glow, radius: 3)
                            .offset(y: -size * 0.33)
                            .rotationEffect(.degrees(angle))
                    )
                // value engraved in the centre
                VStack(spacing: 1) {
                    Text(String(format: "%.\(digits)f", value))
                        .font(Theme.numerals(size * 0.19, .light))
                        .foregroundStyle(metal.ink)
                        .shadow(color: .white.opacity(0.7), radius: 0, x: 0, y: 0.8)
                        .contentTransition(.numericText())
                    if !unit.isEmpty {
                        Text(unit).font(.system(size: size * 0.075, weight: .medium)).tracking(1)
                            .foregroundStyle(metal.ink.opacity(0.7))
                    }
                }
            }
            .frame(width: size + 50, height: size + 50)
            .contentShape(Circle())
            .gesture(drag)
            if !label.isEmpty {
                Text(label).luxLabel()
            }
        }
        .sensoryFeedback(.selection, trigger: value)
    }

    private var fraction: Double {
        (value - range.lowerBound) / max(range.upperBound - range.lowerBound, 0.0001)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { g in
                inertia?.cancel()
                let c = CGPoint(x: (size + 50) / 2, y: (size + 50) / 2)
                let a = atan2(g.location.y - c.y, g.location.x - c.x) * 180 / .pi
                if let last = lastDragAngle {
                    var d = a - last
                    if d > 180 { d -= 360 }
                    if d < -180 { d += 360 }
                    let now = Date()
                    let dt = max(now.timeIntervalSince(lastTime), 1 / 240)
                    velocity = 0.6 * velocity + 0.4 * (d / dt)
                    lastTime = now
                    turn(d)
                }
                lastDragAngle = a
            }
            .onEnded { _ in
                lastDragAngle = nil
                let v0 = velocity
                velocity = 0
                guard abs(v0) > 90 else { return }
                inertia = Task { @MainActor in
                    var v = v0
                    while abs(v) > 20 && !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 8_333_333)    // 120 Hz
                        turn(v / 120)
                        v *= 0.94
                    }
                }
            }
    }

    private func turn(_ degrees: Double) {
        accum += degrees
        var changed = false
        while accum >= perStep {
            accum -= perStep
            if value + step <= range.upperBound + 1e-9 { value = min(range.upperBound, value + step); changed = true }
        }
        while accum <= -perStep {
            accum += perStep
            if value - step >= range.lowerBound - 1e-9 { value = max(range.lowerBound, value - step); changed = true }
        }
        let atLimit = (degrees > 0 && value >= range.upperBound) || (degrees < 0 && value <= range.lowerBound)
        if !atLimit { angle += degrees } else { accum = 0 }
        _ = changed
    }
}

/// Glass slider with a polished chrome thumb whose reflection follows its position
struct LuxSlider: View {
    @Environment(\.luxMetal) private var metal
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var label: String = ""
    var unit: String = ""
    var digits: Int = 0
    @State private var dragging = false

    private var fraction: Double { (value - range.lowerBound) / max(range.upperBound - range.lowerBound, 0.0001) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                if !label.isEmpty { Text(label).luxLabel() }
                Spacer()
                Text(String(format: "%.\(digits)f", value))
                    .font(Theme.numerals(28))
                    .foregroundStyle(Theme.platinum)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: value)
                Text(unit).font(.caption).foregroundStyle(Theme.chrome.opacity(0.6))
            }
            GeometryReader { geo in
                let w = geo.size.width
                let x = CGFloat(fraction) * (w - 36) + 18
                ZStack(alignment: .topLeading) {
                    // milled groove
                    RecessedWell(shape: Capsule())
                        .frame(height: 8)
                        .offset(y: 16)
                    // champagne light in the groove
                    Capsule().fill(metal.glowGradient)
                        .frame(width: max(0, x - 6), height: 2)
                        .shadow(color: metal.glow.opacity(dragging ? 0.9 : 0.5), radius: dragging ? 5 : 2)
                        .offset(x: 3, y: 19)
                    // engraved scale
                    Canvas { ctx, size in
                        let n = 40
                        for i in 0...n {
                            let px = 18 + (size.width - 36) * CGFloat(i) / CGFloat(n)
                            let major = i % 10 == 0, mid = i % 5 == 0
                            let h: CGFloat = major ? 7 : (mid ? 5 : 3)
                            ctx.fill(Path(CGRect(x: px - 0.4, y: 0, width: major ? 1 : 0.7, height: h)),
                                     with: .color(Theme.silver.opacity(major ? 0.6 : 0.25)))
                        }
                    }
                    .frame(height: 8)
                    .offset(y: 34)
                    // machined thumb (oval, like a mixing-desk fader)
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(LinearGradient(colors: [.white, Theme.silver, Theme.chromeDark], startPoint: .top, endPoint: .bottom))
                        MachinedDisc(lightAngle: Double(fraction) * 120 - 60)
                            .frame(width: 14, height: 14)
                            .clipShape(Capsule())
                        Capsule().fill(metal.ink.opacity(0.7)).frame(width: 1.2, height: 18)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.white.opacity(0.7), lineWidth: 0.6))
                    .frame(width: 22, height: dragging ? 36 : 34)
                    .shadow(color: .black.opacity(0.7), radius: dragging ? 9 : 5, y: dragging ? 7 : 4)
                    .position(x: x, y: 20)
                }
                .frame(height: geo.size.height, alignment: .top)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            if !dragging { withAnimation(.spring(response: 0.25)) { dragging = true } }
                            let f = min(1, max(0, (g.location.x - 18) / (w - 36)))
                            let raw = range.lowerBound + Double(f) * (range.upperBound - range.lowerBound)
                            let snapped = (raw / step).rounded() * step
                            if snapped != value { value = min(range.upperBound, max(range.lowerBound, snapped)) }
                        }
                        .onEnded { _ in withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { dragging = false } }
                )
            }
            .frame(height: 46)
        }
        .sensoryFeedback(.selection, trigger: value)
    }
}

/// Watch-style dial with an animated gold needle
struct DialGauge: View {
    @Environment(\.luxMetal) private var metal
    let value: Double
    let range: ClosedRange<Double>
    var label: String = ""
    var unit: String = ""
    var digits: Int = 0
    var size: CGFloat = 180
    var zones: [(Double, Color)] = []     // (upper bound, colour) arcs

    private var fraction: Double { min(1, max(0, (value - range.lowerBound) / max(range.upperBound - range.lowerBound, 0.0001))) }

    var body: some View {
        ZStack {
            WatchDial(size: size)
            // zone arcs: very thin, muted metal tones
            ForEach(Array(zones.enumerated()), id: \.offset) { i, z in
                let lo = i == 0 ? range.lowerBound : zones[i - 1].0
                let f0 = (lo - range.lowerBound) / (range.upperBound - range.lowerBound)
                let f1 = (z.0 - range.lowerBound) / (range.upperBound - range.lowerBound)
                Circle()
                    .trim(from: max(0, f0) * 0.75, to: min(1, f1) * 0.75)
                    .stroke(z.1.opacity(0.55), style: StrokeStyle(lineWidth: 2))
                    .rotationEffect(.degrees(135))
                    .padding(size * 0.17)
            }
            // progress arc with a soft champagne glow
            Circle()
                .trim(from: 0, to: fraction * 0.75)
                .stroke(metal.glowGradient, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                .shadow(color: metal.glow.opacity(0.7), radius: 3)
                .rotationEffect(.degrees(135))
                .padding(size * 0.14)
                .animation(.spring(response: 0.6, dampingFraction: 0.7), value: fraction)
            // dauphine hand
            DauphineHand()
                .fill(LinearGradient(colors: [metal.glowLight, metal.glow, metal.glowDeep], startPoint: .leading, endPoint: .trailing))
                .frame(width: size * 0.045, height: size * 0.38)
                .offset(y: -size * 0.19)
                .rotationEffect(.degrees(-135 + fraction * 270))
                .shadow(color: .black.opacity(0.8), radius: 2, x: 1, y: 2)
                .animation(.spring(response: 0.7, dampingFraction: 0.62), value: fraction)
            MachinedDisc().frame(width: size * 0.06, height: size * 0.06)
            VStack(spacing: 2) {
                Spacer()
                Text(String(format: "%.\(digits)f", value))
                    .font(Theme.numerals(size * 0.15))
                    .foregroundStyle(Theme.platinum)
                    .contentTransition(.numericText())
                Text(unit.isEmpty ? label : unit).luxLabel()
            }
            .padding(.bottom, size * 0.14)
        }
        .frame(width: size, height: size)
    }
}

/// Watch hand: long tapered blade
struct DauphineHand: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY * 0.82))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY * 0.82))
        p.closeSubpath()
        return p
    }
}

/// Engraved section header
struct LuxHeader: View {
    let title: String
    var body: some View {
        HStack(spacing: 10) {
            Text(title).luxLabel()
            Rectangle().fill(LinearGradient(colors: [Theme.silver.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing))
                .frame(height: 0.5)
        }
    }
}

extension Binding where Value == Int {
    /// Lets an Int setting be driven by a knob or slider
    var asDouble: Binding<Double> {
        Binding<Double>(get: { Double(self.wrappedValue) }, set: { self.wrappedValue = Int($0.rounded()) })
    }
}
