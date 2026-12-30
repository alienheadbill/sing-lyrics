import AppIntents

// Also makes the action available to the Action button and to "When Spotify opens" automations.
struct SingShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: RefreshLyricsIntent(),
                    phrases: ["Start \(.applicationName) lyrics", "Refresh \(.applicationName) lyrics"],
                    shortTitle: "Start Lyrics", systemImageName: "music.mic")
    }
}
