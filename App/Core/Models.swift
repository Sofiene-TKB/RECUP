import Foundation

// MARK: - Minute record (one line per minute of data)

struct MinuteRecord: Identifiable {
    var t: Double              // epoch seconds, start of the minute
    var hr: Double?            // mean heart rate from valid beats
    var ssd: Double = 0        // sum of squared successive RR differences (ms²)
    var nd: Int = 0            // number of successive differences
    var beats: Int = 0         // beats received
    var validBeats: Int = 0    // beats that passed the artifact filter
    var act: Double?           // activity: mean |magnitude - mean| of acceleration (mG)
    var gx: Double?            // mean gravity direction (normalized)
    var gy: Double?
    var gz: Double?
    var br: Double?            // breaths per minute (accelerometer), when still

    var id: Double { t }
    var date: Date { Date(timeIntervalSince1970: t) }
    var rmssd: Double? { nd >= 10 ? (ssd / Double(nd)).squareRoot() : nil }
    var validFrac: Double { beats > 0 ? Double(validBeats) / Double(beats) : 0 }

    static let csvHeader = "t,hr,ssd,nd,beats,valid,act,gx,gy,gz,resp"

    func csvLine() -> String {
        func f(_ v: Double?, _ digits: Int) -> String {
            guard let v = v, v.isFinite else { return "" }
            return String(format: "%.\(digits)f", v)
        }
        return [String(Int(t)), f(hr, 2), f(ssd, 1), String(nd), String(beats), String(validBeats),
                f(act, 2), f(gx, 4), f(gy, 4), f(gz, 4), f(br, 1)].joined(separator: ",")
    }

    static func parse(_ line: Substring) -> MinuteRecord? {
        let p = line.split(separator: ",", omittingEmptySubsequences: false)
        guard p.count >= 10, let t = Double(p[0]) else { return nil }
        var m = MinuteRecord(t: t)
        m.hr = Double(p[1])
        m.ssd = Double(p[2]) ?? 0
        m.nd = Int(p[3]) ?? 0
        m.beats = Int(p[4]) ?? 0
        m.validBeats = Int(p[5]) ?? 0
        m.act = Double(p[6])
        m.gx = Double(p[7])
        m.gy = Double(p[8])
        m.gz = Double(p[9])
        if p.count >= 11 { m.br = Double(p[10]) }
        return m
    }
}

// MARK: - Night summary

struct NightSummary: Codable, Identifiable {
    var key: String            // yyyy-MM-dd of the morning you woke up
    var found: Bool
    var start: Double = 0
    var end: Double = 0
    var asleepMin: Int = 0
    var awakeMin: Int = 0
    var missingMin: Int = 0
    var rmssd: Double? = nil
    var rhr: Double? = nil
    var avgHr: Double? = nil
    var quality: Double = 0
    // v3: stages, sleep score, breathing
    var v: Int? = nil
    var deepMin: Int? = nil
    var remMin: Int? = nil
    var lightMin: Int? = nil
    var hypno: String? = nil        // one letter per minute: W éveil, L léger, D profond, R paradoxal, - inconnu
    var sleepScore: Int? = nil
    var resp: Double? = nil         // breaths/min during sleep
    var respSource: String? = nil
    var wakeBouts: Int? = nil

    var id: String { key }
    var date: Date { DayKey.date(key) ?? Date() }
    var startDate: Date { Date(timeIntervalSince1970: start) }
    var endDate: Date { Date(timeIntervalSince1970: end) }
    var sleepHours: Double { Double(asleepMin + missingMin) / 60.0 }
    var lnRmssd: Double? { rmssd.map { log($0) } }
}

// MARK: - Scores

struct Readiness {
    var key: String
    var score: Int
    var calibrating: Bool
    var nightsUsed: Int
    var hrvDeltaPct: Double?   // % vs personal baseline
    var rhrDelta: Double?      // bpm vs personal baseline
    var sleepHours: Double

    var label: String {
        if score >= 65 { return "Bien récupéré" }
        if score >= 30 { return "Normal" }
        return "Fatigue"
    }
}

struct Resilience {
    var reactivity: Int     // -1, 0, +1
    var effort: Int
    var sleep: Int
    var loadRatio: Double?

    var label: String {
        let total = reactivity + effort + sleep
        if total >= 2 { return "Optimal" }
        if total <= -1 { return "Faible" }
        return "Équilibré"
    }
}

