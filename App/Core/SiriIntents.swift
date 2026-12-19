import AppIntents
import Foundation

/// What Siri can say without opening the app: written by the app each time it updates
enum SiriSnapshot {
    private static let d = UserDefaults.standard
    static func save(score: Double?, phrase: String, sleep: String?, nerves: String?) {
        d.set(score.map { Int($0.rounded()) } ?? -1, forKey: "siri.score")
        d.set(phrase, forKey: "siri.phrase")
        d.set(sleep ?? "", forKey: "siri.sleep")
        d.set(nerves ?? "", forKey: "siri.nerves")
        d.set(Date().timeIntervalSince1970, forKey: "siri.at")
    }
    static var score: Int? { let v = d.integer(forKey: "siri.score"); return d.object(forKey: "siri.score") == nil || v < 0 ? nil : v }
    static var phrase: String { d.string(forKey: "siri.phrase") ?? "" }
    static var sleep: String { d.string(forKey: "siri.sleep") ?? "" }
    static var nerves: String { d.string(forKey: "siri.nerves") ?? "" }
    static var fresh: Bool { Date().timeIntervalSince1970 - d.double(forKey: "siri.at") < 20 * 3600 }
}

struct ReadyIntent: AppIntent {
    static var title: LocalizedStringResource = "Suis-je prêt ?"
    static var description = IntentDescription("Ton Nectar du jour et ce que tu peux faire aujourd'hui.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let s = SiriSnapshot.score, SiriSnapshot.fresh else {
            return .result(dialog: "Je n'ai pas encore ton nectar du jour. Ouvre Nectar après ta nuit avec la ceinture.")
        }
        let verdict = s > 70 ? "Tu peux forcer aujourd'hui." : s > 50 ? "Une séance modérée te conviendra." : "Aujourd'hui, privilégie la récupération."
        return .result(dialog: IntentDialog(stringLiteral: "Ton nectar est à \(s). \(SiriSnapshot.phrase.capitalizedFirst). \(verdict)"))
    }
}

struct SleepIntent: AppIntent {
    static var title: LocalizedStringResource = "Comment j'ai dormi ?"
    static var description = IntentDescription("Le résumé de ta dernière nuit.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let s = SiriSnapshot.sleep
        return .result(dialog: IntentDialog(stringLiteral: s.isEmpty ? "Je n'ai pas encore de nuit enregistrée." : s))
    }
}

struct NervesIntent: AppIntent {
    static var title: LocalizedStringResource = "Où en est mon système nerveux ?"
    static var description = IntentDescription("Sympathique ou parasympathique, d'après ta nuit.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let s = SiriSnapshot.nerves
        return .result(dialog: IntentDialog(stringLiteral: s.isEmpty ? "Je n'ai pas encore assez de données sur ton système nerveux." : s))
    }
}

struct NectarShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ReadyIntent(), phrases: ["Suis-je prêt avec \(.applicationName)", "Est-ce que je suis prêt \(.applicationName)", "Mon \(.applicationName) du jour"],
                    shortTitle: "Suis-je prêt ?", systemImageName: "bolt.heart")
        AppShortcut(intent: SleepIntent(), phrases: ["Comment j'ai dormi \(.applicationName)", "Ma nuit dans \(.applicationName)"],
                    shortTitle: "Ma nuit", systemImageName: "moon.stars")
        AppShortcut(intent: NervesIntent(), phrases: ["Mon système nerveux \(.applicationName)", "Suis-je calme \(.applicationName)"],
                    shortTitle: "Système nerveux", systemImageName: "waveform.path.ecg")
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
