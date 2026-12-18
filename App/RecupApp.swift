import SwiftUI
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        SignalGuard.shared.setup()
        _ = PolarService.shared          // start Bluetooth right away (also when iOS relaunches us in background)
        Provisioning.scheduleReminders()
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

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(polar)
                .environmentObject(engine)
                .environmentObject(tests)
                .environmentObject(recaps)
                .tint(Theme.recovery)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                engine.refresh()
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
