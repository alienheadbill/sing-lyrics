import SwiftUI

@main
struct SingApp: App {
    init() {
        // Set before any scene exists: iOS may launch the app only to run the Refresh button.
        LyricsControl.refresh = { await LyricsSyncEngine.shared.refresh() }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
