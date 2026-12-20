import SwiftUI

private func gmix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }
private func gcol(_ v: SIMD3<Double>, _ a: Double = 1) -> Color { Color(red: v.x / 255, green: v.y / 255, blue: v.z / 255).opacity(a) }
private let gWhite = SIMD3<Double>(255, 255, 255)

// MARK: - How to reach each goal

enum GoalGuides {
    static func theme(_ id: String) -> ThemeKind {
        if id.hasPrefix("resp") { return .breath }
        if id.hasPrefix("hr") { return .heart }
        if id.hasPrefix("nutri") { return .nutrition }
        if id.hasPrefix("sleep") { return .sleep }
        if id.hasPrefix("nerves") { return .recovery }
        return .performance
    }

    static func steps(_ id: String) -> [(String, String)] {
        switch id {
        case "resp.rest", "resp.all":
            return [("Respiration lente chaque jour", "5 à 10 minutes par jour à 6 respirations par minute (4 s d'inspiration, 6 s d'expiration). En quelques semaines, ton rythme de repos descend tout seul."),
                    ("Respire par le nez", "Le nez freine l'air et pousse le diaphragme à travailler. Garde la bouche fermée au repos et pendant les efforts légers."),
                    ("Endurance douce", "2 à 3 séances par semaine en zone 2 (tu peux parler en phrases complètes). Le cœur et les poumons deviennent plus efficaces."),
                    ("Mesure dans les mêmes conditions", "Assis, au calme, à la même heure : sinon la comparaison ne veut rien dire.")]
        case "resp.night":
            return [("Chambre fraîche et sombre", "Entre 16 et 19 °C : la respiration nocturne ralentit quand le corps refroidit."),
                    ("Pas d'alcool ni de repas lourd le soir", "Les deux accélèrent la respiration et le cœur pendant la première moitié de la nuit."),
                    ("Respiration lente avant de dormir", "5 minutes à 6 par minute dans le lit calment le système nerveux pour la nuit."),
                    ("Surveille les hausses soudaines", "Une respiration nocturne qui monte d'un coup annonce souvent fatigue ou maladie : allège l'entraînement.")]
        case "resp.activity":
            return [("Zone 2 régulière", "Plus de volume à faible intensité = tu respires moins vite pour le même effort."),
                    ("Travail respiratoire", "Expire longuement pendant la récupération entre les sprints, au lieu de haleter."),
                    ("Mobilité du thorax", "Ouvertures de la cage thoracique et du dos : chaque respiration prend plus d'air.")]
        case "hr.rest", "hr.night", "hr.all":
            return [("Volume d'endurance", "3 à 4 séances de 30 à 60 min en zone 2 par semaine : c'est ce qui fait le plus baisser le cœur au repos, en 6 à 12 semaines."),
                    ("Sommeil régulier", "Couche-toi et lève-toi aux mêmes heures, 8 h par nuit. Une nuit courte fait monter le cœur de plusieurs battements."),
                    ("Hydratation", "Un manque d'eau fait monter le pouls : vise ton objectif d'eau chaque jour."),
                    ("Moins d'alcool et de caféine le soir", "Les deux gardent le cœur haut toute la nuit."),
                    ("Respiration lente", "Elle active le nerf vague, le frein naturel du cœur.")]
        case "hr.activity":
            return [("Zone 2", "Le cœur devient plus gros et plus efficace : il bat moins vite pour le même effort."),
                    ("Intervalles une fois par semaine", "Par exemple 4 × 4 min intenses, 3 min de récupération : ça améliore le volume pompé à chaque battement."),
                    ("Compare des séances semblables", "La fréquence en activité dépend beaucoup de l'intensité : regarde son évolution sur le même type de séance.")]
        case "hrr":
            return [("Intervalles", "Les séances fractionnées entraînent justement la descente rapide du cœur après l'effort."),
                    ("Récupère activement mais calmement", "Après un effort, marche et expire longuement : la descente est plus rapide."),
                    ("Sois reposé", "Une mauvaise nuit ou un stress élevé ralentit la récupération cardiaque ; c'est aussi un bon signal de fatigue.")]
        case "nutri.protein":
            return [("Répartis sur 3 à 5 prises", "20 à 40 g par repas : œufs, viande, poisson, laitages, légumineuses."),
                    ("Une prise après l'entraînement", "Dans les 2 h qui suivent une séance de force ou de sauts."),
                    ("Une prise avant de dormir", "Un laitage ou du fromage blanc nourrit les muscles pendant la nuit."),
                    ("Scanne tes repas", "Le scan te dit tout de suite combien il te manque pour la journée.")]
        case "nutri.water":
            return [("Un grand verre au réveil", "Tu te réveilles toujours un peu déshydraté."),
                    ("Une gourde visible", "Bois par petites gorgées toute la journée, sans attendre la soif."),
                    ("Avant, pendant, après l'effort", "500 ml dans les 2 h avant, puis environ 150 à 250 ml toutes les 15 à 20 min pendant l'effort."),
                    ("Regarde ta couleur d'urine", "Jaune pâle : bien hydraté. Foncé : bois plus.")]
        case "sleep.duration", "sleep.score":
            return [("Heure de coucher fixe", "Même heure chaque soir, week-end compris, à 30 min près. Le corps apprend à s'endormir vite."),
                    ("Écrans coupés 45 min avant", "La lumière et les notifications retardent l'endormissement. Lumière tamisée le soir."),
                    ("Lumière du jour le matin", "10 minutes dehors au réveil recalent ton horloge pour t'endormir plus tôt le soir."),
                    ("Caféine avant 14 h", "Elle reste active 6 à 8 h dans le corps."),
                    ("Sieste courte si besoin", "20 minutes avant 16 h, jamais plus tard.")]
        case "nerves.hrv":
            return [("Endurance douce, beaucoup", "3 à 5 séances par semaine de 30 à 60 min en zone 2 : c'est ce qui fait le plus monter la VFC, en 6 à 12 semaines. Les sportifs d'endurance ont les VFC les plus hautes."),
                    ("Dose l'intensité", "Garde les séances très dures à 1 ou 2 par semaine, et allège quand ta VFC du matin passe sous ta normale : on progresse quand on récupère."),
                    ("Sommeil long et régulier", "8 h, mêmes horaires chaque jour. Une nuit courte fait chuter la VFC dès le lendemain."),
                    ("Zéro alcool le soir", "Même un ou deux verres écrasent la VFC de la nuit, souvent de 20 % ou plus."),
                    ("Respiration lente quotidienne", "10 minutes par jour à 6 respirations par minute entraînent le nerf vague comme un muscle."),
                    ("Hydratation et poids de forme", "La déshydratation et l'excès de graisse abdominale baissent la VFC.")]
        case "nerves.ratio":
            return [("Respiration lente, deux fois par jour", "5 minutes à 6 respirations par minute (4 s / 6 s), par exemple au réveil et en fin d'après-midi. C'est l'outil le plus direct pour activer le nerf vague."),
                    ("Des pauses vraiment calmes", "Toutes les 90 minutes, 2 minutes sans écran, épaules relâchées, expiration longue. Les heures de tension se coupent en morceaux."),
                    ("Nuit complète", "La nuit est le grand moment parasympathique : 8 h, chambre fraîche, pas d'alcool."),
                    ("Endurance douce", "La zone 2 régulière augmente le tonus vagal au repos en quelques semaines."),
                    ("Froid sur le visage", "Un visage plongé 30 s dans l'eau froide déclenche le réflexe de plongée et fait basculer en parasympathique (à éviter en cas de souci cardiaque)."),
                    ("Limite les excitants", "Caféine après 14 h, nicotine et stress chronique gardent le sympathique allumé.")]
        default:
            return [("Régularité", "Les progrès viennent de petites actions répétées chaque jour plutôt que d'un gros effort ponctuel."),
                    ("Mesure souvent", "Plus il y a de mesures, plus l'app te situe précisément."),
                    ("Récupère", "Le corps progresse pendant le repos : dors, mange et bois bien.")]
        }
    }
}

