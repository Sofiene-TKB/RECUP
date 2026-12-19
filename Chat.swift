import Foundation
import SwiftUI

struct ChatMessage: Codable, Identifiable, Equatable {
    var id = UUID()
    var fromUser: Bool
    var text: String
    var date: Date
    var isError: Bool = false
}

/// Conversation with the AI coach. Every message gets your whole history as context.
final class ChatEngine: ObservableObject {
    static let shared = ChatEngine()

    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var thinking = false
    @Published var status: String = ""

    private var url: URL { DataStore.shared.root.appendingPathComponent("discussion.json") }

    private init() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: url), let list = try? dec.decode([ChatMessage].self, from: data) { messages = list }
    }

    private func save() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(messages) { try? data.write(to: url, options: .atomic) }
    }

    func clear() {
        messages = []
        save()
    }

    func send(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !thinking else { return }
        messages.append(ChatMessage(fromUser: true, text: t, date: Date()))
        save()
        thinking = true
        status = "Analyse de tes données…"
        DataStore.shared.flush()
        let context = CoachContext.build()
        let history = messages.filter { !$0.isError }.suffix(40)
        let initial: [[String: Any]] = history.map { m -> [String: Any] in
            ["role": m.fromUser ? "user" : "model", "parts": [["text": m.text]]]
        }
        let system = CoachContext.persona + "\n\n" + context

        Task { @MainActor in
            do {
                var convo = initial
                var answer = ""
                for _ in 0..<5 {
                    let content = try await GeminiClient.shared.generate(system: system, contents: convo, tools: CoachContext.tools)
                    let calls = GeminiClient.functionCalls(of: content)
                    if calls.isEmpty {
                        answer = GeminiClient.text(of: content)
                        break
                    }
                    convo.append(content)   // sent back exactly as received (keeps thought signatures)
                    var responses: [[String: Any]] = []
                    for c in calls {
                        self.status = "Lecture des détails…"
                        let result = await CoachContext.run(function: c.name, args: c.args)
                        let response: [String: Any] = ["contenu": result]
                        let fr: [String: Any] = ["name": c.name, "response": response]
                        responses.append(["functionResponse": fr])
                    }
                    let reply: [String: Any] = ["role": "user", "parts": responses]
                    convo.append(reply)
                }
                if answer.isEmpty { throw GeminiError.empty }
                self.messages.append(ChatMessage(fromUser: false, text: answer, date: Date()))
            } catch {
                self.messages.append(ChatMessage(fromUser: false, text: error.localizedDescription, date: Date(), isError: true))
            }
            self.thinking = false
            self.status = ""
            self.save()
        }
    }
}

/// Everything the AI knows about you, written as compact tables.
enum CoachContext {
    static let persona = """
    Tu es « Coach », l'intelligence artificielle intégrée à l'app Récup. Tu discutes avec l'utilisateur, un jeune athlète qui porte une ceinture cardio Polar H10 jour et nuit. Son objectif principal : augmenter sa détente verticale le plus vite possible, et progresser en explosivité, vitesse, cardio, VO2max et capacité de décélération.
    Tu as accès ci-dessous à TOUT son historique (une ligne par jour depuis le début), ses tests physiques et ses saisies. Pour le détail heure par heure d'un jour précis (fréquence cardiaque, phases de sommeil, mouvements, respiration), appelle la fonction details_jour.
    Règles :
    - Réponds en français, en tutoyant, de façon claire, concrète et motivante, sans blabla.
    - Appuie-toi sur ses vrais chiffres et cite-les. N'invente jamais une donnée absente : dis qu'elle manque.
    - Pour les conseils d'entraînement, tiens compte de sa forme du matin, de son sommeil, de sa charge récente et de son profil force-vitesse.
    - Les phases de sommeil et la respiration sont des estimations de la ceinture, pas des mesures médicales. Ne pose aucun diagnostic ; en cas de symptôme inquiétant, conseille de consulter un professionnel de santé.
    - Mets en forme avec des listes courtes si utile. Pas de tableau géant.
    """