struct DayLoad: Codable, Identifiable {
    var key: String
    var trimp: Double
    var activeMin: Int
    var episodes: Int
    var wearMin: Int = 0
    var respRest: Double? = nil      // median breathing rate at rest during the day
    var v: Int? = nil
    // v4: energy, zones, workouts, heart rate
    var kcal: Double? = nil
    var azm: Int? = nil              // active zone minutes (1 per min in fat burn, 2 in cardio/peak)
    var zoneMin: [Int]? = nil        // minutes in fat burn, cardio, peak
    var workouts: [Workout]? = nil
    var hrAvg: Double? = nil
    var hrMin: Double? = nil
    var hrMax: Double? = nil
    var accActiveHours: Int? = nil   // hours 9–17 with movement (when the iPhone did not count steps)
    // v5 (NOOP-inspired)
    var effort: Double? = nil        // 0–100 logarithmic cardiovascular load (Edwards-style zones on %HRR)
    var stressHourly: [Double]? = nil   // Baevsky stress index per hour (−1 = no data)
    var stressDay: Double? = nil     // median daytime stress index
    var id: String { key }
    var date: Date { DayKey.date(key) ?? Date() }
}

struct Workout: Codable, Identifiable {
    var id = UUID()
    var start: Double
    var end: Double
    var avgHr: Double
    var maxHr: Double
    var kcal: Double
    var azm: Int
    var trimp: Double
    var hrr1: Double? = nil          // heart-rate drop 1 / 2 / 5 min after the end
    var hrr2: Double? = nil
    var hrr5: Double? = nil
    var zones: [Int]? = nil          // minutes in 5 zones (50/60/70/80/90 % of HR reserve)
    var minutes: Int { Int(((end - start) / 60).rounded()) }
    var key: String { String(Int(start / 60)) }
    var startDate: Date { Date(timeIntervalSince1970: start) }
}

func sleepScoreLabel(_ s: Int) -> String {
    if s >= 80 { return "Excellent" }
    if s >= 65 { return "Réparateur" }
    if s >= 50 { return "Moyen" }
    return "Peu réparateur"
}

struct ScorePoint: Identifiable {
    var key: String
    var score: Int
    var id: String { key }
    var date: Date { DayKey.date(key) ?? Date() }
}

// MARK: - Small vector type

struct Vec3 {
    var x: Double
    var y: Double
    var z: Double
    var length: Double { (x * x + y * y + z * z).squareRoot() }
    var normalized: Vec3 {
        let l = length
        return l > 0 ? Vec3(x: x / l, y: y / l, z: z / l) : self
    }
    func dot(_ o: Vec3) -> Double { x * o.x + y * o.y + z * o.z }
}

// MARK: - Day keys

enum DayKey {
    static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static func key(_ d: Date) -> String { formatter.string(from: d) }
    static func date(_ k: String) -> Date? { formatter.date(from: k) }
}

// MARK: - Preferences (UserDefaults)

enum Prefs {
    private static var d: UserDefaults { UserDefaults.standard }

