import SwiftUI
import WidgetKit

private struct LyricsWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: LyricsSnapshot?
    let line: LyricsSnapshot.Entry?
}

private struct LyricsProvider: TimelineProvider {
    func placeholder(in context: Context) -> LyricsWidgetEntry {
        preview()
    }

    func getSnapshot(in context: Context, completion: @escaping (LyricsWidgetEntry) -> Void) {
        if context.isPreview {
            completion(preview())
        } else {
            let now = Date()
            let snapshot = SnapshotStore.load()
            completion(LyricsWidgetEntry(date: now, snapshot: snapshot,
                                         line: snapshot?.entries(from: now).first))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LyricsWidgetEntry>) -> Void) {
        let now = Date()
        guard let snapshot = SnapshotStore.load() else {
            completion(Timeline(entries: [LyricsWidgetEntry(date: now, snapshot: nil, line: nil)],
                                policy: .never))
            return
        }
        let entries = snapshot.entries(from: now).map {
            LyricsWidgetEntry(date: $0.date, snapshot: snapshot, line: $0)
        }
        completion(Timeline(entries: entries, policy: .never))
    }

    private func preview() -> LyricsWidgetEntry {
        let now = Date()
        let snapshot = LyricsSnapshot(title: "Mint Horizon", artist: "Sing Preview",
            lines: [LyricLine(time: 0, text: "Paper moons above the pines"),
                    LyricLine(time: 10, text: "Paint the dawn in mint-green lines")],
            clock: PlaybackClock(progress: 3, sampledAt: now, isPlaying: true, duration: 20),
            delay: 0)
        return LyricsWidgetEntry(date: now, snapshot: snapshot, line: snapshot.entries(from: now).first)
    }
}

struct LyricsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LyricsSnapshot.widgetKind, provider: LyricsProvider()) { entry in
            LyricsWidgetView(entry: entry)
        }
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
        .configurationDisplayName("Lyrics")
        .description("Synced lyrics for the song playing on Spotify.")
    }
}

private struct LyricsWidgetView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.widgetFamily) private var family
    let entry: LyricsWidgetEntry

    private var fullColor: Bool { renderingMode == .fullColor && showsBackground }
    private var theme: LyricsTheme { entry.snapshot?.theme ?? LyricsTheme() }
    private var art: SongArt? { entry.snapshot?.art }
    private var ink: Color { fullColor ? theme.inkColor(art) : .primary }
    private var onLockScreen: Bool { family == .accessoryRectangular }
    private var lineSize: CGFloat { (onLockScreen ? 15 : 20) * theme.scale }

    var body: some View {
        HStack(spacing: 12) {
            if family == .systemMedium, theme.showCover, entry.snapshot != nil { CoverView(art: art, side: 84) }
            VStack(alignment: onLockScreen ? .leading : .center, spacing: 6) {
                lyrics
            }
            .multilineTextAlignment(onLockScreen ? .leading : .center)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: onLockScreen ? .leading : .center)
        }
        .foregroundStyle(ink)
        .containerBackground(for: .widget) {
            if onLockScreen { Color.clear } else { ThemeBackground(theme: theme, art: art) }
        }
    }

    @ViewBuilder private var lyrics: some View {
        if let snapshot = entry.snapshot, let line = entry.line {
            if line.finished {
                Text("♪").font(theme.typeface.font(lineSize))
            } else if snapshot.lines.isEmpty {
                Text("No synced lyrics").font(theme.typeface.font(lineSize))
                Text(snapshot.title).font(.caption).opacity(0.7).lineLimit(2)
            } else {
                ViewThatFits(in: .vertical) {
                    VStack(alignment: onLockScreen ? .leading : .center, spacing: 4) {
                        current(line)
                        if theme.showNext, !line.next.isEmpty {
                            Text(line.next)
                                .font(theme.typeface.font(lineSize * 0.72, weight: .medium))
                                .opacity(0.7)
                                .lineLimit(onLockScreen ? 1 : 2)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    current(line)
                }
                if !onLockScreen {
                    LiveVisualizer(style: theme.visualizer, seed: snapshot.title + line.current + line.next,
                                   start: line.start, end: line.end, isPlaying: line.isPlaying,
                                   ink: ink, bars: family == .systemSmall ? 22 : 32)
                }
            }
        } else {
            Text("Open Sing and tap Start").font(.system(size: onLockScreen ? 14 : 18, weight: .semibold))
        }
    }

    private func current(_ line: LyricsSnapshot.Entry) -> some View {
        HStack(spacing: 4) {
            if !line.isPlaying { Image(systemName: "pause.fill").font(.caption).accessibilityLabel("Paused") }
            Text(line.current.isEmpty ? "♪" : line.current)
                .font(theme.typeface.font(lineSize))
                .lineLimit(onLockScreen ? 2 : 5)
                .minimumScaleFactor(0.6)
        }
    }
}