    static var tools: [[String: Any]] {
        let dateProp: [String: Any] = ["type": "STRING", "description": "Date au format AAAA-MM-JJ"]
        let params: [String: Any] = ["type": "OBJECT", "properties": ["date": dateProp], "required": ["date"]]
        let fn: [String: Any] = [
            "name": "details_jour",
            "description": "Détail d'une journée : fréquence cardiaque, mouvements et respiration heure par heure, nuit (horaires, phases résumées), exercices, tests et saisies.",
            "parameters": params,
        ]
        return [["functionDeclarations": [fn]]]
    }

    private static func f(_ v: Double?, _ d: Int = 0) -> String {
        guard let v = v, v.isFinite else { return "" }
        return String(format: "%.\(d)f", v)
    }

    /// Builds the full-history context (read on the main thread)
    static func build() -> String {
        let engine = AnalysisEngine.shared
        let tests = TestStore.shared
        let logs = LogStore.shared
        let pedo = PedometerStore.shared
        var out: [String] = []

        out.append("DATE ET HEURE ACTUELLES : \(Date().formatted(date: .complete, time: .shortened))")
        out.append(String(format: "PROFIL : %ld ans, %@, %.1f kg, %.0f cm, FC max %.0f, objectif de sommeil %.1f h, distance de poussée %.0f cm.",
                          Prefs.age, Prefs.female ? "femme" : "homme", Prefs.massKg, Prefs.heightCm, Prefs.hrMax, Prefs.sleepTarget, Prefs.hPO * 100))
        if let r = engine.readiness { out.append("FORME DU MATIN AUJOURD'HUI : \(r.score)/100 (\(r.label))") }
        if let r = engine.resilience { out.append("RÉSILIENCE : \(r.label)") }
        if let c = engine.todayCharge {
            out.append("CHARGE (récupération façon WHOOP/NOOP) : " + (c.score.map { String(format: "%.0f/100 (%@)", $0, c.band) } ?? "calibrage") + ", confiance \(c.confidence.rawValue)")
        }
        if let e = engine.todayLoad?.effort { out.append(String(format: "EFFORT DU JOUR : %.0f/100", e)) }
        let read = engine.dayRead
        out.append("LECTURE DU JOUR : \(read.level) — " + read.signals.map { "\($0.label) : \($0.detail)" }.joined(separator: " ; "))
        let debt = engine.sleepDebt
        out.append(String(format: "DETTE DE SOMMEIL : %.0f min ; besoin ce soir %.1f h", debt.debtMin, debt.needTonightMin / 60))
        if let f = engine.forecast { out.append(String(format: "PRÉVISION CHARGE DEMAIN : %.0f ± %.0f", f.value, f.band)) }
        let effects = Intelligence.insights(journal: JournalStore.shared, charges: engine.charges, nights: engine.nights).filter { $0.significant }
        if !effects.isEmpty { out.append("EFFETS SIGNIFICATIFS DE SES HABITUDES : " + effects.prefix(8).map { $0.sentence }.joined(separator: " ")) }
        let costs = Intelligence.activityCosts(journal: JournalStore.shared, charges: engine.charges)
        if !costs.isEmpty { out.append("COÛT DES SÉANCES SUR LA CHARGE DU LENDEMAIN : " + costs.map { String(format: "%@ %.0f pts (%d séances)", $0.sport, $0.cost, $0.sessions) }.joined(separator: ", ")) }
        let wc = engine.weeklyCardio
        out.append(String(format: "CARDIO HEBDO : %.0f %% de l'objectif (%.0f / %.0f TRIMP)%@", wc.pct * 100, wc.earned, wc.target, wc.calibrating ? ", calibrage en cours" : ""))
        let vit = engine.vitals.filter { $0.value != nil }
        if !vit.isEmpty {
            out.append("SIGNES VITAUX DE LA NUIT : " + vit.map { v in
                "\(v.title) \(f(v.value, v.digits)) \(v.unit)" + (v.inRange.map { $0 ? " (normal)" : " (hors de ta normale)" } ?? "")
            }.joined(separator: " ; "))
        }

        // One line per day, whole history
        var keys = Set<String>()
        engine.nights.forEach { keys.insert($0.key) }
        engine.loads.forEach { keys.insert($0.key) }
        pedo.days.keys.forEach { keys.insert($0) }
        logs.entries.forEach { keys.insert(DayKey.key($0.date)) }
        JournalStore.shared.days.keys.forEach { keys.insert($0) }
        let nightBy = Dictionary(engine.nights.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let loadBy = Dictionary(engine.loads.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let scoreBy = Dictionary(engine.scores.map { ($0.key, $0.score) }, uniquingKeysWith: { a, _ in a })
        out.append("""

        JOURNAL QUOTIDIEN (une ligne par jour ; vide = pas de donnée)
        date;sommeil_h;coucher;lever;score_sommeil;profond_min;paradoxal_min;eveils;vfc_nuit_ms;fc_repos;resp_nuit;forme_matin;charge;effort;stress;pas;kcal;min_zone_active;trimp;min_actives;exercices;reponses_corps;resp_repos;fc_moy;fc_max;poids;kcal_mangees;eau_ml;humeur;journal
        """)
        for k in keys.sorted() {
            let n = nightBy[k], l = loadBy[k]
            let cols: [String] = [
                k,
                f(n?.sleepHours, 1), n.map { Fmt.time($0.startDate) } ?? "", n.map { Fmt.time($0.endDate) } ?? "",
                n?.sleepScore.map(String.init) ?? "", n?.deepMin.map(String.init) ?? "", n?.remMin.map(String.init) ?? "",
                n?.wakeBouts.map(String.init) ?? "", f(n?.rmssd), f(n?.rhr), f(n?.resp, 1),
                scoreBy[k].map(String.init) ?? "",
                f(engine.charges[k]?.score), f(l?.effort), f(l?.stressDay),
                pedo.steps(k).map(String.init) ?? "", f(l?.kcal), l?.azm.map(String.init) ?? "", f(l?.trimp),
                l.map { String($0.activeMin) } ?? "", l?.workouts.map { String($0.count) } ?? "",
                l.map { String($0.episodes) } ?? "", f(l?.respRest, 1), f(l?.hrAvg), f(l?.hrMax),
                logs.daily(.weight, key: "kg").last(where: { DayKey.key($0.date) == k }).map { f($0.value, 1) } ?? "",
                f(logs.total(.food, key: "kcal", day: k)), f(logs.total(.water, key: "ml", day: k)),
                JournalStore.shared.days[k]?.mood.map(String.init) ?? "",
                (JournalStore.shared.days[k]?.tags.sorted() ?? []).joined(separator: "|"),
            ]
            out.append(cols.joined(separator: ";"))
        }

        // Tests
        if !tests.results.isEmpty {
            out.append("\nTESTS PHYSIQUES (tous)")
            for r in tests.results {
                let vals = r.values.keys.sorted().map { "\($0)=\(f(r.values[$0], 2))" }.joined(separator: ", ")
                out.append("\(DayKey.key(r.date)) \(r.kind.title) [\(r.method)] : \(vals)")
            }
            out.append("Légende : h=hauteur cm, flight=temps de vol ms, contact=ms, rsi=indice de force réactive, F0=N/kg, V0=m/s, Pmax=W/kg, Sfv=pente F-V, SfvOpt=pente optimale, ratio=profil/optimal %, FVimb=déficit %, t10/t30=s, vmax=m/s, vo2=ml/kg/min, decel=m/s², conv=% de vitesse d'élan convertie.")
        }

        // Sport sessions
        let sportList = SessionStore.shared.sessions
        if !sportList.isEmpty {
            out.append("\nSÉANCES SPORT (toutes)")
            for x in sportList.reversed() {
                var parts = ["\(Int(x.duration / 60)) min", "\(Int(x.kcal)) kcal", "charge \(Int(x.trimp))"]
                if let a = x.avgHR { parts.append("FC moy \(Int(a))") }
                if let m = x.maxHR { parts.append("max \(Int(m))") }
                if x.distance > 50 { parts.append(String(format: "%.2f km, vmax %.1f km/h, %d sprints", x.distance / 1000, x.maxSpeed * 3.6, x.sprints.count)) }
                if !x.jumps.isEmpty, let b = x.bestJump, let m = x.avgJump {
                    parts.append("\(x.jumps.count) sauts, max \(Int(b * 100)) cm, moy \(Int(m * 100)) cm")
                }
                if x.accelerations > 0 { parts.append("\(x.accelerations) appuis forts") }
                out.append("\(DayKey.key(x.start)) \(Fmt.time(x.start)) \(x.sport.title) : " + parts.joined(separator: ", "))
            }
        }

        // Breathing and heart-rate averages by situation, with goal tiers
        let bs = BreathStore.shared
        var tierLines: [String] = []
        for sit in BreathSituation.allCases {
            let rScale = TierScale.resp(sit), hScale = TierScale.heart(sit)
            let r = bs.average(sit, days: 30), h = bs.heartAverage(sit, days: 30)
            let rg = TierGoals.shared.goal(rScale.id).map { " objectif \(TierScale.names[$0])" } ?? ""
            let hg = TierGoals.shared.goal(hScale.id).map { " objectif \(TierScale.names[$0])" } ?? ""
            let rTxt = r.map { String(format: "%.1f/min (%@)", $0, TierScale.names[rScale.tier(of: $0)]) } ?? "?"
            let hTxt = h.map { String(format: "%.0f bpm (%@)", $0, TierScale.names[hScale.tier(of: $0)]) } ?? "?"
            tierLines.append("\(sit.title) : respiration \(rTxt)\(rg) · cœur \(hTxt)\(hg)")
        }
        if let rec = Recovery.hrr1(loads: AnalysisEngine.shared.loads) {
            let g = TierGoals.shared.goal(TierScale.hrr.id).map { " objectif \(TierScale.names[$0])" } ?? ""
            tierLines.append(String(format: "Récupération cardiaque 1 min : %.0f bpm (%@)", rec.median, TierScale.names[TierScale.hrr.tier(of: rec.median)]) + g)
        }
        out.append("\nMOYENNES 30 JOURS ET PALIERS (Élite > Excellent > Très bon > Bon > Moyen > À travailler > Faible)")
        out.append(contentsOf: tierLines)

        // Orthostatic tests and jump forecast
        let orthos = OrthoStore.shared.results.suffix(15)
        if !orthos.isEmpty {
            out.append("\nTESTS ORTHOSTATIQUES (allongé puis debout)")
            for o in orthos {
                out.append("\(DayKey.key(o.date)) : FC allongé \(Int(o.hrRest)) · pic \(Int(o.hrPeak)) · debout \(Int(o.hrStand)) · VFC allongé \(o.rmssdRest.map { String(Int($0)) } ?? "?") ms")
            }
        }
        if let f = JumpForecast.compute(results: TestStore.shared.results, charges: AnalysisEngine.shared.chargeMap, lastNight: AnalysisEngine.shared.lastNight) {
            out.append(String(format: "\nPRÉVISION CMJ DU JOUR : %.1f ± %.1f cm (niveau récent %.1f cm)", f.value, f.band, f.base))
        }

        // Other entries
        let skip: [LogType] = [.weight, .food, .water]
        let other = logs.entries.filter { !skip.contains($0.type) }
        if !other.isEmpty {
            out.append("\nAUTRES SAISIES")
            for e in other {
                let v = e.values.map { "\($0.key)=\(f($0.value, 1))" }.joined(separator: ", ")
                out.append("\(DayKey.key(e.date)) \(Fmt.time(e.date)) \(e.type.title) : \(v)")
            }
        }
        return out.joined(separator: "\n")
    }

    /// Function called by the AI: hour-by-hour detail of one day
    static func run(function: String, args: [String: Any]) async -> String {
        guard function == "details_jour", let date = args["date"] as? String, let day = DayKey.date(date) else {
            return "Fonction inconnue ou date invalide (format AAAA-MM-JJ)."
        }
        let (nightOpt, loadOpt, testsDay, logsDay) = await MainActor.run { () -> (NightSummary?, DayLoad?, [TestResult], [LogEntry]) in
            (AnalysisEngine.shared.nights.first { $0.key == date },
             AnalysisEngine.shared.load(date),
             TestStore.shared.results.filter { DayKey.key($0.date) == date },
             LogStore.shared.entries.filter { DayKey.key($0.date) == date })
        }
        let mins = DataStore.shared.minutes(from: day.addingTimeInterval(-6 * 3600), to: day.addingTimeInterval(86400))
        var lines: [String] = ["Journée du \(date)"]
        lines.append("heure;fc_moy;fc_min;fc_max;vfc_ms;activite_mG;resp_min;minutes_mesurees")
        for h in -6..<24 {
            let s = day.timeIntervalSince1970 + Double(h) * 3600
            let hm = mins.filter { $0.t >= s && $0.t < s + 3600 }
            guard !hm.isEmpty else { continue }
            let hr = hm.compactMap { $0.hr }
            let ssd = hm.map { $0.ssd }.reduce(0, +), nd = hm.map { $0.nd }.reduce(0, +)
            let act = hm.compactMap { $0.act }
            let br = hm.compactMap { $0.br }
            let label = Fmt.time(Date(timeIntervalSince1970: s))
            lines.append([label,
                          f(hr.isEmpty ? nil : hr.reduce(0, +) / Double(hr.count)), f(hr.min()), f(hr.max()),
                          f(nd > 30 ? (ssd / Double(nd)).squareRoot() : nil),
                          f(act.isEmpty ? nil : act.reduce(0, +) / Double(act.count)),
                          f(br.isEmpty ? nil : br.reduce(0, +) / Double(br.count), 1),
                          String(hm.count)].joined(separator: ";"))
        }
        if let n = nightOpt {
            lines.append("\nNUIT : \(Fmt.time(n.startDate)) → \(Fmt.time(n.endDate)), \(f(n.sleepHours, 1)) h, score \(n.sleepScore.map(String.init) ?? "?"), profond \(n.deepMin ?? 0) min, paradoxal \(n.remMin ?? 0) min, léger \(n.lightMin ?? 0) min, éveil \(n.awakeMin) min, VFC \(f(n.rmssd)) ms, FC repos \(f(n.rhr)), respiration \(f(n.resp, 1)) (\(n.respSource ?? "?")), qualité signal \(Int(n.quality * 100)) %")
            if let h = n.hypno {
                // One letter per 10 minutes (most frequent stage)
                let chars = Array(h)
                var compact = ""
                var i = 0
                while i < chars.count {
                    let block = chars[i..<min(i + 10, chars.count)]
                    var counts: [Character: Int] = [:]
                    block.forEach { counts[$0, default: 0] += 1 }
                    compact.append(counts.max { $0.value < $1.value }?.key ?? "-")
                    i += 10
                }
                lines.append("Hypnogramme (1 lettre = 10 min depuis le coucher ; W éveil, L léger, D profond, R paradoxal) : \(compact)")
            }
        }
        if let l = loadOpt {
            lines.append("\nJOURNÉE : \(f(l.kcal)) kcal, \(l.azm ?? 0) min en zone active (brûle-graisses/cardio/pic : \((l.zoneMin ?? [0, 0, 0]).map(String.init).joined(separator: "/"))), TRIMP \(f(l.trimp)), \(l.episodes) réponses du corps")
            for w in l.workouts ?? [] {
                let sport = JournalStore.shared.workoutTags[w.key] ?? "non précisé"
                lines.append("Exercice \(Fmt.time(w.startDate)) (\(sport)) : \(w.minutes) min, FC moy \(f(w.avgHr)), max \(f(w.maxHr)), \(f(w.kcal)) kcal, récup. cardiaque 1 min −\(f(w.hrr1)) bpm")
            }
        }
        let sportDay = await MainActor.run { SessionStore.shared.sessions(onDay: date) }
        for x in sportDay {
            var line = "Séance \(x.sport.title) à \(Fmt.time(x.start)) : \(Int(x.duration / 60)) min"
            if !x.jumps.isEmpty { line += ", sauts (cm) : " + x.jumps.map { String(Int($0.height * 100)) }.joined(separator: " ") }
            if !x.sprints.isEmpty { line += ", sprints : " + x.sprints.map { String(format: "%.0f m à %.1f km/h", $0.distance, $0.maxSpeed * 3.6) }.joined(separator: " ; ") }
            lines.append(line)
        }
        for r in testsDay { lines.append("Test \(r.kind.title) : \(r.values.map { "\($0.key)=\(f($0.value, 2))" }.joined(separator: ", "))") }
        for e in logsDay { lines.append("Saisie \(e.type.title) à \(Fmt.time(e.date)) : \(e.values.map { "\($0.key)=\(f($0.value, 1))" }.joined(separator: ", "))") }
        return lines.joined(separator: "\n")
    }
}