// MARK: - Programs made by the AI, pinned where you want

struct ProgramWeek: Codable, Hashable {
    var week: Int
    var focus: String
    var actions: [String]
}

struct Program: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var summary: String
    var scaleId: String
    var created = Date()
    var weeks: [ProgramWeek]
    var onHome = false
    var done: [String] = []

    var currentWeek: Int { min(max(weeks.count, 1), Int(Date().timeIntervalSince(created) / (7 * 86400)) + 1) }
    var progress: Double {
        let total = weeks.reduce(0) { $0 + $1.actions.count }
        return total == 0 ? 0 : Double(done.count) / Double(total)
    }
    var nextAction: String? {
        let w = weeks.first { $0.week == currentWeek } ?? weeks.first
        guard let w else { return nil }
        return w.actions.enumerated().first { !done.contains("\(w.week)-\($0.offset)") }?.element ?? w.actions.first
    }
}

final class ProgramStore: ObservableObject {
    static let shared = ProgramStore()
    @Published private(set) var programs: [Program] = []
    private let key = "programmes"

    private init() {
        if let d = UserDefaults.standard.data(forKey: key), let p = try? JSONDecoder().decode([Program].self, from: d) { programs = p }
    }

    private func save() { if let d = try? JSONEncoder().encode(programs) { UserDefaults.standard.set(d, forKey: key) } }

