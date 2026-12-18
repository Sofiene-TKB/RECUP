import SwiftUI

struct ContentView: View {
    @AppStorage("askedNotifications") private var askedNotifications = false

    var body: some View {
        OrbitHome()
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
