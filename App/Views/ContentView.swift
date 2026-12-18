import SwiftUI

struct ContentView: View {
    @AppStorage("askedNotifications") private var askedNotifications = false

    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Aujourd'hui", systemImage: "sun.max.fill") }
            HealthView()
                .tabItem { Label("Santé", systemImage: "heart.text.square.fill") }
            NavigationStack { CoachView() }
                .tabItem { Label("Coach", systemImage: "sparkles") }
            TestsView()
                .tabItem { Label("Tests", systemImage: "figure.jumprope") }
            AtelierView()
                .tabItem { Label("Atelier", systemImage: "dial.medium.fill") }
        }
        .preferredColorScheme(.dark)
        .font(.system(size: 16, weight: .light))
        .toggleStyle(LuxToggleStyle())
        .tint(Theme.gold)
        .onAppear {
            if !askedNotifications {
                SignalGuard.shared.requestPermission()
                askedNotifications = true
            }
            PedometerStore.shared.refresh()
        }
    }
}
