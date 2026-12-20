import SwiftUI

/// A ladder of seven tiers, from "Faible" on the left to "Élite" on the right.
/// The tiers you have reached light up; slide your finger along it to choose your goal tier
/// (a click at each tier); it is kept when you lift your finger.
struct TierLadderOld: View {
    let scale: TierScale
    let value: Double?
    @ObservedObject private var goals = TierGoals.shared
    @Environment(\.luxMetal) private var metal
    @State private var dragTier: Int?
    @State private var showNote = false

    var body: some View {
        let cur: Int? = value.map { scale.tier(of: $0) }
        let goal: Int? = dragTier ?? goals.goal(scale.id)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(scale.title).luxLabel()
                Spacer()
                Text(value.map { "\(scale.fmt($0)) \(scale.unit)" } ?? "—")
                    .font(Theme.numerals(20, .light)).foregroundStyle(Theme.platinum)
            }
            GeometryReader { g in
                let w: CGFloat = g.size.width
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { pos in
                        segment(tier: 6 - pos, current: cur, goal: goal)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            let pos = min(6, max(0, Int(v.location.x / max(w / 7, 1))))
                            let t = 6 - pos
                            if dragTier != t { dragTier = t }
                        }
                        .onEnded { _ in
                            if let d = dragTier { goals.set(scale.id, d) }
                            dragTier = nil
                        }
                )
            }
            .frame(height: 26)
            HStack {
                Text("Faible").font(.system(size: 9, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.6))
                Spacer()
                if let g = goal {
                    Text("Objectif : \(TierScale.names[g]) (\(scale.limitText(g)) \(scale.unit))")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(metal.glowLight)
                }
                Spacer()
                Text("Élite").font(.system(size: 9, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.6))
            }
            Text(status(cur: cur, goal: goals.goal(scale.id)))
                .font(.system(size: 13, weight: .light))
                .foregroundStyle(cur == 0 ? metal.glowLight : Theme.platinum)
                .fixedSize(horizontal: false, vertical: true)
            Button { withAnimation(.easeOut(duration: 0.2)) { showNote.toggle() } } label: {
                Text(showNote ? scale.note : "Repères des paliers")
                    .font(.system(size: 11, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.75))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(.plain)
        }
        .tintCard()
        .sensoryFeedback(.selection, trigger: dragTier)
    }

    private func segment(tier t: Int, current: Int?, goal: Int?) -> some View {
        let reached = current.map { t >= $0 } ?? false
        let isCurrent = current == t
        let isGoal = goal == t
        return ZStack {
            if reached {
                Capsule().fill(metal.glowGradient)
                    .opacity(0.35 + 0.65 * Double(6 - t) / 6)
            } else {
                RecessedWell(shape: Capsule())
            }
            if isGoal {
                Capsule().stroke(metal.glowLight, lineWidth: 1.6)
                    .shadow(color: metal.glow, radius: 4)
            }
            if isCurrent {
                Circle().fill(Color.white).frame(width: 5, height: 5).shadow(color: metal.glow, radius: 3)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: isGoal)
    }

    private func status(cur: Int?, goal: Int?) -> String {
        guard let v = value, let c = cur else { return "Pas encore de mesure sur cette période." }
        var text = "Palier actuel : \(TierScale.names[c]) (\(scale.limitText(c)) \(scale.unit))."
        if c == 0 {
            return text + " Maxé : tu es au palier Élite."
        }
        guard let g = goal else {
            return text + " Fais glisser ton doigt sur l'échelle pour fixer ton objectif."
        }
        if c <= g {
            text += " Objectif atteint."
            if g > 0, let gap = scale.gap(v, to: g - 1) {
                text += " Prochain palier (\(TierScale.names[g - 1])) : encore \(scale.fmt(gap)) \(scale.unit)."
            }
            return text
        }
        if let gap = scale.gap(v, to: g) {
            let verb = scale.lowerIsBetter ? "à baisser" : "à gagner"
            text += " Pour \(TierScale.names[g]) : encore \(scale.fmt(gap)) \(scale.unit) \(verb)."
        }
        return text
    }
}

/// Heart-rate recovery after effort, with its goal ladder and how to improve it
struct RecoveryGoalCard: View {
    @EnvironmentObject var engine: AnalysisEngine

    var body: some View {
        let r = Recovery.hrr1(loads: engine.loads)
        VStack(spacing: 10) {
            TierLadder(scale: .hrr, value: r?.median)
            VStack(alignment: .leading, spacing: 6) {
                if let r = r {
                    Text("Médiane de tes \(r.count) dernières séances (30 jours)\(r.last.map { String(format: " · dernière : %.0f bpm", $0) } ?? "").")
                } else {
                    Text("Mesurée automatiquement à la fin de chaque séance détectée, si tu gardes la ceinture et que tu t'arrêtes.")
                }
                Text("Pour progresser : arrête-toi vraiment après l'effort (debout ou assis, respiration lente par le nez). Le travail d'endurance en zone 2 et un bon sommeil font monter ce chiffre en quelques semaines.")
            }
            .font(.system(size: 12, weight: .light))
            .foregroundStyle(Theme.chrome.opacity(0.85))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
    }
}

/// Heart-rate averages by situation, with their goal ladder
struct HeartAveragesSection: View {
    @ObservedObject private var store = BreathStore.shared
    @State private var days = 30
    @State private var situation: BreathSituation = .rest

    var body: some View {
        VStack(spacing: 12) {
            LuxHeader(title: "Tes moyennes cardiaques")
            PeriodKeys(days: $days)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(BreathSituation.allCases) { s in
                    Button { withAnimation(.spring(response: 0.35)) { situation = s } } label: {
                        StatPlate(title: s.title, value: store.heartAverage(s, days: days).map { "\(Int($0.rounded())) bpm" } ?? "—",
                                  selected: situation == s)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .sensoryFeedback(.selection, trigger: situation)
            TierLadder(scale: .heart(situation), value: store.heartAverage(situation, days: days))
                .id(situation)
        }
    }
}


/// Every ladder of the app now uses the bands of light, with the advised goal and the "how to reach it" page
struct TierLadder: View {
    let scale: TierScale
    let value: Double?
    var body: some View {
        let tint = IrisThemes.theme(GoalGuides.theme(scale.id)).pal[1]
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(scale.title).font(.system(size: 15, design: .serif)).foregroundStyle(.white)
                Spacer()
                Text(value.map { "\(scale.fmt($0)) \(scale.unit)" } ?? "—").font(.system(size: 18, weight: .light)).foregroundStyle(.white)
            }
            TierSpine(scale: scale, value: value, tint: tint)
        }
        .worldCard(tint)
    }
}
