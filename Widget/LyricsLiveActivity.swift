import ActivityKit
import SwiftUI
import WidgetKit

struct LyricsLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KaraokeAttributes.self) { context in
            LockScreenView(state: context.state, stale: context.isStale)
                .activityBackgroundTint((context.state.theme ?? LyricsTheme()).colors(context.state.art)[1])
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    LyricsCard(state: context.state, stale: context.isStale, tight: true)
                }
            } compactLeading: {
                if context.state.art != nil, context.state.isPlaying {
                    CoverView(art: context.state.art, side: 22)
                } else {
                    Image(systemName: context.state.isPlaying ? "music.note" : "pause.fill")
                        .foregroundStyle(.white)
                }
            } compactTrailing: {
                Text(context.isStale ? "↻" : context.state.title)
                    .font(.caption2)
                    .foregroundStyle(.white)
                    .lineLimit(1)
            } minimal: {
                Image(systemName: context.state.isPlaying ? "music.note" : "pause.fill")
                    .foregroundStyle(.white)
            }
        }
        .supplementalActivityFamilies([.small])
    }
}

private struct LockScreenView: View {
    @Environment(\.activityFamily) private var family
    let state: LyricsState
    let stale: Bool

    var body: some View {
        LyricsCard(state: state, stale: stale, compact: family == .small)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { ThemeBackground(theme: state.theme ?? LyricsTheme(), art: state.art) }
    }
}
