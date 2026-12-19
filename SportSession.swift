import Foundation
import CoreLocation
import CoreMotion
import SwiftUI
import UIKit

// MARK: - Sports

enum Sport: String, Codable, CaseIterable, Identifiable {
    case basket, course, football, pliometrie, musculation, velo, marche, autre
    var id: String { rawValue }

    var title: String {
        switch self {
        case .basket: return "Basket"
        case .course: return "Course"
        case .football: return "Football"
        case .pliometrie: return "Pliométrie"
        case .musculation: return "Musculation"
        case .velo: return "Vélo"
        case .marche: return "Marche"
        case .autre: return "Autre"
        }
    }
    var icon: String {
        switch self {
        case .basket: return "figure.basketball"
        case .course: return "figure.run"
        case .football: return "figure.soccer"
        case .pliometrie: return "figure.jumprope"
        case .musculation: return "dumbbell.fill"
        case .velo: return "figure.outdoor.cycle"
        case .marche: return "figure.walk"
        case .autre: return "figure.mixed.cardio"
        }
    }
    /// GPS makes sense for this sport (outdoors)
    var usesGPS: Bool { [.basket, .course, .football, .velo, .marche].contains(self) }
    /// Count jumps with the belt accelerometer
    var countsJumps: Bool { [.basket, .pliometrie, .football, .autre].contains(self) }
    /// Draw a court (needs calibration)
    var hasCourt: Bool { self == .basket }
    /// Speed above which a run counts as a sprint (m/s)
    var sprintSpeed: Double {
        switch self {
        case .basket: return 4.0
        case .football: return 5.5
        case .velo: return 12
        default: return 5.0
        }
    }
    /// Tag used in the journal / workouts
    var journalTag: String {
        switch self {
        case .basket: return "Basket"
        case .course: return "Course"
        case .football: return "Football"
        case .pliometrie: return "Pliométrie"
        case .musculation: return "Musculation haut"
        default: return title
        }
    }
}

// MARK: - Stored data

struct GeoPoint: Codable {
    var t: Double        // seconds since session start
    var lat: Double
    var lon: Double
    var acc: Double      // horizontal accuracy (m)
    var speed: Double    // m/s (−1 unknown)
}

/// Court calibration: two corners of the same long side line (28 m apart) and a point on the court to pick the side.
struct CourtCalibration: Codable {
    var a: CLLocationCoordinate2DCodable
    var b: CLLocationCoordinate2DCodable
    var side: Double            // +1 or −1
    var length: Double = 28     // FIBA
    var width: Double = 15

    /// Court coordinates in metres: x along the side line from corner A (0…28), y towards the inside (0…15)
    func project(lat: Double, lon: Double) -> CGPoint {
        let (bx, by) = Geo.local(lat: b.lat, lon: b.lon, origin: a)
        let (px, py) = Geo.local(lat: lat, lon: lon, origin: a)
        let len = max((bx * bx + by * by).squareRoot(), 1)
        let ux = bx / len, uy = by / len
        // scale measured distance to the real court length (the two GPS corners are never exactly 28 m apart)
        let k = length / len
        let x = (px * ux + py * uy) * k
        let y = (-px * uy + py * ux) * side * k
        return CGPoint(x: x, y: y)
    }
}

struct CLLocationCoordinate2DCodable: Codable {
    var lat: Double
    var lon: Double
}

struct SessionJump: Codable, Identifiable {
    var id = UUID()
    var t: Double              // seconds since start
    var height: Double         // m
    var contact: Double?       // s
    var lat: Double?
    var lon: Double?
}

struct SessionSprint: Codable, Identifiable {
    var id = UUID()
    var t: Double
    var duration: Double       // s
    var distance: Double       // m
    var maxSpeed: Double       // m/s
}

