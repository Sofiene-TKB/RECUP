import SwiftUI

/// Rotary knob with mechanical detents (haptic click at every step) and inertia after a flick.
struct RotaryKnob: View {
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
        VStack(spacing: 10) {
            ZStack {
                // Graduated ring
                ForEach(0..<60, id: \.self) { i in
                    Capsule()
                        .fill(i % 5 == 0 ? Theme.gold.opacity(0.9) : Color.white.opacity(0.25))
                        .frame(width: i % 5 == 0 ? 2 : 1, height: i % 5 == 0 ? 9 : 5)
                        .offset(y: -size / 2 - 8)
                        .rotationEffect(.degrees(Double(i) * 6))
                }
                // Progress arc
                Circle()
                    .trim(from: 0, to: fraction * 0.75)
                    .stroke(Theme.goldGradient, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .frame(width: size + 34, height: size + 34)
                    .animation(.spring(response: 0.3, dampingFraction: 0.8), value: fraction)
                // Knob body: knurled chrome
                Circle()
                    .fill(AngularGradient(colors: [Theme.chrome, Theme.chromeDark, Color.white.opacity(0.9), Theme.chromeDark, Theme.chrome, Color.white.opacity(0.7), Theme.chrome],
                                          center: .center))
                    .overlay(
                        ForEach(0..<48, id: \.self) { i in
                            Rectangle().fill(Color.black.opacity(0.18)).frame(width: 1, height: size * 0.08)
                                .offset(y: -size / 2 + size * 0.04)
                                .rotationEffect(.degrees(Double(i) * 7.5))
                        }
                    )
                    .rotationEffect(.degrees(angle))
                    .shadow(color: .black.opacity(0.7), radius: 10, y: 8)
                // Cap with gold indicator
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.22), Color(white: 0.08)], center: .init(x: 0.35, y: 0.3), startRadius: 2, endRadius: size * 0.45))
                    .frame(width: size * 0.8, height: size * 0.8)
                    .overlay(
                        Capsule().fill(Theme.goldGradient)
                            .frame(width: 3, height: size * 0.14)
                            .offset(y: -size * 0.28)
                            .rotationEffect(.degrees(angle))
                    )
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 0.8))
                VStack(spacing: 0) {
                    Text(String(format: "%.\(digits)f", value))
                        .font(.system(size: size * 0.2, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.goldLight)
                        .contentTransition(.numericText())
                    if !unit.isEmpty {
                        Text(unit).font(.system(size: size * 0.09, weight: .medium)).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: size + 40, height: size + 40)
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
                let c = CGPoint(x: (size + 40) / 2, y: (size + 40) / 2)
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
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var label: String = ""
    var unit: String = ""
    var digits: Int = 0
    @State private var dragging = false

    private var fraction: Double { (value - range.lowerBound) / max(range.upperBound - range.lowerBound, 0.0001) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                if !label.isEmpty { Text(label).luxLabel() }
                Spacer()
                Text(String(format: "%.\(digits)f", value))
                    .font(.system(size: 26, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.goldLight)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: value)
                Text(unit).font(.caption).foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                let w = geo.size.width
                let x = CGFloat(fraction) * (w - 30) + 15
                ZStack(alignment: .leading) {
                    Capsule().fill(.ultraThinMaterial)
                        .overlay(Capsule().fill(Color.black.opacity(0.45)))
                        .overlay(Capsule().stroke(Theme.hairline, lineWidth: 0.8))
                        .frame(height: 10)
                    Capsule().fill(Theme.goldGradient)
                        .frame(width: max(10, x), height: 10)
                        .shadow(color: Theme.gold.opacity(0.5), radius: dragging ? 8 : 3)
                    Circle()
                        .fill(AngularGradient(colors: [Theme.chrome, Color.white, Theme.chromeDark, Theme.chrome],
                                              center: .center, angle: .degrees(fraction * 300)))
                        .overlay(Circle().fill(RadialGradient(colors: [Color.white.opacity(0.8), .clear],
                                                              center: UnitPoint(x: 0.25 + 0.5 * fraction, y: 0.25),
                                                              startRadius: 0, endRadius: 12)))
                        .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 0.5))
                        .frame(width: dragging ? 34 : 30, height: dragging ? 34 : 30)
                        .shadow(color: .black.opacity(0.6), radius: 6, y: 4)
                        .position(x: x, y: geo.size.height / 2)
                }
                .frame(height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            if !dragging { withAnimation(.spring(response: 0.25)) { dragging = true } }
                            let f = min(1, max(0, (g.location.x - 15) / (w - 30)))
                            let raw = range.lowerBound + Double(f) * (range.upperBound - range.lowerBound)
                            let snapped = (raw / step).rounded() * step
                            if snapped != value { value = min(range.upperBound, max(range.lowerBound, snapped)) }
                        }
                        .onEnded { _ in withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { dragging = false } }
                )
            }
            .frame(height: 40)
        }
        .sensoryFeedback(.selection, trigger: value)
    }
}

