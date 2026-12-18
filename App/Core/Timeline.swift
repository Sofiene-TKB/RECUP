import Foundation
import SwiftUI

struct TimelineEvent: Codable, Identifiable {
    enum Kind: String, Codable { case alert, bodyResponse, sleep, workout, test, log, session }
    var id = UUID()
    var kind: Kind
    var date: Date
    var title: String
    var detail: String

    var icon: String {
        switch kind {
        case .alert: return "exclamationmark.triangle.fill"
        case .bodyResponse: return "waveform.path.ecg"
        case .sleep: return "moon.zzz.fill"
        case .workout: return "figure.run"
        case .test: return "figure.jumprope"
        case .log: return "square.and.pencil"
        case .session: return "leaf.fill"
        }
    }

    var color: Color {
        switch kind {
        case .alert: return Theme.caution
        case .bodyResponse: return Theme.decel
        case .sleep: return Theme.sleep
        case .workout: return Theme.activity
        case .test: return Theme.jump
        case .log: return Theme.speed
        case .session: return Theme.recovery
        }
    }
}

/// Events that are not stored anywhere else (alerts, body responses, breathing sessions)
final class TimelineStore: ObservableObject {
    static let shared = TimelineStore()
    @Published private(set) var events: [TimelineEvent] = []
    private var url: URL { DataStore.shared.root.appendingPathComponent("evenements.json") }

    private init() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: url), let list = try? dec.decode([TimelineEvent].self, from: data) { events = list }
    }

    func add(_ e: TimelineEvent) {
        DispatchQueue.main.async {
            self.events.append(e)
            if self.events.count > 3000 { self.events.removeFirst(self.events.count - 3000) }
            let enc = JSONEncoder()
            enc.dateEncodingStrategy = .iso8601
            if let data = try? enc.encode(self.events) { try? data.write(to: self.url, options: .atomic) }
        }
    }

    /// Everything that happened on a day: stored events + nights, workouts, tests and entries
    static func day(_ key: String, engine: AnalysisEngine, tests: TestStore, logs: LogStore) -> [TimelineEvent] {
        var list = shared.events.filter { DayKey.key($0.date) == key }
        if let n = engine.nights.first(where: { $0.key == key }) {
            var d = Fmt.hours(n.sleepHours) + " · " + Fmt.time(n.startDate) + " → " + Fmt.time(n.endDate)
            if let s = n.sleepScore { d += " · score \(s)" }
            list.append(TimelineEvent(kind: .sleep, date: n.endDate, title: "Nuit", detail: d))
        }
        for w in engine.load(key)?.workouts ?? [] {
            list.append(TimelineEvent(kind: .workout, date: w.startDate, title: "Exercice détecté",
                                      detail: "\(w.minutes) min · FC moy. \(Int(w.avgHr)) · \(Int(w.kcal)) kcal · \(w.azm) min en zone"))
        }
        for r in tests.results where DayKey.key(r.date) == key {
            list.append(TimelineEvent(kind: .test, date: r.date, title: r.kind.title, detail: r.kind.format(r)))
        }
        for e in logs.entries where DayKey.key(e.date) == key {
            let v = e.type.fields.compactMap { f in e.values[f.key].map { "\(Fmt.num($0)) \(f.unit)" } }.joined(separator: " · ")
            list.append(TimelineEvent(kind: .log, date: e.date, title: "Saisie : \(e.type.title)", detail: v))
        }
        return list.sorted { $0.date > $1.date }
    }
}
