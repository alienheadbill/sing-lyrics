import AppIntents
import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension LyricsTheme.Typeface {
    var label: String {
        switch self {
        case .system: "Standard"
        case .rounded: "Rounded"
        case .serif: "Serif"
        case .mono: "Mono"
        case .condensed: "Condensed"
        case .avenir: "Avenir"
        case .futura: "Futura"
        case .typewriter: "Typewriter"
        case .marker: "Marker"
        case .chalk: "Chalkboard"
        case .didot: "Didot"
        case .copperplate: "Copperplate"
        case .script: "Script"
        }
    }

    // Fonts that ship with iOS, so the widget extension can draw them too.
    var postScriptName: String? {
        switch self {
        case .system, .rounded, .serif, .mono: nil
        case .condensed: "HelveticaNeue-CondensedBold"
        case .avenir: "AvenirNext-Bold"
        case .futura: "Futura-Bold"
        case .typewriter: "AmericanTypewriter-Bold"
        case .marker: "MarkerFelt-Wide"
        case .chalk: "ChalkboardSE-Bold"
        case .didot: "Didot-Bold"
        case .copperplate: "Copperplate-Bold"
        case .script: "SnellRoundhand-Black"
        }
    }

    func font(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        if let postScriptName { return .custom(postScriptName, fixedSize: size) }
        switch self {
        case .rounded: return .system(size: size, weight: weight, design: .rounded)
        case .serif: return .system(size: size, weight: weight, design: .serif)
        case .mono: return .system(size: size, weight: weight, design: .monospaced)
        default: return .system(size: size, weight: weight)
        }
    }
}

extension LyricsTheme {
    var scale: CGFloat {
        switch size {
        case .small: 0.85
        case .medium: 1
        case .large: 1.2
        }
    }

    func inkColor(_ art: SongArt?) -> Color {
        switch ink {
        case .white: .white
        case .cover: art.map { Color(hex: $0.accent).mix(with: .white, by: 0.45) } ?? .white
        case .custom: Color(hex: inkHex)
        }
    }

    func colors(_ art: SongArt?) -> [Color] {
        switch backdrop {
        case .cover, .coverColor:
            let accent = Color(hex: art?.accent ?? 0x3A3A4A)
            return [accent.mix(with: .black, by: 0.35), accent.mix(with: .black, by: 0.78)]
        case .black: return [.black, .black]
        case .midnight: return [Color(hex: 0x1B2A5C), Color(hex: 0x070B1F)]
        case .ocean: return [Color(hex: 0x04678C), Color(hex: 0x02203A)]
        case .sunset: return [Color(hex: 0xB83A2E), Color(hex: 0x3A0F3D)]
        case .forest: return [Color(hex: 0x1E6B45), Color(hex: 0x07261B)]
        case .neon: return [Color(hex: 0x7A12B8), Color(hex: 0x07105E)]
        case .custom: return [Color(hex: topHex), Color(hex: bottomHex)]
        }
    }
}

struct ThemeBackground: View {
    let theme: LyricsTheme
    let art: SongArt?

    var body: some View {
        LinearGradient(colors: theme.colors(art), startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                // The thumbnail is a few dozen pixels, so stretching it is already most of the blur.
                if theme.backdrop == .cover, let data = art?.thumb, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .blur(radius: 14, opaque: true)
                        .overlay(Color.black.opacity(0.5))
                }
            }
            .clipped()
    }
}

struct CoverView: View {
    let art: SongArt?
    let side: CGFloat

    private var image: UIImage? {
        guard let art else { return nil }
        return (CoverStore.load(id: art.id) ?? art.thumb).flatMap(UIImage.init(data:))
    }