    static var deviceId: String? {
        get { d.string(forKey: "deviceId") }
        set { d.set(newValue, forKey: "deviceId") }
    }
    static var deviceName: String? {
        get { d.string(forKey: "deviceName") }
        set { d.set(newValue, forKey: "deviceName") }
    }
    static var monitoring: Bool {
        get { d.object(forKey: "monitoring") as? Bool ?? true }
        set { d.set(newValue, forKey: "monitoring") }
    }
    static var lostDelay: Double {
        get { d.object(forKey: "lostDelay") as? Double ?? 60 }
        set { d.set(newValue, forKey: "lostDelay") }
    }
    static var accEnabled: Bool {
        get { d.object(forKey: "accEnabled") as? Bool ?? true }
        set { d.set(newValue, forKey: "accEnabled") }
    }
    static var stressAlerts: Bool {
        get { d.object(forKey: "stressAlerts") as? Bool ?? true }
        set { d.set(newValue, forKey: "stressAlerts") }
    }
    static var pausedUntil: Double {
        get { d.double(forKey: "pausedUntil") }
        set { d.set(newValue, forKey: "pausedUntil") }
    }
    static var age: Int {
        get { d.object(forKey: "age") as? Int ?? 25 }
        set { d.set(newValue, forKey: "age") }
    }
    static var female: Bool {
        get { (d.string(forKey: "sex") ?? "m") == "f" }
    }
    static var hrMax: Double {
        let manual = d.bool(forKey: "hrMaxManualOn")
        let value = d.integer(forKey: "hrMaxManual")
        if manual && value > 100 { return Double(value) }
        return 208.0 - 0.7 * Double(age)
    }
    static var sleepTarget: Double {
        get { d.object(forKey: "sleepTarget") as? Double ?? 8 }
        set { d.set(newValue, forKey: "sleepTarget") }
    }
    // Body measurements (for the force-velocity profiles)
    static var massKg: Double {
        get { d.object(forKey: "massKg") as? Double ?? 70 }
        set { d.set(newValue, forKey: "massKg") }
    }
    static var heightCm: Double {
        get { d.object(forKey: "heightCm") as? Double ?? 178 }
        set { d.set(newValue, forKey: "heightCm") }
    }
    /// Leg length: great trochanter (hip bone) to the tip of the toes, foot extended
    static var legCm: Double {
        get { d.object(forKey: "legCm") as? Double ?? 100 }
        set { d.set(newValue, forKey: "legCm") }
    }
    /// Height of the great trochanter above the ground in the 90° squat position
    static var squatCm: Double {
        get { d.object(forKey: "squatCm") as? Double ?? 58 }
        set { d.set(newValue, forKey: "squatCm") }
    }
    // Goals and alerts
    static var stepGoal: Int {
        get { d.object(forKey: "stepGoal") as? Int ?? 10000 }
        set { d.set(newValue, forKey: "stepGoal") }
    }
    static var azmGoal: Int {
        get { d.object(forKey: "azmGoal") as? Int ?? 150 }
        set { d.set(newValue, forKey: "azmGoal") }
    }
    static var exerciseDaysGoal: Int {
        get { d.object(forKey: "exerciseDaysGoal") as? Int ?? 5 }
        set { d.set(newValue, forKey: "exerciseDaysGoal") }
    }
    static var waterGoal: Double {
        get { d.object(forKey: "waterGoal") as? Double ?? 2000 }
        set { d.set(newValue, forKey: "waterGoal") }
    }
    static var bedtime: Double {       // minutes after midnight
        get { d.object(forKey: "bedtime") as? Double ?? 22 * 60 + 30 }
        set { d.set(newValue, forKey: "bedtime") }
    }
    static var wakeTime: Double {
        get { d.object(forKey: "wakeTime") as? Double ?? 7 * 60 }
        set { d.set(newValue, forKey: "wakeTime") }
    }
    static var highHRAlert: Bool {
        get { d.object(forKey: "highHRAlert") as? Bool ?? true }
        set { d.set(newValue, forKey: "highHRAlert") }
    }
    static var highHR: Int {
        get { d.object(forKey: "highHR") as? Int ?? 120 }
        set { d.set(newValue, forKey: "highHR") }
    }
    static var lowHRAlert: Bool {
        get { d.object(forKey: "lowHRAlert") as? Bool ?? false }
        set { d.set(newValue, forKey: "lowHRAlert") }
    }
    static var lowHR: Int {
        get { d.object(forKey: "lowHR") as? Int ?? 38 }
        set { d.set(newValue, forKey: "lowHR") }
    }
    /// Resting metabolism (Mifflin-St Jeor), kcal per day
    static var bmr: Double {
        10 * massKg + 6.25 * heightCm - 5 * Double(age) + (female ? -161 : 5)
    }

    /// Push-off distance in metres
    static var hPO: Double { max(0.15, (legCm - squatCm) / 100) }
    // Values learned by the analysis, used by the live detectors
    static var lastRHR: Double {
        get { d.object(forKey: "lastRHR") as? Double ?? 60 }
        set { d.set(newValue, forKey: "lastRHR") }
    }
    static var lastNightRMSSD: Double? {
        get { d.object(forKey: "lastNightRMSSD") as? Double }
        set { d.set(newValue, forKey: "lastNightRMSSD") }
    }
    static var uprightRef: Vec3? {
        get {
            guard let a = d.array(forKey: "uprightRef") as? [Double], a.count == 3 else { return nil }
            return Vec3(x: a[0], y: a[1], z: a[2])
        }
        set {
            if let v = newValue { d.set([v.x, v.y, v.z], forKey: "uprightRef") } else { d.removeObject(forKey: "uprightRef") }
        }
    }
    static var backupBookmark: Data? {
        get { d.data(forKey: "backupBookmark") }
        set { d.set(newValue, forKey: "backupBookmark") }
    }
    static var lastBackup: Double {
        get { d.double(forKey: "lastBackup") }
        set { d.set(newValue, forKey: "lastBackup") }
    }
}

struct PrefsSnapshot {
    var hrMax: Double
    var female: Bool
    var sleepTarget: Double
    var mass: Double = 70
    var age: Double = 25
    var bmr: Double = 1700

    static func current() -> PrefsSnapshot {
        PrefsSnapshot(hrMax: Prefs.hrMax, female: Prefs.female, sleepTarget: Prefs.sleepTarget,
                      mass: Prefs.massKg, age: Double(Prefs.age), bmr: Prefs.bmr)
    }
}
