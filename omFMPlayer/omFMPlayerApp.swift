import SwiftUI

@main
struct omFMPlayerApp: App {
    @AppStorage("appearance") private var appearance = AppearanceMode.system.rawValue

    init() {
        // UI tests start from a known state without changing normal launches.
        if ProcessInfo.processInfo.arguments.contains("--uitesting-reset") {
            UserDefaults.standard.removeObject(forKey: "appearance")
            UserDefaults.standard.removeObject(forKey: "lastStationID")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(RadioPlayer.shared)
                .preferredColorScheme((AppearanceMode(rawValue: appearance) ?? .system).colorScheme)
        }
    }
}
