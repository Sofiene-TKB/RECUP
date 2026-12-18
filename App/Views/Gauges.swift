import SwiftUI
import UIKit

/// What a gauge level asks of you
struct GaugeCondition: Equatable {
    var headline: String
    var lines: [String] = []
    var reached = false
}

/// A column of light in a glass tube.
/// Press and slide the engraved ring up or down: it follows your finger at once, but the light
/// takes its time to climb (or sink) to it, a tick under the finger every 2 %, a firmer one every 10 %.
/// What the level asks of you is written beside it and changes as the light moves.
struct TargetGauge: View {
    @Environment(\.luxMetal) private var metal
    let title: String
    let unit: String
    let range: ClosedRange<Double>
    var current: Double?                       // where you are now (engraved mark)
    @Binding var target: Double
    var format: (Double) -> String = { String(Int($0.rounded())) }
    var condition: (Double) -> GaugeCondition
    var height: CGFloat = 320
    /// fraction of the full range the light covers per second
    var climbRate: Double = 0.28

    @State private var fill: Double = 0         // 0…1, the light
    @State private var aim: Double = 0          // 0…1, the ring
    @State private var holding = false
    @State private var mover: Task<Void, Never>?
    @State private var lastTick = 0
    @State private var cond = GaugeCondition(headline: "")

    private var span: Double { max(range.upperBound - range.lowerBound, 0.0001) }
    private func frac(_ v: Double) -> Double { min(1, max(0, (v - range.lowerBound) / span)) }
    private func value(_ f: Double) -> Double { range.lowerBound + f * span }

    var body: some View {
        HStack(alignment: .center, spacing: 22) {
            tube
            readout
        }
        .onAppear {
            aim = frac(target)
            fill = frac(current ?? range.lowerBound)
            cond = condition(value(fill))
            move()
        }
        .onDisappear { mover?.cancel() }
    }

    // MARK: tube

    private var tube: some View {
        let w: CGFloat = 58
        return ZStack(alignment: .bottom) {
            // milled glass tube
            RecessedWell(shape: Capsule())
            // engraved scale (one drawing)
            Canvas { ctx, sz in
                let top: CGFloat = 18, bottom: CGFloat = sz.height - 18
                for i in 0...20 {
                    let y: CGFloat = top + (bottom - top) * CGFloat(i) / 20
                    let major = i % 5 == 0
                    let len: CGFloat = major ? 10 : 5
                    let col = Theme.silver.opacity(major ? 0.45 : 0.18)
                    ctx.fill(Path(CGRect(x: 7, y: y, width: len, height: 0.6)), with: .color(col))
                    ctx.fill(Path(CGRect(x: sz.width - 7 - len, y: y, width: len, height: 0.6)), with: .color(col))
                }
            }
            // the light
            GeometryReader { g in
                let inner = g.size.height - 12
                let hgt = max(0, inner * CGFloat(fill))
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    ZStack(alignment: .top) {
                        Capsule()
                            .fill(LinearGradient(colors: [metal.glowLight.opacity(0.95), metal.glow.opacity(0.75), metal.glowDeep.opacity(0.55)],
                                                 startPoint: .top, endPoint: .bottom))
                        // meniscus: a brighter rim that breathes while it moves
                        Capsule().fill(Color.white.opacity(holding ? 0.85 : 0.6))
                            .frame(height: 2).padding(.horizontal, 6).padding(.top, 3)
                            .blur(radius: holding ? 1.5 : 0.8)
                    }
                    .frame(height: max(hgt, 0))
                    .shadow(color: metal.glow.opacity(0.55), radius: holding ? 16 : 9)
                }
                .padding(6)
            }
            // "now" mark
            if let c = current {
                GeometryReader { g in
                    let y = (g.size.height - 12) * CGFloat(1 - frac(c)) + 6
                    HStack(spacing: 4) {
                        Rectangle().fill(Theme.platinum).frame(width: w + 10, height: 1)
                    }
                    .position(x: w / 2, y: y)
                    .opacity(0.6)
                }
            }
            // the ring you hold
            GeometryReader { g in
                let y = (g.size.height - 12) * CGFloat(1 - aim) + 6
                ZStack {
                    Capsule()
                        .stroke(LinearGradient(colors: [.white, Theme.silver, Theme.chromeDark], startPoint: .top, endPoint: .bottom), lineWidth: 3)
                        .frame(width: w + 14, height: 16)
                    Capsule().stroke(metal.glowLight.opacity(holding ? 0.9 : 0), lineWidth: 1)
                        .frame(width: w + 20, height: 22)
                        .blur(radius: 2)
                }
                .shadow(color: .black.opacity(0.7), radius: 4, y: 3)
                .scaleEffect(holding ? 1.08 : 1)
                .position(x: w / 2, y: y)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: holding)
            }
        }
        .frame(width: w, height: height)
        .contentShape(Rectangle().inset(by: -24))
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { g in
                    if !holding {
                        holding = true
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    }
                    let inner = height - 12
                    aim = min(1, max(0, 1 - Double((g.location.y - 6) / inner)))
                    move()
                }
                .onEnded { _ in
                    holding = false
                    target = value(aim)
                }
        )
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue("\(format(value(aim))) \(unit)")
        .accessibilityAdjustableAction { dir in
            aim = min(1, max(0, aim + (dir == .increment ? 0.05 : -0.05)))
            target = value(aim)
            move()
        }
    }

    // MARK: readout

    private var readout: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).luxLabel()
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(format(value(fill)))
                    .font(Theme.numerals(56))
                    .foregroundStyle(Theme.platinum)
                    .contentTransition(.numericText())
                Text(unit).font(.system(size: 14, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.7))
            }
            if abs(aim - fill) > 0.005 {
                Text("vers \(format(value(aim)))")
                    .font(.system(size: 12, weight: .regular)).foregroundStyle(metal.glow)
                    .transition(.opacity)
            }
            Rectangle().fill(LinearGradient(colors: [Theme.silver.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing))
                .frame(height: 0.5)
            Text(cond.headline)
                .font(.system(size: 17, weight: .light))
                .foregroundStyle(cond.reached ? metal.glowLight : Theme.platinum)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
            ForEach(Array(cond.lines.enumerated()), id: \.offset) { _, l in
                HStack(alignment: .top, spacing: 8) {
                    Circle().fill(metal.glow.opacity(0.8)).frame(width: 3, height: 3).padding(.top, 7)
                    Text(l).font(.system(size: 13, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height)
        .animation(.easeInOut(duration: 0.25), value: cond)
    }

    // MARK: motion of the light

    private func move() {
        guard mover == nil else { return }
        mover = Task { @MainActor in
            let light = UIImpactFeedbackGenerator(style: .light)
            let firm = UIImpactFeedbackGenerator(style: .rigid)
            light.prepare(); firm.prepare()
            var last = Date()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 8_333_333)          // 120 Hz
                let now = Date()
                let dt = now.timeIntervalSince(last)
                last = now
                let gap = aim - fill
                if abs(gap) < 0.0015 {
                    fill = aim
                    cond = condition(value(fill))
                    firm.impactOccurred(intensity: 0.6)
                    break
                }
                // constant climb, slowing softly over the last few percent
                let ease: Double = min(1, 0.25 + abs(gap) * 6)
                let speed: Double = climbRate * ease
                let stepSize: Double = min(abs(gap), speed * dt)
                fill += gap > 0 ? stepSize : -stepSize
                let tick = Int((fill * 50).rounded(.down))
                if tick != lastTick {
                    if tick % 5 == 0 { firm.impactOccurred(intensity: 0.75) } else { light.impactOccurred(intensity: 0.45) }
                    lastTick = tick
                    cond = condition(value(fill))
                }
            }
            mover = nil
        }
    }
}