/// Watch-style dial with an animated gold needle
struct DialGauge: View {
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
            Circle().fill(RadialGradient(colors: [Color(white: 0.12), Color(white: 0.03)], center: .center, startRadius: 5, endRadius: size / 2))
            Circle().stroke(Theme.chromeGradient, lineWidth: 3)
            // zone arcs
            ForEach(Array(zones.enumerated()), id: \.offset) { i, z in
                let lo = i == 0 ? range.lowerBound : zones[i - 1].0
                let f0 = (lo - range.lowerBound) / (range.upperBound - range.lowerBound)
                let f1 = (z.0 - range.lowerBound) / (range.upperBound - range.lowerBound)
                Circle()
                    .trim(from: max(0, f0) * 0.75, to: min(1, f1) * 0.75)
                    .stroke(z.1.opacity(0.75), style: StrokeStyle(lineWidth: 6))
                    .rotationEffect(.degrees(135))
                    .padding(14)
            }
            ForEach(0..<41, id: \.self) { i in
                Capsule()
                    .fill(i % 5 == 0 ? Theme.gold : Color.white.opacity(0.3))
                    .frame(width: i % 5 == 0 ? 2 : 1, height: i % 5 == 0 ? 10 : 5)
                    .offset(y: -size / 2 + 26)
                    .rotationEffect(.degrees(-135 + Double(i) * 270 / 40))
            }
            // needle
            Capsule()
                .fill(Theme.goldGradient)
                .frame(width: 3, height: size * 0.36)
                .offset(y: -size * 0.18)
                .rotationEffect(.degrees(-135 + fraction * 270))
                .shadow(color: Theme.gold.opacity(0.6), radius: 4)
                .animation(.spring(response: 0.6, dampingFraction: 0.65), value: fraction)
            Circle().fill(Theme.chromeGradient).frame(width: 14, height: 14)
            VStack(spacing: 2) {
                Spacer()
                Text(String(format: "%.\(digits)f", value))
                    .font(.system(size: size * 0.16, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.goldLight)
                    .contentTransition(.numericText())
                Text(unit.isEmpty ? label : unit).font(.caption2).foregroundStyle(.secondary)
            }
            .padding(.bottom, size * 0.12)
        }
        .frame(width: size, height: size)
    }
}

/// Engraved section header
struct LuxHeader: View {
    let title: String
    var body: some View {
        HStack(spacing: 10) {
            Text(title).luxLabel()
            Rectangle().fill(Theme.hairline).frame(height: 0.8)
        }
    }
}

extension Binding where Value == Int {
    /// Lets an Int setting be driven by a knob or slider
    var asDouble: Binding<Double> {
        Binding<Double>(get: { Double(self.wrappedValue) }, set: { self.wrappedValue = Int($0.rounded()) })
    }
}
