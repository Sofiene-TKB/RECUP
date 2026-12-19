import Foundation
import SwiftUI

enum LogType: String, Codable, CaseIterable, Identifiable {
    case weight, bodyFat, food, water, bloodPressure, glucose, temperature, activity, mindful

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weight: return "Poids"
        case .bodyFat: return "Masse grasse"
        case .food: return "Repas"
        case .water: return "Hydratation"
        case .bloodPressure: return "Tension artérielle"
        case .glucose: return "Glycémie"
        case .temperature: return "Température"
        case .activity: return "Activité"
        case .mindful: return "Pleine conscience"
        }
    }

    var icon: String {
        switch self {
        case .weight: return "scalemass.fill"
        case .bodyFat: return "percent"
        case .food: return "fork.knife"
        case .water: return "drop.fill"
        case .bloodPressure: return "heart.text.square"
        case .glucose: return "drop.circle"
        case .temperature: return "thermometer.medium"
        case .activity: return "figure.run"
        case .mindful: return "leaf.fill"
        }
    }

    /// Fields to type: (key, label, unit, required)
    var fields: [(key: String, label: String, unit: String, required: Bool)] {
        switch self {
        case .weight: return [("kg", "Poids", "kg", true)]
        case .bodyFat: return [("pct", "Masse grasse", "%", true)]
        case .food: return [("kcal", "Calories", "kcal", true), ("carbs", "Glucides", "g", false),
                            ("fat", "Lipides", "g", false), ("protein", "Protéines", "g", false)]
        case .water: return [("ml", "Quantité", "ml", true)]
        case .bloodPressure: return [("sys", "Systolique", "mmHg", true), ("dia", "Diastolique", "mmHg", true)]
        case .glucose: return [("mgdl", "Glycémie", "mg/dL", true)]
        case .temperature: return [("c", "Température", "°C", true)]
        case .activity: return [("min", "Durée", "min", true), ("kcal", "Calories (facultatif)", "kcal", false)]
        case .mindful: return [("min", "Durée", "min", true)]
        }
    }

    /// Values that are added up over a day (others: last value of the day)
    var summed: Bool { ([.food, .water, .activity, .mindful] as [LogType]).contains(self) }
}

struct LogEntry: Codable, Identifiable {
    var id = UUID()
    var type: LogType
    var date: Date
    var values: [String: Double]
    var note: String = ""
}

/// Everything you enter by hand: weight, meals, water, blood pressure… (Documents/Donnees/saisies.json)
final class LogStore: ObservableObject {
    static let shared = LogStore()

    @Published private(set) var entries: [LogEntry] = []

    private var url: URL { DataStore.shared.root.appendingPathComponent("saisies.json") }

    private init() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: url), let list = try? dec.decode([LogEntry].self, from: data) {
            entries = list
        }
    }

    private func save() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(entries) { try? data.write(to: url, options: .atomic) }
    }

    func add(_ e: LogEntry) {
        entries.append(e)
        entries.sort { $0.date < $1.date }
        save()
        if e.type == .weight, let kg = e.values["kg"] { Prefs.massKg = kg }
    }

    func delete(_ e: LogEntry) {
        entries.removeAll { $0.id == e.id }
        save()
    }

    func entries(_ type: LogType) -> [LogEntry] { entries.filter { $0.type == type } }
    func latest(_ type: LogType) -> LogEntry? { entries(type).last }

    /// One value per day: sum (meals, water…) or last value (weight…)
    func daily(_ type: LogType, key: String) -> [ValuePoint] {
        var byDay: [String: [LogEntry]] = [:]
        for e in entries(type) { byDay[DayKey.key(e.date), default: []].append(e) }
        return byDay.keys.sorted().compactMap { k in
            guard let list = byDay[k], let date = DayKey.date(k) else { return nil }
            let v: Double
            if type.summed {
                v = list.compactMap { $0.values[key] }.reduce(0, +)
            } else {
                guard let last = list.last?.values[key] else { return nil }
                v = last
            }
            return ValuePoint(date: date, value: v)
        }
    }

    func total(_ type: LogType, key: String, day: String) -> Double? {
        let list = entries(type).filter { DayKey.key($0.date) == day }
        guard !list.isEmpty else { return nil }
        return list.compactMap { $0.values[key] }.reduce(0, +)
    }
}
