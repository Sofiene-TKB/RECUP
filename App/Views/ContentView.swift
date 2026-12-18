import SwiftUI

struct ContentView: View {
    @AppStorage("askedNotifications") private var askedNotifications = false

    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Aujourd'hui", systemImage: "heart.circle.fill") }
            TrendsView()
                .tabItem { Label("Tendances", systemImage: "chart.xyaxis.line") }
            TestsView()
                .tabItem { Label("Tests", systemImage: "figure.jumprope") }
            NavigationStack { CoachView() }
                .tabItem { Label("Coach", systemImage: "sparkles") }
            SettingsView()
                .tabItem { Label("Réglages", systemImage: "gearshape.fill") }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if !askedNotifications {
                SignalGuard.shared.requestPermission()
                askedNotifications = true
            }
        }
    }
}
