import Foundation
import CoreMotion

struct StepDay: Codable {
    var key: String
    var steps: Int
    var distance: Double      // m
    var floors: Int
    var hours: [Int]          // steps per hour (24)
}

/// Steps, distance and floors counted by the iPhone itself (no extra permission besides "Motion").
/// iOS keeps only 7 days, so every day is saved as soon as it is read.
final class PedometerStore: ObservableObject {
    static let shared = PedometerStore()

    @Published private(set) var days: [String: StepDay] = [:]
    @Published private(set) var todaySteps: Int = 0

    private let pedometer = CMPedometer()
    private var url: URL { DataStore.shared.root.appendingPathComponent("pas.json") }
    private var live = false

    var available: Bool { CMPedometer.isStepCountingAvailable() }

    private init() { load() }

    private func load() {
        guard let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([StepDay].self, from: data) else { return }
        for d in list { days[d.key] = d }
        todaySteps = days[DayKey.key(Date())]?.steps ?? 0
    }

    private func save() {
        let list = days.values.sorted { $0.key < $1.key }
        if let data = try? JSONEncoder().encode(list) { try? data.write(to: url, options: .atomic) }
    }

    private func query(_ from: Date, _ to: Date) async -> CMPedometerData? {
        await withCheckedContinuation { cont in
            pedometer.queryPedometerData(from: from, to: to) { data, _ in cont.resume(returning: data) }
        }
    }

    func refresh() {
        guard available else { return }
        startLive()
        Task {
            let cal = Calendar.current
            let today = cal.startOfDay(for: Date())
            var updated: [String: StepDay] = [:]
            for back in 0..<7 {
                guard let day = cal.date(byAdding: .day, value: -back, to: today) else { continue }
                let end = min(day.addingTimeInterval(86400), Date())
                let key = DayKey.key(day)
                // Older days that are already complete do not need to be read again
                if back >= 2, let existing = days[key], existing.hours.count == 24 { continue }
                guard let total = await query(day, end) else { continue }
                var hours = [Int](repeating: 0, count: 24)
                for h in 0..<24 {
                    let hs = day.addingTimeInterval(Double(h) * 3600)
                    if hs >= Date() { break }
                    if let d = await query(hs, min(hs.addingTimeInterval(3600), Date())) {
                        hours[h] = d.numberOfSteps.intValue
                    }
                }
                updated[key] = StepDay(key: key, steps: total.numberOfSteps.intValue,
                                       distance: total.distance?.doubleValue ?? 0,
                                       floors: total.floorsAscended?.intValue ?? 0, hours: hours)
            }
            let result = updated
            await MainActor.run {
                for (k, v) in result { self.days[k] = v }
                self.todaySteps = self.days[DayKey.key(Date())]?.steps ?? self.todaySteps
                self.save()
            }
        }
    }

    private func startLive() {
        guard !live else { return }
        live = true
        pedometer.startUpdates(from: Calendar.current.startOfDay(for: Date())) { [weak self] data, _ in
            guard let data = data else { return }
            DispatchQueue.main.async { self?.todaySteps = data.numberOfSteps.intValue }
        }
    }

    func steps(_ key: String) -> Int? {
        if key == DayKey.key(Date()) { return max(todaySteps, days[key]?.steps ?? 0) }
        return days[key]?.steps
    }

    /// Hours between 9:00 and 17:59 with at least 250 steps (like "hourly activity")
    func activeHours(_ key: String) -> Int? {
        guard let d = days[key] else { return nil }
        return (9...17).filter { d.hours[$0] >= 250 }.count
    }
}
