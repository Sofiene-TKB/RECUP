import Foundation
import UserNotifications

/// Signal-loss alerts.
///
/// The trick: alerts are scheduled IN ADVANCE and pushed back every time good data arrives.
/// If the data stops for any reason (belt slipped, dry skin, Bluetooth lost, empty battery,
/// app closed by iOS or by a SideStore refresh), nobody pushes them back, so they fire.
final class SignalGuard {
    static let shared = SignalGuard()

    static let lostID = "signal.perdu"
    static let deadID = "signal.mort"
    static let repeatID = "signal.rappel"
    static let pauseEndID = "signal.finpause"
    static let category = "SIGNAL"

    private let center = UNUserNotificationCenter.current()
    private var lastValid: Date?
    private var lastLostSchedule = Date.distantPast
    private var lastDeadSchedule = Date.distantPast
    private var lastRepeat: Date?

    var isPaused: Bool { Prefs.pausedUntil > Date().timeIntervalSince1970 }
    private var active: Bool { Prefs.monitoring && Prefs.deviceId != nil && !isPaused }

    func setup() {
        let p30 = UNNotificationAction(identifier: "PAUSE30", title: "Pause 30 min", options: [])
        let p60 = UNNotificationAction(identifier: "PAUSE60", title: "Pause 1 h", options: [])
        let cat = UNNotificationCategory(identifier: Self.category, actions: [p30, p60], intentIdentifiers: [], options: [])
        center.setNotificationCategories([cat])
    }

    func requestPermission() {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    // MARK: Events from the belt

    /// Clean heartbeats are arriving.
    func valid() {
        let now = Date()
        lastValid = now
        lastRepeat = nil
        guard active else { return }
        if now.timeIntervalSince(lastLostSchedule) > 15 {
            lastLostSchedule = now
            center.removePendingNotificationRequests(withIdentifiers: [Self.pauseEndID])
            scheduleLost()
        }
    }

    /// Any packet from the belt (even with bad contact): proves the app and Bluetooth are alive.
    func alive() {
        let now = Date()
        guard active else { return }
        if now.timeIntervalSince(lastDeadSchedule) > 30 {
            lastDeadSchedule = now
            schedule(Self.deadID,
                     title: "Surveillance interrompue",
                     body: "Aucune donnée depuis 5 minutes : ceinture déconnectée, pile vide ou app fermée. Ouvre Récup.",
                     after: 300)
        }
    }

    /// Packets arrive but without usable heartbeats: remind every 10 minutes.
    func invalidPacket() {
        guard active, let lv = lastValid else { return }
        let now = Date()
        let lostAt = lv.addingTimeInterval(Prefs.lostDelay)
        guard now > lostAt else { return }
        let ref = lastRepeat ?? lostAt
        if now.timeIntervalSince(ref) >= 600 {
            lastRepeat = now
            schedule(Self.repeatID,
                     title: "Toujours pas de signal",
                     body: "La ceinture ne capte toujours pas ton cœur. Humidifie les électrodes ou resserre la sangle.",
                     after: 1)
        }
    }

    /// Belt just connected: start the countdown even if no clean beat arrives.
    func connected() {
        if lastValid == nil { lastValid = Date() }
        guard active else { return }
        lastLostSchedule = Date()
        scheduleLost()
        lastDeadSchedule = .distantPast
        alive()
    }

    private func scheduleLost() {
        schedule(Self.lostID,
                 title: "Signal perdu",
                 body: "La ceinture ne capte plus ton cœur. Humidifie les électrodes ou resserre la sangle.",
                 after: Prefs.lostDelay)
    }

    // MARK: Pause / stop

    func pause(minutes: Int) {
        let seconds = Double(minutes) * 60
        Prefs.pausedUntil = Date().timeIntervalSince1970 + seconds
        center.removePendingNotificationRequests(withIdentifiers: [Self.lostID, Self.deadID, Self.repeatID])
        lastLostSchedule = .distantPast
        lastDeadSchedule = .distantPast
        guard Prefs.monitoring, Prefs.deviceId != nil else { return }
        schedule(Self.pauseEndID,
                 title: "Fin de la pause",
                 body: "Remets ta ceinture pour reprendre la surveillance.",
                 after: seconds + Prefs.lostDelay)
    }

    func resume() {
        Prefs.pausedUntil = 0
        center.removePendingNotificationRequests(withIdentifiers: [Self.pauseEndID])
        lastLostSchedule = .distantPast
        lastDeadSchedule = .distantPast
    }

    func stopAll() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.lostID, Self.deadID, Self.repeatID, Self.pauseEndID])
        lastLostSchedule = .distantPast
        lastDeadSchedule = .distantPast
    }

    func test() {
        schedule("test", title: "Test Récup", body: "Les notifications fonctionnent.", after: 3)
    }

    // MARK: Helpers

    func schedule(_ id: String, title: String, body: String, after seconds: Double, withActions: Bool = true) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        if withActions { c.categoryIdentifier = Self.category }
        c.interruptionLevel = .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: c, trigger: trigger)) { _ in }
    }
}

/// Reads the signature expiry date embedded by SideStore / Xcode and reminds you before it.
enum Provisioning {
    static let expiration: Date? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1),
              let start = text.range(of: "<?xml"),
              let end = text.range(of: "</plist>") else { return nil }
        let plistText = String(text[start.lowerBound..<end.upperBound])
        guard let plistData = plistText.data(using: .isoLatin1),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any]
        else { return nil }
        return plist["ExpirationDate"] as? Date
    }()

    static func scheduleReminders() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["expiration.2j", "expiration.6h"])
        guard let exp = expiration else { return }
        let reminders: [(String, Double, String)] = [
            ("expiration.2j", 48 * 3600, "dans 2 jours"),
            ("expiration.6h", 6 * 3600, "dans 6 heures"),
        ]
        for (id, before, when) in reminders {
            let delay = exp.addingTimeInterval(-before).timeIntervalSinceNow
            if delay > 60 {
                SignalGuard.shared.schedule(id,
                                            title: "Renouvelle Récup",
                                            body: "La signature de l'app expire \(when). Ouvre SideStore et touche « Refresh ».",
                                            after: delay,
                                            withActions: false)
            }
        }
    }
}