struct SportSession: Codable, Identifiable {
    var id = UUID()
    var sport: Sport
    var start: Date
    var end: Date
    var hrSamples: [Double] = []         // one per second (0 if missing)
    var kcal: Double = 0
    var azm: Double = 0
    var trimp: Double = 0
    var zoneSec: [Double] = [0, 0, 0, 0, 0]
    var distance: Double = 0             // m (GPS, or pedometer if no GPS)
    var steps: Int = 0
    var maxSpeed: Double = 0             // m/s
    var jumps: [SessionJump] = []
    var sprints: [SessionSprint] = []
    var accelerations: Int = 0           // hard accelerations (belt)
    var points: [GeoPoint] = []
    var court: CourtCalibration?
    var note: String = ""
    var belt: Bool?              // also recorded in the H10 memory
    var beltImported: Bool?      // heart rate replaced by the belt memory

    var duration: Double { end.timeIntervalSince(start) }
    var avgHR: Double? {
        let v = hrSamples.filter { $0 > 0 }
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }
    var maxHR: Double? { hrSamples.filter { $0 > 0 }.max() }
    var bestJump: Double? { jumps.map(\.height).max() }
    var avgJump: Double? { jumps.isEmpty ? nil : jumps.map(\.height).reduce(0, +) / Double(jumps.count) }
}

// MARK: - Heart-rate maths (one sample = one second)

enum SportMath {
    static func add(hr: Double, to s: inout SportSession) {
        s.hrSamples.append(hr)
        guard hr > 0 else { return }
        let rhr = Prefs.lastRHR
        let ratio = (hr - rhr) / max(Prefs.hrMax - rhr, 40)
        s.kcal += Analysis.keytel(hr: hr, mass: Prefs.massKg, age: Double(Prefs.age), female: Prefs.female) / 60
        if ratio >= 0.85 { s.azm += 2.0 / 60 } else if ratio >= 0.4 { s.azm += 1.0 / 60 }
        let r = max(0, min(1, ratio))
        s.trimp += r * 0.64 * exp((Prefs.female ? 1.67 : 1.92) * r) / 60
        let zone: Int
        switch ratio {
        case ..<0.5: zone = 0
        case ..<0.6: zone = 1
        case ..<0.7: zone = 2
        case ..<0.8: zone = 3
        default: zone = 4
        }
        s.zoneSec[zone] += 1
    }

    /// Replaces the live heart rate by the belt memory recording (no gaps when the phone was out of range)
    static func applyBelt(_ hr: [Double], interval: Double, to s: inout SportSession) {
        let step = max(1, Int(interval.rounded()))
        let live = s.hrSamples.filter { $0 > 0 }.count
        let recorded = hr.filter { $0 > 0 }.count * step
        guard recorded >= live / 2, recorded > 0 else { return }   // belt data clearly incomplete: keep live data
        // the belt may have kept recording after the end (stopped only at the next connection)
        let keep = min(hr.count, Int(s.duration / Double(step)) + 1)
        let hr = Array(hr.prefix(keep))
        s.hrSamples = []
        s.kcal = 0; s.azm = 0; s.trimp = 0; s.zoneSec = [0, 0, 0, 0, 0]
        for v in hr { for _ in 0..<step { add(hr: v, to: &s) } }
        s.beltImported = true
    }
}

// MARK: - Store

final class SessionStore: ObservableObject {
    static let shared = SessionStore()
    @Published private(set) var sessions: [SportSession] = []
    private var url: URL { DataStore.shared.root.appendingPathComponent("sports.json") }

    private init() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: url), let list = try? dec.decode([SportSession].self, from: data) {
            sessions = list.sorted { $0.start > $1.start }
        }
    }

    private func save() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(sessions) { try? data.write(to: url, options: .atomic) }
    }

    func add(_ s: SportSession) {
        sessions.insert(s, at: 0)
        save()
    }

    func update(_ s: SportSession) {
        if let i = sessions.firstIndex(where: { $0.id == s.id }) { sessions[i] = s; save() }
    }

    func delete(_ s: SportSession) {
        sessions.removeAll { $0.id == s.id }
        save()
    }

    /// True while a session is being recorded (the belt must not be read then)
    var recordingActive = false
    @Published var beltStatus: String?

    /// Imports the belt memory into the last session that was recorded in it and not imported yet
    @MainActor
    func fetchPendingFromBelt() async {
        guard !recordingActive,
              let target = sessions.first(where: { $0.belt == true && $0.beltImported != true }) else { return }
        beltStatus = "Lecture de la ceinture…"
        guard let rec = await PolarService.shared.fetchBeltRecording() else {
            beltStatus = "Ceinture hors de portée : la séance sera complétée à la prochaine connexion."
            return
        }
        var s = target
        SportMath.applyBelt(rec.hr, interval: rec.interval, to: &s)
        if s.beltImported != true { s.beltImported = true }   // nothing better on the belt: stop asking
        update(s)
        beltStatus = "Séance complétée avec la mémoire de la ceinture."
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func sessions(onDay key: String) -> [SportSession] {
        sessions.filter { DayKey.key($0.start) == key }
    }
}

