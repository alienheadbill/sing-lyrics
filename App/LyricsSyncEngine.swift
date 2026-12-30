import Combine
import ActivityKit
import Foundation
import WidgetKit

@MainActor
final class LyricsSyncEngine: ObservableObject {
    typealias Content = KaraokeAttributes.ContentState

    enum State {
        case stopped(String)
        case idle
        case track(SpotifyTrack)
        case limited(Date)
        case unavailable(String)
    }

    @Published private(set) var state: State = .stopped("Tap Start to see lyrics.")
    @Published private(set) var content = Content()
    @Published var delay = UserDefaults.standard.integer(forKey: "delayTenths") {
        didSet {
            UserDefaults.standard.set(delay, forKey: "delayTenths")
            render()
        }
    }

    @Published var theme = LyricsSyncEngine.savedTheme {
        didSet {
            guard theme != oldValue else { return }
            UserDefaults.standard.set(try? JSONEncoder().encode(theme), forKey: Self.themeKey)
            // A color picker changes many times a second; iOS throttles chatty Live Activities.
            themeTask?.cancel()
            themeTask = Task {
                try? await Task.sleep(for: .seconds(0.4))
                if !Task.isCancelled { render() }
            }
        }
    }
    @Published var stayAwake = UserDefaults.standard.bool(forKey: "stayAwake") {
        didSet {
            UserDefaults.standard.set(stayAwake, forKey: "stayAwake")
            awake.set(stayAwake && isRunning)
        }
    }
    @Published private(set) var art: SongArt?

    static let shared = LyricsSyncEngine()
    private static let themeKey = "lyricsTheme"
    private static var savedTheme: LyricsTheme {
        UserDefaults.standard.data(forKey: themeKey)
            .flatMap { try? JSONDecoder().decode(LyricsTheme.self, from: $0) } ?? LyricsTheme()
    }

    private let audio = BackgroundAudio()
    private let awake = StayAwake()
    private let log = SyncLog.shared
    private var themeTask: Task<Void, Never>?
    private var artTask: Task<Void, Never>?
    private var pending: ActivityContent<Content>?
    private var pump: Task<Void, Never>?
    private var staleDate = Date.distantFuture
    private var lastPoll = Date.distantPast
    private var expectedPoll = Date.distantFuture
    private var activity: Activity<KaraokeAttributes>?
    private var monitor: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?
    private var lineTask: Task<Void, Never>?
    private var cache: [String: [LyricLine]] = [:]
    private var lastPublished: LyricsSnapshot?
    private var snapshotCleared = false

    private var isRunning: Bool {
        if case .stopped = state { return false }
        return true
    }

    private init() {
        if let until = SpotifyClient.retryAfter {
            state = .stopped(SpotifyError.limited(until).localizedDescription)
        }
    }

    var statusMessage: String {
        switch state {
        case .stopped(let message), .unavailable(let message): return message
        case .limited(let until): return SpotifyError.limited(until).localizedDescription
        case .idle: return "Paused · Waiting for a song on Spotify"
        case .track(let track):
            if cache[track.id] == nil {
                return lyricsTask == nil ? "Couldn't load lyrics. Retrying…" : "Finding lyrics…"
            }
            return track.clock.isPlaying ? "Playing" : "Paused"
        }
    }

