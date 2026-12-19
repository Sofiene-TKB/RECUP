import SwiftUI

/// The "Nectar de table": what you eat and drink, against what you spend, for jump and speed
struct NutritionPage: View {
    @EnvironmentObject var engine: AnalysisEngine
    @EnvironmentObject var logs: LogStore
    @State private var showMeal = false
    @State private var days = 7

    private var todayKey: String { DayKey.key(Date()) }
    private var training: Bool { (engine.todayLoad?.effort ?? 0) > 35 }

    var body: some View {
        let d = Nutrition.day(todayKey, load: engine.todayLoad, logs: logs)
        let t = Nutrition.targets(trainingDay: training)
        ScrollView {
            VStack(spacing: 20) {
                LabHeader(kind: .nutrition).padding(.top, 4)
                energyCard(d)
                macrosCard(d, t)
                waterCard(d, t)
                HStack(spacing: 10) {
                    Button { showMeal = true } label: { Label("Ajouter un repas", systemImage: "fork.knife").frame(maxWidth: .infinity) }
                        .buttonStyle(GoldButtonStyle())
                }
                timingCard
                LuxHeader(title: "Paliers")
                PeriodKeys(days: $days)
                TierLadder(scale: Nutrition.proteinScale, value: proteinPerKg(days: days))
                TierLadder(scale: Nutrition.waterScale, value: waterPercent(days: days))
                LuxHeader(title: "Courbes")
                MetricLinkRow(id: "kcalIn", title: "Calories mangées", icon: "flame")
                MetricLinkRow(id: "protein", title: "Protéines", icon: "fish")
                MetricLinkRow(id: "water", title: "Eau", icon: "drop")
                MetricLinkRow(id: "weight", title: "Poids", icon: "scalemass")
            }
            .padding()
        }
        .themed(.nutrition)
        .navigationTitle("Nutrition")
        .sheet(isPresented: $showMeal) { NavigationStack { LogFormView(type: .food) } }
    }

    // MARK: cards

