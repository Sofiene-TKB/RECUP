import Foundation

/// Stores everything as plain CSV files, one folder per day:
///   Documents/Donnees/2026-12-18/battements.csv   (every heartbeat: time, RR interval, valid)
///   Documents/Donnees/2026-12-18/minutes.csv      (one line per minute: HR, HRV, activity, posture)
///   Documents/Donnees/2026-12-18/reponses.csv     (detected body responses)
/// The folder is visible in the Files app (On my iPhone › Récup).
final class DataStore {
    static let shared = DataStore()

    let root: URL
    private var pending: [String: String] = [:]   // file path -> text waiting to be written
    private var headers: [String: String] = [:]
    private var pendingCount = 0
    private var lastFlush = Date()
    private let lock = NSLock()

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        root = docs.appendingPathComponent("Donnees", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func dayDir(_ key: String) -> URL { root.appendingPathComponent(key, isDirectory: true) }

    private func dayKey(_ t: Double) -> String { DayKey.key(Date(timeIntervalSince1970: t)) }

    // MARK: Writing

    func appendBeat(t: Double, rr: Int, valid: Bool) {
        let url = dayDir(dayKey(t)).appendingPathComponent("battements.csv")
        append(String(format: "%.3f,%d,%d", t, rr, valid ? 1 : 0), to: url, header: "t,rr_ms,valide")
    }

    func appendMinute(_ m: MinuteRecord) {
        let url = dayDir(dayKey(m.t)).appendingPathComponent("minutes.csv")
        append(m.csvLine(), to: url, header: MinuteRecord.csvHeader)
    }

    func appendEpisode(t: Double, hr: Double) {
        let url = dayDir(dayKey(t)).appendingPathComponent("reponses.csv")
        append(String(format: "%.0f,%.1f", t, hr), to: url, header: "t,fc")
        flush()
    }

    private func append(_ line: String, to url: URL, header: String) {
        lock.lock()
        pending[url.path, default: ""] += line + "\n"
        headers[url.path] = header
        pendingCount += 1
        let shouldFlush = pendingCount >= 300 || Date().timeIntervalSince(lastFlush) > 30
        lock.unlock()
        if shouldFlush { flush() }
    }

    func flush() {
        lock.lock()
        let toWrite = pending
        let hdrs = headers
        pending = [:]
        pendingCount = 0
        lastFlush = Date()
        lock.unlock()

        let fm = FileManager.default
        for (path, text) in toWrite {
            let url = URL(fileURLWithPath: path)
            if !fm.fileExists(atPath: path) {
                try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                let header = (hdrs[path] ?? "") + "\n"
                fm.createFile(atPath: path, contents: header.data(using: .utf8))
            }
            guard let h = try? FileHandle(forWritingTo: url) else { continue }
            h.seekToEndOfFile()
            if let data = text.data(using: .utf8) { h.write(data) }
            try? h.close()
        }
    }

    // MARK: Reading

    func minutes(from: Date, to: Date) -> [MinuteRecord] {
        var result: [MinuteRecord] = []
        let cal = Calendar.current
        var day = cal.startOfDay(for: from)
        let lo = from.timeIntervalSince1970
        let hi = to.timeIntervalSince1970
        while day <= to {
            let url = dayDir(DayKey.key(day)).appendingPathComponent("minutes.csv")
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                for line in text.split(separator: "\n").dropFirst() {
                    if let m = MinuteRecord.parse(line), m.t >= lo, m.t < hi { result.append(m) }
                }
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        result.sort { $0.t < $1.t }
        return result
    }

    /// Every heartbeat between two dates (time s, RR ms, valid)
    func beats(from: Date, to: Date) -> [(t: Double, rr: Double, valid: Bool)] {
        var result: [(t: Double, rr: Double, valid: Bool)] = []
        let cal = Calendar.current
        var day = cal.startOfDay(for: from)
        let lo = from.timeIntervalSince1970
        let hi = to.timeIntervalSince1970
        while day <= to {
            let url = dayDir(DayKey.key(day)).appendingPathComponent("battements.csv")
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                for line in text.split(separator: "\n").dropFirst() {
                    let p = line.split(separator: ",")
                    guard p.count >= 3, let t = Double(p[0]), t >= lo, t < hi, let rr = Double(p[1]) else { continue }
                    result.append((t, rr, p[2] == "1"))
                }
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        result.sort { $0.t < $1.t }
        return result
    }

    func episodeCount(dayKey: String) -> Int {
        let url = dayDir(dayKey).appendingPathComponent("reponses.csv")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return 0 }
        return max(0, text.split(separator: "\n").count - 1)
    }

    // MARK: Night cache

    private var nightsURL: URL { root.appendingPathComponent("nuits.json") }

    func loadNights() -> [String: NightSummary] {
        guard let data = try? Data(contentsOf: nightsURL),
              let list = try? JSONDecoder().decode([NightSummary].self, from: data) else { return [:] }
        var dict: [String: NightSummary] = [:]
        for n in list { dict[n.key] = n }
        return dict
    }

    private var daysURL: URL { root.appendingPathComponent("jours.json") }

    func loadDays() -> [String: DayLoad] {
        guard let data = try? Data(contentsOf: daysURL),
              let list = try? JSONDecoder().decode([DayLoad].self, from: data) else { return [:] }
        var dict: [String: DayLoad] = [:]
        for d in list { dict[d.key] = d }
        return dict
    }

    func saveDays(_ dict: [String: DayLoad]) {
        let list = dict.values.sorted { $0.key < $1.key }
        if let data = try? JSONEncoder().encode(list) { try? data.write(to: daysURL, options: .atomic) }
    }

    func saveNights(_ dict: [String: NightSummary]) {
        let list = dict.values.sorted { $0.key < $1.key }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(list) { try? data.write(to: nightsURL, options: .atomic) }
    }
}
