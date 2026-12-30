import AppIntents

@MainActor
enum LyricsControl {
    // Set by the app at launch. iOS runs the intent in the app, never in the widget.
    static var refresh: (() async -> Void)?
}

// LiveActivityIntent lets iOS wake the app and renew the Live Activity from the Lock Screen;
// AudioPlaybackIntent lets it restart its silent audio there.
struct RefreshLyricsIntent: LiveActivityIntent, AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Start or Refresh Lyrics"
    static let description = IntentDescription("Starts Sing's Lock Screen lyrics, or restarts them if they froze.")

    @MainActor
    func perform() async throws -> some IntentResult {
        await LyricsControl.refresh?()
        return .result()
    }
}