    func add(_ p: Program) { programs.removeAll { $0.id == p.id }; programs.insert(p, at: 0); save() }
    func remove(_ p: Program) { programs.removeAll { $0.id == p.id }; save() }
    func update(_ p: Program) { if let i = programs.firstIndex(where: { $0.id == p.id }) { programs[i] = p; save() } }
    var home: [Program] { programs.filter { $0.onHome } }
    func program(_ id: UUID) -> Program? { programs.first { $0.id == id } }

    func toggle(_ p: Program, week: Int, action: Int) {
        guard var q = program(p.id) else { return }
        let k = "\(week)-\(action)"
        if q.done.contains(k) { q.done.removeAll { $0 == k } } else { q.done.append(k) }
        update(q)
    }

    /// Asks the AI for a week-by-week program to reach the goal
    static func generate(scale: TierScale, value: Double?, goal: Int, weeks: Int) async throws -> Program {
        let current = value.map { "\(scale.fmt($0)) \(scale.unit) (palier \(TierScale.names[scale.tier(of: $0)]))" } ?? "pas encore mesuré"
        let guide = GoalGuides.steps(scale.id).map { "\($0.0) : \($0.1)" }.joined(separator: "\n")
        let prompt = """
        Mesure : \(scale.title). Valeur actuelle : \(current). Objectif : palier \(TierScale.names[goal]) (\(scale.limitText(goal)) \(scale.unit)).
        Personne sportive (sauts, sprint), \(Int(Prefs.massKg)) kg. Repères : \(scale.note)
        Pistes connues :
        \(guide)
        Écris un programme concret de \(weeks) semaines pour atteindre cet objectif, progressif, avec 3 à 5 actions précises et mesurables par semaine (durées, fréquences, quantités).
        Réponds uniquement avec ce JSON :
        {"titre":"titre court","resume":"une phrase","semaines":[{"semaine":1,"focus":"thème de la semaine","actions":["...","..."]}]}
        """
        let c = try await GeminiClient.shared.generateFast(system: "Tu es un préparateur physique et coach santé précis. Tu réponds en JSON strict, en français.",
                                                           contents: [["role": "user", "parts": [["text": prompt]]]])
        let obj = try MealParse.json(GeminiClient.text(of: c))
        let ws = (obj["semaines"] as? [[String: Any]] ?? []).enumerated().map { i, w in
            ProgramWeek(week: (w["semaine"] as? Int) ?? i + 1, focus: (w["focus"] as? String) ?? "", actions: (w["actions"] as? [String]) ?? [])
        }
        guard !ws.isEmpty else { throw GeminiError.empty }
        return Program(title: (obj["titre"] as? String) ?? scale.title, summary: (obj["resume"] as? String) ?? "", scaleId: scale.id, weeks: ws)
    }
}