// MARK: - Geometry helpers

enum Geo {
    /// Local east/north metres relative to an origin (equirectangular, fine at court scale)
    static func local(lat: Double, lon: Double, origin: CLLocationCoordinate2DCodable) -> (Double, Double) {
        let r = 6_371_000.0
        let x = (lon - origin.lon) * .pi / 180 * r * cos(origin.lat * .pi / 180)
        let y = (lat - origin.lat) * .pi / 180 * r
        return (x, y)
    }

    static func distance(_ p: GeoPoint, _ q: GeoPoint) -> Double {
        let (x, y) = local(lat: q.lat, lon: q.lon, origin: .init(lat: p.lat, lon: p.lon))
        return (x * x + y * y).squareRoot()
    }
}

// MARK: - Live recorder

@MainActor
final class SportRecorder: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var sport: Sport = .basket
    @Published var running = false
    @Published var paused = false
    @Published var elapsed: Double = 0
    @Published var session: SportSession?
    @Published var lastJump: SessionJump?
    @Published var gpsAccuracy: Double?
    @Published var speed: Double = 0
    @Published var locationDenied = false
    @Published var calibration: CourtCalibration?
    @Published var calibStep = 0                 // 0 none, 1 corner A saved, 2 corner B saved
    @Published var lastFix: CLLocation?
    @Published var useBelt = true                // also record in the H10 memory
    @Published var beltRecording = false

    private let lm = CLLocationManager()
    private let pedometer = CMPedometer()
    private let jumpDetector = JumpDetector()
    private var timer: Timer?
    private var startDate = Date()
    private var pausedTotal: Double = 0
    private var pauseStart: Date?
    private var calibA: CLLocationCoordinate2DCodable?
    private var calibB: CLLocationCoordinate2DCodable?
    // sprint detection
    private var sprintStart: Double?
    private var sprintDist: Double = 0
    private var sprintMax: Double = 0

    override init() {
        super.init()
        lm.delegate = self
        lm.desiredAccuracy = kCLLocationAccuracyBest
        lm.activityType = .fitness
        lm.distanceFilter = kCLDistanceFilterNone
    }

    // MARK: Location permission & warm-up (lets the GPS settle before starting)

    func prepare() {
        guard sport.usesGPS else { return }
        let status = lm.authorizationStatus
        if status == .notDetermined { lm.requestWhenInUseAuthorization() }
        if status == .denied || status == .restricted { locationDenied = true }
        lm.startUpdatingLocation()
    }

    func stopWarmup() {
        if !running { lm.stopUpdatingLocation() }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        Task { @MainActor in
            self.locationDenied = (s == .denied || s == .restricted)
            if s == .authorizedWhenInUse || s == .authorizedAlways { manager.startUpdatingLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            for l in locations { self.handle(l) }
        }
    }

    // MARK: Court calibration

    func markCorner() {
        guard let f = lastFix, f.horizontalAccuracy > 0, f.horizontalAccuracy < 25 else { return }
        let c = CLLocationCoordinate2DCodable(lat: f.coordinate.latitude, lon: f.coordinate.longitude)
        if calibStep == 0 { calibA = c; calibStep = 1 }
        else if calibStep == 1 { calibB = c; calibStep = 2 }
        else if calibStep == 2, let a = calibA, let b = calibB {
            // the third point is anywhere on the court: its side of line AB gives the orientation
            let (bx, by) = Geo.local(lat: b.lat, lon: b.lon, origin: a)
            let (px, py) = Geo.local(lat: c.lat, lon: c.lon, origin: a)
            let cross = bx * py - by * px
            calibration = CourtCalibration(a: a, b: b, side: cross >= 0 ? 1 : -1)
            calibStep = 3
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func resetCalibration() {
        calibA = nil; calibB = nil; calibration = nil; calibStep = 0
    }

    // MARK: Session

    func start(polar: PolarService) {
        startDate = Date()
        pausedTotal = 0
        elapsed = 0
        session = SportSession(sport: sport, start: startDate, end: startDate, court: calibration)
        running = true
        SessionStore.shared.recordingActive = true
        if useBelt && polar.beltRecordingReady {
            let exId = "recup-" + String(Int(startDate.timeIntervalSince1970))
            Task { @MainActor in
                // an older session still waiting for its belt data is given up (the belt keeps one exercise)
                for var old in SessionStore.shared.sessions where old.belt == true && old.beltImported != true {
                    old.beltImported = false
                    old.belt = false
                    SessionStore.shared.update(old)
                }
                let ok = await polar.startBeltRecording(exerciseId: exId)
                self.beltRecording = ok
                self.session?.belt = ok
            }
        }
        paused = false
        UIApplication.shared.isIdleTimerDisabled = true
        if sport.usesGPS {
            lm.allowsBackgroundLocationUpdates = true
            lm.showsBackgroundLocationIndicator = true
            lm.pausesLocationUpdatesAutomatically = false
            lm.startUpdatingLocation()
        }
        if CMPedometer.isStepCountingAvailable() {
            pedometer.startUpdates(from: startDate) { [weak self] data, _ in
                guard let data else { return }
                let steps = data.numberOfSteps.intValue
                let dist = data.distance?.doubleValue
                Task { @MainActor in
                    guard let self, self.session != nil else { return }
                    self.session?.steps = steps
                    if self.session?.points.count ?? 0 < 5, let d = dist { self.session?.distance = d }
                }
            }
        }
        if sport.countsJumps {
            jumpDetector.reset()
            jumpDetector.onJump = { [weak self] j in
                Task { @MainActor in self?.addJump(j) }
            }
            polar.setHighRate(true)
            let detector = jumpDetector
            let peaks = AccelPeaks()
            peaks.onPeak = { [weak self] t in
                Task { @MainActor in self?.addAcceleration(t: t) }
            }
            polar.accListener = { t, x, y, z in
                detector.add(t: t, x: x, y: y, z: z)
                peaks.add(t: t, x: x, y: y, z: z)
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick(polar: polar) }
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func togglePause() {
        if paused {
            if let p = pauseStart { pausedTotal += Date().timeIntervalSince(p) }
            pauseStart = nil
            paused = false
        } else {
            pauseStart = Date()
            paused = true
        }
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    func stop(polar: PolarService) -> SportSession? {
        timer?.invalidate(); timer = nil
        pedometer.stopUpdates()
        lm.stopUpdatingLocation()
        lm.allowsBackgroundLocationUpdates = false
        if sport.countsJumps {
            polar.accListener = nil
            polar.setHighRate(false)
        }
        UIApplication.shared.isIdleTimerDisabled = false
        running = false
        SessionStore.shared.recordingActive = false
        closeSprint()
        guard var s = session else { return nil }
        s.end = Date()
        session = nil
        guard s.duration >= 30 else {
            if s.belt == true { Task { _ = await polar.stopBeltRecording() } }
            beltRecording = false
            return nil
        }
        SessionStore.shared.add(s)
        // also appears in the activity log, the timeline and the coach's context
        let minutes = (s.duration / 60).rounded()
        LogStore.shared.add(LogEntry(type: .activity, date: s.start, values: ["min": minutes, "kcal": s.kcal.rounded()], note: s.sport.title))
        var detail = "\(Int(minutes)) min · \(Int(s.kcal)) kcal"
        if !s.jumps.isEmpty, let b = s.bestJump { detail += " · \(s.jumps.count) sauts (max \(Int(b * 100)) cm)" }
        if s.distance > 50 { detail += String(format: " · %.2f km", s.distance / 1000) }
        TimelineStore.shared.add(TimelineEvent(kind: .workout, date: s.start, title: s.sport.title, detail: detail))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if s.belt == true {
            beltRecording = false
            Task { @MainActor in
                _ = await polar.stopBeltRecording()
                await SessionStore.shared.fetchPendingFromBelt()
            }
        }
        return s
    }

    private func tick(polar: PolarService) {
        guard running, var s = session else { return }
        let pausedNow = pauseStart.map { Date().timeIntervalSince($0) } ?? 0
        elapsed = Date().timeIntervalSince(startDate) - pausedTotal - pausedNow
        guard !paused else { return }
        let hr = Double(polar.currentHR ?? 0)
        SportMath.add(hr: hr, to: &s)
        session = s
    }

    private func handle(_ l: CLLocation) {
        lastFix = l
        gpsAccuracy = l.horizontalAccuracy > 0 ? l.horizontalAccuracy : nil
        guard running, !paused, var s = session else { return }
        guard l.horizontalAccuracy > 0, l.horizontalAccuracy <= 20 else { return }
        let t = l.timestamp.timeIntervalSince(startDate) - pausedTotal
        let p = GeoPoint(t: t, lat: l.coordinate.latitude, lon: l.coordinate.longitude, acc: l.horizontalAccuracy, speed: l.speed)
        var stepDist = 0.0
        if let last = s.points.last {
            let d = Geo.distance(last, p)
            let dt = max(p.t - last.t, 0.2)
            // ignore GPS jumps faster than a human sprint (or a bike)
            let limit = sport == .velo ? 25.0 : 11.0
            if d / dt > limit { return }
            // ignore jitter while standing still
            if d >= min(2.0, l.horizontalAccuracy * 0.4) { stepDist = d; s.distance += d }
        } else {
            s.distance = 0
        }
        let v = l.speed >= 0 ? l.speed : 0
        speed = v
        if v > s.maxSpeed, v < (sport == .velo ? 25 : 11) { s.maxSpeed = v }
        s.points.append(p)
        session = s
        // sprints
        if v >= sport.sprintSpeed {
            if sprintStart == nil { sprintStart = t; sprintDist = 0; sprintMax = 0 }
            sprintDist += stepDist
            sprintMax = max(sprintMax, v)
        } else {
            closeSprint(at: t)
        }
    }

    private func closeSprint(at t: Double? = nil) {
        guard let st = sprintStart else { return }
        let end = t ?? elapsed
        let dur = end - st
        if dur >= 1.5, sprintDist >= 8 {
            session?.sprints.append(SessionSprint(t: st, duration: dur, distance: sprintDist, maxSpeed: sprintMax))
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
        sprintStart = nil
    }

    private func addJump(_ j: JumpDetector.Jump) {
        guard running, !paused else { return }
        var sj = SessionJump(t: elapsed, height: j.height, contact: j.contact)
        if let f = lastFix, f.horizontalAccuracy > 0, f.horizontalAccuracy < 25 {
            sj.lat = f.coordinate.latitude
            sj.lon = f.coordinate.longitude
        }
        session?.jumps.append(sj)
        lastJump = sj
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }

    private func addAcceleration(t: Double) {
        guard running, !paused else { return }
        session?.accelerations += 1
    }
}

/// Hard push-offs and brakes: total acceleration over 2.5 g, at most one every 1.5 s.
/// Landings of detected jumps also exceed 2.5 g, so peaks within 0.4 s after a free fall are ignored.
final class AccelPeaks {
    var onPeak: ((Double) -> Void)?
    private var last: Double = -10
    private var lastLow: Double = -10
    func add(t: Double, x: Double, y: Double, z: Double) {
        let mag = (x * x + y * y + z * z).squareRoot()
        if mag < 400 { lastLow = t }
        if mag > 2500, t - last > 1.5, t - lastLow > 0.4 {
            last = t
            onPeak?(t)
        }
    }
}