    private func energyCard(_ d: NutritionDay) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Bilan d'énergie du jour").luxLabel()
            HStack {
                StatPlate(title: "Mangé", value: "\(Int(d.kcalIn)) kcal")
                StatPlate(title: "Dépensé", value: "\(Int(d.kcalOut)) kcal")
            }
            let b = d.balance
            Text(d.meals == 0 ? "Aucun repas saisi aujourd'hui."
                 : (abs(b) < 250 ? "Équilibré : idéal pour progresser sans prendre de gras."
                    : (b > 0 ? String(format: "Surplus de %.0f kcal : utile pour prendre du muscle, à surveiller si tu veux rester léger pour sauter.", b)
                       : String(format: "Déficit de %.0f kcal : la récupération et la puissance en pâtissent si ça dure.", -b))))
                .font(.system(size: 13, weight: .light)).foregroundStyle(Theme.platinum)
            Text("Dépense = métabolisme de repos (depuis minuit) + activité mesurée par la ceinture.")
                .font(.system(size: 11, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.7))
        }
        .tintCard()
    }

    private func macrosCard(_ d: NutritionDay, _ t: (protein: Double, carbs: Double, fat: Double, water: Double)) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Macronutriments").luxLabel()
                Spacer()
                Text(training ? "Jour d'entraînement" : "Jour de repos").font(.system(size: 11, weight: .light))
                    .foregroundStyle(ThemeKind.nutrition.metal.glowLight)
            }
            NectarBar(title: "Protéines", value: d.protein, target: t.protein, unit: "g")
            NectarBar(title: "Glucides", value: d.carbs, target: t.carbs, unit: "g")
            NectarBar(title: "Lipides", value: d.fat, target: t.fat, unit: "g")
            Text(String(format: "Cibles pour %.0f kg : protéines 1,8 g/kg, glucides %@ g/kg, lipides 1 g/kg.", Prefs.massKg, training ? "6" : "4"))
                .font(.system(size: 11, weight: .light)).foregroundStyle(Theme.chrome.opacity(0.7))
        }
        .tintCard()
    }

    private func waterCard(_ d: NutritionDay, _ t: (protein: Double, carbs: Double, fat: Double, water: Double)) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Hydratation").luxLabel()
            NectarBar(title: "Eau", value: d.water, target: t.water, unit: "ml")
            HStack(spacing: 10) {
                ForEach([250.0, 330.0, 500.0], id: \.self) { ml in
                    Button {
                        logs.add(LogEntry(type: .water, date: Date(), values: ["ml": ml]))
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    } label: {
                        Text("+\(Int(ml)) ml").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(ChromeButtonStyle())
                }
            }
        }
        .tintCard()
    }

    /// What to eat around today's training (food first, nothing exotic)
    private var timingCard: some View {
        let sessions = SessionStore.shared.sessions(onDay: todayKey)
        let workouts = (engine.todayLoad?.workouts ?? [])
        var lastEnd: Date?
        if let s = sessions.first { lastEnd = s.end }
        if let w = workouts.last {
            let e = Date(timeIntervalSince1970: w.end)
            if lastEnd == nil || e > lastEnd! { lastEnd = e }
        }
        let protMeal = Int((0.4 * Prefs.massKg).rounded())
        return VStack(alignment: .leading, spacing: 8) {
            Text("Autour de l'entraînement").luxLabel()
            if let end = lastEnd {
                Text("Séance terminée à \(Fmt.time(end)) : dans les 2 heures, un repas avec environ \(protMeal) g de protéines et des glucides (riz, pâtes, pommes de terre, fruits) pour recharger les jambes.")
            } else {
                Text("Avant une séance de saut ou de sprint (2 à 3 h avant) : un repas riche en glucides, pauvre en gras et en fibres pour ne pas être lourd.")
            }
            Text("Répartis les protéines sur 3 à 5 repas d'environ \(protMeal) g : c'est ce qui construit le mieux la force des jambes.")
            Text("La veille d'un gros test : dîner riche en glucides, et bien dormir compte plus que tout complément.")
        }
        .font(.system(size: 13, weight: .light))
        .foregroundStyle(Theme.platinum)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tintCard()
    }

    // MARK: averages for the tiers

    private func proteinPerKg(days n: Int) -> Double? {
        var total = 0.0, count = 0
        for i in 0..<n {
            guard let day = Calendar.current.date(byAdding: .day, value: -i, to: Date()) else { continue }
            let key = DayKey.key(day)
            let nd = Nutrition.day(key, load: engine.load(key), logs: logs)
            if nd.meals > 0 { total += nd.protein; count += 1 }
        }
        return count == 0 ? nil : total / Double(count) / max(Prefs.massKg, 1)
    }

    private func waterPercent(days n: Int) -> Double? {
        var total = 0.0, count = 0
        for i in 0..<n {
            guard let day = Calendar.current.date(byAdding: .day, value: -i, to: Date()) else { continue }
            let nd = Nutrition.day(DayKey.key(day), load: nil, logs: logs)
            if nd.water > 0 { total += nd.water; count += 1 }
        }
        return count == 0 ? nil : total / Double(count) / max(Prefs.waterGoal, 1) * 100
    }
}

/// A horizontal glass tube filling with the nectar up to the target
struct NectarBar: View {
    let title: String
    let value: Double
    let target: Double
    let unit: String
    @Environment(\.luxMetal) private var metal

    var body: some View {
        let f: Double = min(1, value / max(target, 1))
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.system(size: 13, weight: .light)).foregroundStyle(Theme.platinum)
                Spacer()
                Text("\(Int(value.rounded())) / \(Int(target.rounded())) \(unit)").font(.system(size: 12, weight: .light).monospacedDigit())
                    .foregroundStyle(f >= 1 ? metal.glowLight : Theme.chrome)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    RecessedWell(shape: Capsule())
                    Capsule().fill(f >= 1 ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(metal.glowGradient))
                        .frame(width: max(4, g.size.width * CGFloat(f)))
                        .shadow(color: metal.glow.opacity(0.5), radius: 4)
                        .padding(2)
                }
            }
            .frame(height: 12)
            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: f)
        }
    }
}