/// Press and hold: a champagne ring closes around a machined button, the vibration grows,
/// and the action happens only when the ring is complete. Letting go early cancels.
struct HoldToConfirm: View {
    @Environment(\.luxMetal) private var metal
    let label: String
    var icon: String = "checkmark"
    var duration: Double = 1.1
    let action: () -> Void

    @State private var progress: Double = 0
    @State private var task: Task<Void, Never>?
    @State private var done = false

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RecessedWell(shape: Circle()).frame(width: 92, height: 92)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(metal.glowGradient, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .shadow(color: metal.glow.opacity(0.8), radius: 4)
                    .rotationEffect(.degrees(-90))
                    .frame(width: 84, height: 84)
                MachinedDisc(lightAngle: progress * 90)
                    .frame(width: 66, height: 66)
                    .overlay(Circle().stroke(LinearGradient(colors: [.white, Theme.chromeDark], startPoint: .top, endPoint: .bottom), lineWidth: 0.7))
                    .shadow(color: .black.opacity(0.6), radius: progress > 0 ? 2 : 7, y: progress > 0 ? 1 : 5)
                    .scaleEffect(progress > 0 ? 0.95 : 1)
                Image(systemName: done ? "checkmark" : icon)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(metal.ink)
                    .contentTransition(.symbolEffect(.replace))
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if task == nil && !done { begin() } }
                    .onEnded { _ in cancel() }
            )
            Text(done ? "C'est fait" : label).luxLabel()
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: progress > 0)
    }

    private func begin() {
        task = Task { @MainActor in
            let start = Date()
            var lastBuzz = 0.0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 8_333_333)
                progress = min(1, Date().timeIntervalSince(start) / duration)
                // vibration grows with the ring
                if progress - lastBuzz > 0.08 {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.3 + 0.7 * progress)
                    lastBuzz = progress
                }
                if progress >= 1 {
                    done = true
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    action()
                    try? await Task.sleep(nanoseconds: 1_400_000_000)
                    done = false
                    withAnimation(.easeOut(duration: 0.4)) { progress = 0 }
                    break
                }
            }
            task = nil
        }
    }

    private func cancel() {
        guard !done else { return }
        task?.cancel()
        task = nil
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { progress = 0 }
    }
}
