import SwiftUI
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        SignalGuard.shared.setup()
        _ = PolarService.shared          // start Bluetooth right away (also when iOS relaunches us in background)
        Provisioning.scheduleReminders()
        LuxAppearance.apply()
        return true
    }

    // Show alerts even when the app is open
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    // "Pause 30 min" / "Pause 1 h" buttons on the alerts
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        switch response.actionIdentifier {
        case "PAUSE30": SignalGuard.shared.pause(minutes: 30)
        case "PAUSE60": SignalGuard.shared.pause(minutes: 60)
        default: break
        }
        completionHandler()
    }

    func applicationWillTerminate(_ application: UIApplication) {
        DataStore.shared.flush()
    }
}

@main
struct RecupApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var polar = PolarService.shared
    @StateObject private var engine = AnalysisEngine.shared
    @StateObject private var tests = TestStore.shared
    @StateObject private var recaps = RecapEngine.shared
    @StateObject private var logs = LogStore.shared
    @StateObject private var pedo = PedometerStore.shared
    @StateObject private var timeline = TimelineStore.shared
    @StateObject private var chat = ChatEngine.shared
    @StateObject private var journal = JournalStore.shared
    @StateObject private var sessions = SessionStore.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(polar)
                .environmentObject(engine)
                .environmentObject(tests)
                .environmentObject(recaps)
                .environmentObject(logs)
                .environmentObject(pedo)
                .environmentObject(timeline)
                .environmentObject(chat)
                .environmentObject(journal)
                .environmentObject(sessions)
                .tint(Theme.gold)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                engine.refresh()
                pedo.refresh()
                Backup.runIfDue()
                Provisioning.scheduleReminders()
            case .background:
                DataStore.shared.flush()
            default:
                break
            }
        }
    }
}


/// UIKit parts (navigation titles, lists) dressed like the rest: thin type, engraved small titles, smoked rows
enum LuxAppearance {
    static func apply() {
        let platinum = UIColor(red: 0.90, green: 0.90, blue: 0.91, alpha: 1)
        let silver = UIColor(red: 0.74, green: 0.76, blue: 0.79, alpha: 1)
        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        nav.largeTitleTextAttributes = [.font: UIFont.systemFont(ofSize: 32, weight: .thin), .foregroundColor: platinum, .kern: 0.5]
        nav.titleTextAttributes = [.font: UIFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: silver, .kern: 3.0]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().tintColor = UIColor(red: 0.80, green: 0.71, blue: 0.55, alpha: 1)
        // grouped list rows (settings, forms): smoked glass instead of grey
        UICollectionViewListCell.appearance().backgroundColor = UIColor(white: 0.09, alpha: 0.92)
        UITableViewCell.appearance().backgroundColor = UIColor(white: 0.09, alpha: 0.92)
        UISegmentedControl.appearance().selectedSegmentTintColor = UIColor(white: 0.78, alpha: 1)
        UISegmentedControl.appearance().setTitleTextAttributes([.foregroundColor: UIColor(white: 0.1, alpha: 1),
                                                                .font: UIFont.systemFont(ofSize: 13, weight: .medium)], for: .selected)
        UISegmentedControl.appearance().setTitleTextAttributes([.foregroundColor: silver,
                                                                .font: UIFont.systemFont(ofSize: 13, weight: .regular)], for: .normal)
    }
}