enum MealParse {
    static func json(_ text: String) throws -> [String: Any] {
        let clean = text.replacingOccurrences(of: "```json", with: "").replacingOccurrences(of: "```", with: "")
        guard let a = clean.firstIndex(of: "{"), let b = clean.lastIndex(of: "}"),
              let obj = try? JSONSerialization.jsonObject(with: Data(clean[a...b].utf8)) as? [String: Any] else { throw GeminiError.empty }
        return obj
    }
}

// MARK: - The page behind "Comment l'atteindre"

struct GoalGuideView: View {
    let scale: TierScale
    let value: Double?
    let tint: SIMD3<Double>
    @ObservedObject private var goals = TierGoals.shared
    @ObservedObject private var store = ProgramStore.shared
    @State private var weeks = 4
    @State private var working = false
    @State private var error: String?
    @State private var made: Program?

    var body: some View {
        let th = IrisThemes.theme(GoalGuides.theme(scale.id))
        let goal = goals.goal(scale.id) ?? scale.recommended(for: value) ?? 2
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    Text(scale.title).font(.system(size: 22, weight: .light, design: .serif)).foregroundStyle(.white).multilineTextAlignment(.center)
                    HStack(spacing: 18) {
                        stat("Toi", value.map { scale.fmt($0) } ?? "—", value.map { TierScale.names[scale.tier(of: $0)] } ?? "")
                        Image(systemName: "arrow.right").foregroundStyle(.white.opacity(0.5))
                        stat("Objectif", scale.limitText(goal), TierScale.names[goal])
                    }
                    Text(scale.implication(value: value, tier: goal)).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                }
                .padding(.top, 8)
                WorldTitle(text: "Comment y arriver", tint: tint)
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(GoalGuides.steps(scale.id).enumerated()), id: \.offset) { i, st in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(i + 1)").font(.system(size: 15, weight: .light, design: .serif)).foregroundStyle(.white)
                                .frame(width: 28, height: 28).background(Circle().fill(gcol(tint, 0.35))).overlay(Circle().strokeBorder(gcol(gmix(tint, gWhite, 0.4), 0.6)))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(st.0).font(.system(size: 15, design: .serif)).foregroundStyle(.white)
                                Text(st.1).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    Text(scale.note).font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
                }
                .worldCard(tint)
                WorldTitle(text: "Ton programme sur mesure", tint: tint)
                VStack(spacing: 14) {
                    WorldPills(items: [2, 4, 8, 12].map { ($0, "\($0) sem.") }, selection: $weeks, tint: tint)
                    Button { make(goal) } label: {
                        HStack {
                            if working { ProgressView().tint(.white) } else { Image(systemName: "sparkles") }
                            Text(working ? "Création…" : "Créer mon programme avec l'IA").font(.system(size: 15, weight: .medium))
                        }
                        .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(Capsule().fill(LinearGradient(colors: [gcol(tint), gcol(gmix(tint, th.pal[3], 0.6))], startPoint: .leading, endPoint: .trailing)))
                        .shadow(color: gcol(tint, 0.6), radius: 12)
                    }
                    .disabled(working)
                    if let e = error { Text(e).font(.system(size: 12, weight: .light)).foregroundStyle(Color(red: 1, green: 0.7, blue: 0.5)) }
                }
                .worldCard(tint)
                if let p = made {
                    ProgramBody(program: p, tint: tint, preview: true)
                    HStack(spacing: 10) {
                        pinButton("Épingler sur l'accueil", "house") { var q = p; q.onHome = true; store.add(q); made = nil }
                        pinButton("Dans mes programmes", "pin") { store.add(p); made = nil }
                    }
                }
                let mine = store.programs.filter { $0.scaleId == scale.id }
                if !mine.isEmpty {
                    WorldTitle(text: "Tes programmes épinglés", tint: tint)
                    ForEach(mine) { p in
                        NavigationLink { ProgramDetailView(id: p.id) } label: { ProgramRow(program: p, tint: tint) }.buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 40)
        }
        .background { DepthBackdrop(theme: th, focus: 120) }
        .navigationTitle("Objectif")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .task { await GeminiClient.shared.warmUp() }
    }

    private func stat(_ t: String, _ v: String, _ sub: String) -> some View {
        VStack(spacing: 2) {
            Text(t).font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
            Text(v).font(.system(size: 26, weight: .thin, design: .serif)).foregroundStyle(.white)
            Text(sub).font(.system(size: 11)).foregroundStyle(gcol(gmix(tint, gWhite, 0.5)))
        }
    }

    private func pinButton(_ t: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 16))
                Text(t).font(.system(size: 12, weight: .medium)).multilineTextAlignment(.center)
            }
            .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 16).fill(.white.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(gcol(gmix(tint, gWhite, 0.4), 0.5)))
        }
        .buttonStyle(PressableStyle())
        .sensoryFeedback(.success, trigger: store.programs.count)
    }

    private func make(_ goal: Int) {
        working = true; error = nil
        Task {
            do {
                let p = try await ProgramStore.generate(scale: scale, value: value, goal: goal, weeks: weeks)
                await MainActor.run { made = p; working = false }
            } catch {
                await MainActor.run { self.error = error.localizedDescription; working = false }
            }
        }
    }
}

