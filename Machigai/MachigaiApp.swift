import SwiftUI
import FirebaseCore

@main
struct MachigaiApp: App {
    @StateObject private var store = Store()

    init() {
        FirebaseApp.configure()
    }
    @StateObject private var settings = SettingsStore()
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(settings)
                .preferredColorScheme(.light) // light fixed (washi palette, v3 spec)
                .onAppear {
                    #if DEBUG
                    if !ProcessInfo.processInfo.arguments.contains("-nocon") { AdService.shared.configure() }
                    #else
                    AdService.shared.configure()
                    #endif
                    NotificationManager.schedule(settings: settings, store: store)
                }
                .onReceive(NotificationCenter.default.publisher(for: .machigaiRescheduleNotifications)) { _ in
                    NotificationManager.schedule(settings: settings, store: store)
                }
        }
    }
}