    var body: some View {
        ZStack {
            Color.white.opacity(0.12)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note").foregroundStyle(.white.opacity(0.7))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.16, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct Bars: Shape {
    let levels: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let step = rect.width / CGFloat(max(1, levels.count))
        let width = step * 0.6
        for (index, level) in levels.enumerated() {
            let height = max(width, rect.height * level)
            path.addRoundedRect(in: CGRect(x: rect.minX + CGFloat(index) * step + (step - width) / 2,
                                           y: rect.midY - height / 2, width: width, height: height),
                                cornerSize: CGSize(width: width / 2, height: width / 2))
        }
        return path
    }
}

// iOS draws Live Activities and widgets as stills. Only timer-driven views keep moving between
// updates, so the waveform is a progress bar seen through a bar-shaped mask.
struct LiveVisualizer: View {
    let style: LyricsTheme.Visualizer
    let seed: String
    let start: Date?
    let end: Date?
    let isPlaying: Bool
    let ink: Color
    var bars = 44

    var body: some View {
        switch style {
        case .off:
            EmptyView()
        case .line:
            progress.frame(height: 4)
        case .waveform:
            let shape = Bars(levels: BarLevels.make(seed: seed, count: bars))
            shape.fill(ink.opacity(0.28))
                .overlay {
                    // Fill the row first, or the mask shrinks to the thin bar's own height.
                    progress.scaleEffect(x: 1, y: 12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .mask(shape)
                }
                .frame(height: 22)
        case .equalizer:
            Bars(levels: BarLevels.make(seed: seed, count: bars).map { isPlaying ? $0 : 0.12 })
                .fill(LinearGradient(colors: [ink, ink.opacity(0.45)], startPoint: .leading, endPoint: .trailing))
                .frame(height: 22)
                .id(seed)
                .transition(.push(from: .trailing))
        }
    }

    @ViewBuilder private var progress: some View {
        if isPlaying, let start, let end, start < end {
            ProgressView(timerInterval: start...end, countsDown: false)
                .progressViewStyle(.linear)
                .labelsHidden()
                .tint(ink)
        }
    }
}

struct LyricsCard: View {
    let state: LyricsState
    var stale = false
    var compact = false

    private var theme: LyricsTheme { state.theme ?? LyricsTheme() }
    private var ink: Color { theme.inkColor(state.art) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                if theme.showCover, !compact, !state.title.isEmpty { CoverView(art: state.art, side: 58) }
                VStack(alignment: .leading, spacing: 3) {
                    if !state.title.isEmpty, !compact || state.lineStart == nil {
                        Text("\(state.title) · \(state.artist)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ink.opacity(0.7))
                            .lineLimit(1)
                    }
                    ViewThatFits(in: .vertical) {
                        VStack(alignment: .leading, spacing: 3) {
                            current
                            if theme.showNext, !state.nextLine.isEmpty, !stale {
                                Text(state.nextLine)
                                    .font(theme.typeface.font(14 * theme.scale, weight: .medium))
                                    .foregroundStyle(ink.opacity(0.65))
                                    .lineLimit(1)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        current
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !compact, !stale {
                    Button(intent: RefreshLyricsIntent()) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(ink)
                            .frame(width: 34, height: 34)
                            .background(ink.opacity(0.16), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Refresh lyrics")
                }
            }
            if stale, !compact {
                Button(intent: RefreshLyricsIntent()) {
                    Label("Lyrics stopped. Tap to refresh", systemImage: "arrow.clockwise")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ink)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(ink.opacity(0.18), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Lyrics stopped. Refresh lyrics")
            } else if state.lineStart != nil {
                LiveVisualizer(style: compact ? .line : theme.visualizer,
                               seed: state.title + state.currentLine + state.nextLine,
                               start: state.lineStart, end: state.lineEnd,
                               isPlaying: state.isPlaying, ink: ink)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var current: some View {
        HStack(spacing: 6) {
            if !state.isPlaying { Image(systemName: "pause.fill").font(.caption) }
            Text(state.displayLine)
                .font(theme.typeface.font(19 * theme.scale))
                .lineLimit(3)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(ink)
    }
}