struct ProgramRow: View {
    let program: Program
    let tint: SIMD3<Double>
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(.white.opacity(0.12), lineWidth: 3)
                Circle().trim(from: 0, to: program.progress).stroke(gcol(gmix(tint, gWhite, 0.3)), style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(Int(program.progress * 100))").font(.system(size: 11, weight: .light)).foregroundStyle(.white)
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(program.title).font(.system(size: 15, design: .serif)).foregroundStyle(.white)
                Text("Semaine \(program.currentWeek) sur \(program.weeks.count)" + (program.onHome ? " · sur l'accueil" : ""))
                    .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
        }
        .worldCard(tint)
    }
}

struct ProgramBody: View {
    let program: Program
    let tint: SIMD3<Double>
    var preview = false
    @ObservedObject private var store = ProgramStore.shared

    var body: some View {
        let live = store.program(program.id) ?? program
        VStack(alignment: .leading, spacing: 14) {
            Text(live.title).font(.system(size: 19, weight: .light, design: .serif)).foregroundStyle(.white)
            if !live.summary.isEmpty { Text(live.summary).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(0.75)) }
            ForEach(live.weeks, id: \.week) { w in
                let now = !preview && w.week == live.currentWeek
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Semaine \(w.week)").font(.system(size: 14, weight: now ? .semibold : .regular, design: .serif)).foregroundStyle(.white)
                        if !w.focus.isEmpty { Text("· \(w.focus)").font(.system(size: 12, weight: .light)).foregroundStyle(.white.opacity(0.65)) }
                        Spacer()
                        if now { Text("en cours").font(.system(size: 10, weight: .medium)).foregroundStyle(gcol(gmix(tint, gWhite, 0.5))) }
                    }
                    ForEach(Array(w.actions.enumerated()), id: \.offset) { i, a in
                        let done = live.done.contains("\(w.week)-\(i)")
                        Button { if !preview { store.toggle(live, week: w.week, action: i) } } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? gcol(gmix(tint, gWhite, 0.4)) : .white.opacity(0.4))
                                Text(a).font(.system(size: 13, weight: .light)).foregroundStyle(.white.opacity(done ? 0.5 : 0.9)).strikethrough(done).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(now ? 0.08 : 0.03)))
            }
        }
        .worldCard(tint)
        .sensoryFeedback(.selection, trigger: live.done.count)
    }
}

