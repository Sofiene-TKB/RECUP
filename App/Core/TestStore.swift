import Foundation
import SwiftUI

enum TestKind: String, Codable, CaseIterable, Identifiable {
    case cmj, sj, approach, dropJump, fvJump, sprint, ruffier, cooper, braking

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cmj: return "Saut CMJ"
        case .sj: return "Squat jump"
        case .approach: return "Saut avec élan"
        case .dropJump: return "Drop jump (RSI)"
        case .fvJump: return "Profil force-vitesse (saut)"
        case .sprint: return "Sprint 30 m + profil F-V"
        case .ruffier: return "Test de Ruffier"
        case .cooper: return "Test de Cooper (12 min)"
        case .braking: return "Test de freinage"
        }
    }

    var icon: String {
        switch self {
        case .cmj, .sj: return "figure.jumprope"
        case .approach: return "figure.run.circle"
        case .dropJump: return "arrow.down.to.line.compact"
        case .fvJump: return "chart.line.downtrend.xyaxis"
        case .sprint: return "hare.fill"
        case .ruffier: return "heart.circle"
        case .cooper: return "lungs.fill"
        case .braking: return "hand.raised.fill"
        }
    }

    var summary: String {
        switch self {
        case .cmj: return "Détente verticale : tu descends puis sautes, mains sur les hanches."
        case .sj: return "Départ immobile en position accroupie à 90°, sans contre-mouvement."
        case .approach: return "Ta détente avec élan, et combien de vitesse tu transformes en hauteur."
        case .dropJump: return "Tombe d'une marche et rebondis le plus vite et le plus haut possible."
        case .fvJump: return "4 sauts avec sac à dos de plus en plus lourd : F0, V0, Pmax, déficit F-V."
        case .sprint: return "Temps de passage à 5, 10, 20 et 30 m : vitesse max et profil F-V horizontal."
        case .ruffier: return "30 squats en 45 s avec la ceinture : forme cardio et récupération."
        case .cooper: return "Distance maximale en 12 minutes : VO2max."
        case .braking: return "Sprint puis arrêt le plus court possible : capacité de décélération."
        }
    }

    var group: TestGroup {
        switch self {
        case .cmj, .sj, .approach: return .jump
        case .dropJump, .fvJump: return .power
        case .sprint: return .speed
        case .ruffier, .cooper: return .cardio
        case .braking: return .decel
        }
    }

    /// Main value shown in lists
    var mainKey: String {
        switch self {
        case .cmj, .sj, .approach: return "h"
        case .dropJump: return "rsi"
        case .fvJump: return "Pmax"
        case .sprint: return "t30"
        case .ruffier: return "ruffier"
        case .cooper: return "vo2"
        case .braking: return "decel"
        }
    }

    func format(_ r: TestResult) -> String {
        guard let v = r.values[mainKey] else { return "--" }
        switch self {
        case .cmj, .sj, .approach: return String(format: "%.1f cm", v)
        case .dropJump: return String(format: "RSI %.2f", v)
        case .fvJump: return String(format: "%.1f W/kg", v)
        case .sprint: return String(format: "%.2f s", v)
        case .ruffier: return String(format: "%.1f", v)
        case .cooper: return String(format: "%.1f ml/kg/min", v)
        case .braking: return String(format: "%.1f m/s²", v)
        }
    }
}

enum TestGroup: String, CaseIterable, Identifiable {
    case jump, power, speed, cardio, decel
    var id: String { rawValue }
    var title: String {
        switch self {
        case .jump: return "Détente verticale"
        case .power: return "Explosivité"
        case .speed: return "Vitesse"
        case .cardio: return "Cardio & VO2max"
        case .decel: return "Décélération"
        }
    }
    var color: Color {
        switch self {
        case .jump: return Theme.jump
        case .power: return Theme.power
        case .speed: return Theme.speed
        case .cardio: return Theme.heart
        case .decel: return Theme.decel
        }
    }
}

struct TestResult: Codable, Identifiable {
    var id = UUID()
    var kind: TestKind
    var date: Date
    var method: String                       // "ceinture", "vidéo", "manuel"
    var values: [String: Double]
    var series: [[Double]] = []              // raw data (e.g. [load, height] or [distance, time])
    var note: String = ""
}

/// Keeps every test result in Documents/Donnees/tests.json
final class TestStore: ObservableObject {
    static let shared = TestStore()

    @Published private(set) var results: [TestResult] = []

    private var url: URL { DataStore.shared.root.appendingPathComponent("tests.json") }

    private init() { load() }

    func load() {
        guard let data = try? Data(contentsOf: url) else { return }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        results = (try? dec.decode([TestResult].self, from: data)) ?? []
    }

    private func save() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(results) { try? data.write(to: url, options: .atomic) }
    }

    func add(_ r: TestResult) {
        results.append(r)
        results.sort { $0.date < $1.date }
        save()
    }

    func delete(_ r: TestResult) {
        results.removeAll { $0.id == r.id }
        save()
    }

    func history(_ kind: TestKind) -> [TestResult] { results.filter { $0.kind == kind } }
    func latest(_ kind: TestKind) -> TestResult? { history(kind).last }

    func best(_ kind: TestKind, key: String, higherIsBetter: Bool = true) -> Double? {
        let v = history(kind).compactMap { $0.values[key] }
        return higherIsBetter ? v.max() : v.min()
    }

    func points(_ kind: TestKind, key: String) -> [ValuePoint] {
        history(kind).compactMap { r in r.values[key].map { ValuePoint(date: r.date, value: $0) } }
    }
}
