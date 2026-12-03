import SwiftUI

@main
struct PouleApp: App {
    var body: some Scene {
        WindowGroup {
            AppShell(start: AppTab.vanStart(UserDefaults.standard.string(forKey: "pouleTab")))
        }
    }
}