struct ProgramDetailView: View {
    let id: UUID
    @ObservedObject private var store = ProgramStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let p = store.program(id) {
            let th = IrisThemes.theme(GoalGuides.theme(p.scaleId))
            ScrollView {
                VStack(spacing: 16) {
                    ProgramBody(program: p, tint: th.pal[1])
                    Toggle(isOn: Binding(get: { store.program(id)?.onHome ?? false }, set: { v in var q = p; q.onHome = v; store.update(q) })) {
                        Text("Épinglé sur l'accueil").font(.system(size: 15, design: .serif)).foregroundStyle(.white)
                    }
                    .tint(gcol(th.pal[1]))
                    .worldCard(th.pal[0])
                    Button(role: .destructive) { store.remove(p); dismiss() } label: {
                        Text("Supprimer ce programme").font(.system(size: 14)).frame(maxWidth: .infinity).padding(.vertical, 12)
                    }
                    .foregroundStyle(Color(red: 1, green: 0.55, blue: 0.5))
                }
                .padding(.horizontal, 18).padding(.bottom, 40)
            }
            .background { DepthBackdrop(theme: th, focus: 120) }
            .navigationTitle("Programme")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .preferredColorScheme(.dark)
        } else {
            Color.black.ignoresSafeArea()
        }
    }
}

struct ProgramsPage: View {
    @ObservedObject private var store = ProgramStore.shared
    var body: some View {
        let th = IrisThemes.all[6]
        ScrollView {
            VStack(spacing: 12) {
                if store.programs.isEmpty {
                    Text("Aucun programme pour l'instant. Dans un objectif, touche « Comment l'atteindre » puis crée ton programme avec l'IA.")
                        .font(.system(size: 14, weight: .light)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center).padding(.top, 40)
                }
                ForEach(store.programs) { p in
                    NavigationLink { ProgramDetailView(id: p.id) } label: {
                        ProgramRow(program: p, tint: IrisThemes.theme(GoalGuides.theme(p.scaleId)).pal[1])
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
        }
        .background { DepthBackdrop(theme: th, focus: 120) }
        .navigationTitle("Mes programmes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Changing a nutrition target, seeing what it means

struct TargetEditor: View {
    let key: NutriKey
    let training: Bool
    let tint: SIMD3<Double>
    @ObservedObject private var goals = NutritionGoals.shared
    @Environment(\.dismiss) private var dismiss
    @State private var v = 0.0

    var body: some View {
        let auto = NutritionGoals.auto(key, true)
        VStack(spacing: 22) {
            Capsule().fill(.white.opacity(0.3)).frame(width: 40, height: 5).padding(.top, 10)
            Text(key.title).font(.system(size: 22, weight: .light, design: .serif)).foregroundStyle(.white)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(key == .water ? "\(Int(v))" : String(format: "%.1f", v)).font(.system(size: 56, weight: .thin, design: .serif)).foregroundStyle(.white)
                    .contentTransition(.numericText())
                Text(key.unit + (key == .water ? "/jour" : "")).font(.system(size: 14, weight: .light)).foregroundStyle(.white.opacity(0.6))
            }
            Slider(value: $v, in: key.range, step: key.step).tint(gcol(tint))
            Text(NutritionGoals.implication(key, v)).font(.system(size: 14, weight: .light)).foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(minHeight: 60)
            Text(key == .carbs ? "Les jours de repos : deux tiers de cette valeur." : key == .water ? "Les jours de repos : 600 ml de moins." : " ")
                .font(.system(size: 11, weight: .light)).foregroundStyle(.white.opacity(0.55))
            Text("Conseillé pour toi : " + (key == .water ? "\(Int(auto)) ml" : String(format: "%.1f g/kg", auto)))
                .font(.system(size: 12)).foregroundStyle(gcol(gmix(tint, gWhite, 0.5)))
            HStack(spacing: 12) {
                Button("Conseillé") { goals.set(key, nil); dismiss() }
                    .font(.system(size: 15)).foregroundStyle(.white.opacity(0.8)).frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(Capsule().strokeBorder(.white.opacity(0.3)))
                Button("Valider") { goals.set(key, v); dismiss() }
                    .font(.system(size: 15, weight: .medium)).foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(Capsule().fill(gcol(tint)))
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .background(Color.black.opacity(0.6).background(.ultraThinMaterial).ignoresSafeArea())
        .preferredColorScheme(.dark)
        .sensoryFeedback(.selection, trigger: v)
        .onAppear { v = goals.isAuto(key) ? auto : goals.value(key, true) }
    }
}