    func start() {
        guard !isRunning else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            stop("Enable Live Activities for Sing in Settings.")
            return
        }
        audio.start()
        awake.set(stayAwake)
        guard openActivity() else {
            stop("Couldn't start the Live Activity. Open Sing and tap Start.")
            return
        }
        log.add("Started")
        state = .idle
        render()
        beginPolling()
    }

    // The Lock Screen button and Shortcuts land here, sometimes in a freshly launched app.
    func refresh() async {
        log.add("Refresh requested (audio \(audio.isRunning ? "on" : "off"), last check \(secondsSincePoll))")
        let asked = Date()
        if isRunning {
            audio.ensureRunning()
            // A new Live Activity also starts a new eight hours.
            _ = openActivity()
            push()
            beginPolling()
        } else {
            start()
        }
        // iOS only keeps a woken app alive while the button's action runs, so wait for fresh data.
        while isRunning, lastPoll < asked, Date().timeIntervalSince(asked) < 6 {
            try? await Task.sleep(for: .seconds(0.2))
        }
        await pump?.value
    }

    // Called when the app comes to the front.
    func resume() {
        if isRunning {
            audio.ensureRunning()
            beginPolling()
            push()
        } else if !Activity<KaraokeAttributes>.activities.isEmpty {
            log.add("Sing had been closed by iOS; picking up again")
            start()
        }
    }

    private var secondsSincePoll: String {
        lastPoll == .distantPast ? "never" : "\(Int(Date().timeIntervalSince(lastPoll))) s ago"
    }

    private func openActivity() -> Bool {
        let old = Activity<KaraokeAttributes>.activities
        do {
            let live = try Activity.request(attributes: KaraokeAttributes(),
                                            content: ActivityContent(state: content, staleDate: nil))
            monitor?.cancel()
            pump?.cancel()
            pump = nil
            activity = live
            for item in old { Task { await item.end(nil, dismissalPolicy: .immediate) } }
            monitor = Task {
                for await update in live.activityStateUpdates {
                    guard !Task.isCancelled, activity?.id == live.id else { return }
                    // iOS ends a Live Activity after eight hours.
                    if update == .ended || update == .dismissed {
                        log.add(update == .ended ? "Live Activity ended by iOS" : "Live Activity dismissed")
                        stop("Live Activity ended. Tap Start again.")
                        return
                    }
                }
            }
            return true
        } catch {
            log.add("New Live Activity refused: \(error.localizedDescription)")
            if activity == nil { activity = old.first }
            return activity != nil
        }
    }

    private func beginPolling() {
        pollTask?.cancel()
        expectedPoll = .distantFuture
        pollTask = Task { await poll() }
    }

    func stop(_ message: String = "Sing stopped. Tap Start to resume.") {
        monitor?.cancel()
        pollTask?.cancel()
        lyricsTask?.cancel()
        lyricsTask = nil
        lineTask?.cancel()
        artTask?.cancel()
        artTask = nil
        pump?.cancel()
        pump = nil
        pending = nil
        audio.stop()
        awake.set(false)
        for item in Activity<KaraokeAttributes>.activities {
            Task { await item.end(nil, dismissalPolicy: .immediate) }
        }
        activity = nil
        state = .stopped(message)
        content = Content()
        clearSnapshot()
    }

    private func poll() async {
        while !Task.isCancelled {
            let start = Date()
            let late = start.timeIntervalSince(expectedPoll)
            if late > 20 { log.add("iOS suspended Sing for about \(Int(late)) s") }
            audio.ensureRunning()
            var nextPoll = start.addingTimeInterval(15)
            do {
                let track = try await SpotifyClient.fetchCurrentlyPlaying()
                try Task.checkCancellation()
                lastPoll = Date()
                if let track {
                    accept(track)
                    let clock = track.clock
                    if clock.isPlaying {
                        nextPoll = start.addingTimeInterval(5)
                        let end = clock.date(at: clock.duration).addingTimeInterval(0.3)
                        if end > Date() { nextPoll = min(nextPoll, end) }
                    }
                } else {
                    pause(.idle)
                }
            } catch {
                guard !Task.isCancelled else { return }
                switch error {
                case SpotifyError.login:
                    stop(SpotifyError.login.localizedDescription)
                    return
                case SpotifyError.limited(let until):
                    pause(.limited(until))
                    nextPoll = until
                default:
                    // Losing coverage must not blank the lyrics: the clock keeps running until the track ends.
                    if case .track(let track) = state, track.clock.isPlaying,
                       track.clock.position(at: Date()) < track.clock.duration {
                        nextPoll = Date().addingTimeInterval(5)
                        break
                    }
                    let message = (error as? SpotifyError)?.localizedDescription
                        ?? "Couldn't reach Spotify. Retrying…"
                    pause(.unavailable(message))
                }
            }
            guard !Task.isCancelled else { return }
            expectedPoll = nextPoll
            try? await Task.sleep(for: .seconds(max(0.1, nextPoll.timeIntervalSinceNow)))
        }
    }

    private func pause(_ newState: State) {
        lyricsTask?.cancel()
        lyricsTask = nil
        state = newState
        render()
    }

    private func accept(_ track: SpotifyTrack) {
        if case .track(let old) = state, old.id == track.id {
            // Keep the same line dates across polls with only network jitter.
            let clock = track.clock
            let drift = old.clock.position(at: clock.sampledAt) - clock.progress
            if old.clock.isPlaying != clock.isPlaying || abs(drift) > (clock.isPlaying ? 0.1 : 0) {
                state = .track(track)
                render()
            }
        } else {
            lyricsTask?.cancel()
            lyricsTask = nil
            artTask?.cancel()
            artTask = nil
            state = .track(track)
            render()
        }
        loadArt(for: track)
        guard cache[track.id] == nil, lyricsTask == nil else { return }
        lyricsTask = Task {
            let lines = try? await LyricsClient.fetchLyrics(for: track)
            guard !Task.isCancelled, case .track(let current) = state, current.id == track.id else { return }
            lyricsTask = nil
            // A successful miss is [], a failed request stays uncached.
            cache[track.id] = lines
            state = .track(current)
            render()
        }
    }

    private func loadArt(for track: SpotifyTrack) {
        guard art?.id != track.id, artTask == nil else { return }
        art = nil
        artTask = Task {
            let made = await CoverArt.make(for: track)
            guard !Task.isCancelled else { return }
            artTask = nil
            guard let made, case .track(let current) = state, current.id == made.id else { return }
            art = made
            render()
        }
    }

    private func render() {
        lineTask?.cancel()
        if case .track(let track) = state {
            let snapshot = LyricsSnapshot(title: track.name, artist: track.artist,
                                          lines: cache[track.id] ?? [], clock: track.clock,
                                          delay: Double(delay) / 10,
                                          art: currentArt, theme: theme)
            if snapshot != lastPublished {
                lastPublished = nil
                snapshotCleared = false
                if SnapshotStore.save(snapshot) {
                    lastPublished = snapshot
                    WidgetCenter.shared.reloadTimelines(ofKind: LyricsSnapshot.widgetKind)
                }
            }
        } else {
            clearSnapshot()
        }
        guard activity != nil else { return }
        var next = Content(theme: theme)
        var stale = Date().addingTimeInterval(8 * 3600)
        if case .track(let track) = state {
            let clock = track.clock
            let line = clock.lyrics(cache[track.id] ?? [], at: Date(), delay: Double(delay) / 10)
            next = Content(title: track.name, artist: track.artist,
                           currentLine: line?.current ?? "", nextLine: line?.next ?? "",
                           lineStart: line?.start, lineEnd: line?.end,
                           isPlaying: clock.isPlaying, art: currentArt, theme: theme)
            if clock.isPlaying {
                stale = (line?.end ?? clock.date(at: clock.duration)).addingTimeInterval(12) // iOS waits at least two minutes.
            }
            if let wake = line?.wake {
                lineTask = Task {
                    try? await Task.sleep(for: .seconds(max(0, wake.timeIntervalSinceNow)))
                    if !Task.isCancelled { render() }
                }
            }
        }

        staleDate = stale
        guard next != content else { return }
        content = next
        push()
    }

    private var currentArt: SongArt? {
        guard case .track(let track) = state, art?.id == track.id else { return nil }
        return art
    }

    // Only the newest state matters. One slow update must not hold up a queue behind it.
    private func push() {
        pending = ActivityContent(state: content, staleDate: staleDate)
        guard pump == nil, let activity else { return }
        pump = Task {
            while !Task.isCancelled, let next = pending {
                pending = nil
                await activity.update(next)
            }
            if !Task.isCancelled { pump = nil }
        }
    }

    private func clearSnapshot() {
        guard !snapshotCleared else { return }
        SnapshotStore.clear()
        lastPublished = nil
        snapshotCleared = true
        WidgetCenter.shared.reloadTimelines(ofKind: LyricsSnapshot.widgetKind)
    }
}
