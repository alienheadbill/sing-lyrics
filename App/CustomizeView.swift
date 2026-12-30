import SwiftUI
import UIKit

struct CustomizeView: View {
    @ObservedObject var engine: LyricsSyncEngine
    @Environment(\.dismiss) private var dismiss
    @State private var previewStart = Date()

    private var sample: LyricsState {
        // Show the real song when there is one, so covers and long lines look as they will.
        if case .track = engine.state, engine.content.lineStart != nil {
            let live = engine.content
            return LyricsState(title: live.title, artist: live.artist, currentLine: live.currentLine,
                               nextLine: live.nextLine, lineStart: live.lineStart, lineEnd: live.lineEnd,
                               isPlaying: live.isPlaying, art: live.art, theme: engine.theme)
        }
        return LyricsState(title: "Mint Horizon", artist: "Sing Preview",
                           currentLine: "Paper moons above the pines",
                           nextLine: "Paint the dawn in mint-green lines",
                           lineStart: previewStart, lineEnd: previewStart.addingTimeInterval(20),
                           isPlaying: true, art: SongArt(id: "sample", thumb: nil, accent: 0x1F8A80),
                           theme: engine.theme)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                LyricsCard(state: sample)
                    .padding(14)
                    .background { ThemeBackground(theme: engine.theme, art: sample.art) }
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .allowsHitTesting(false)
                    .padding(16)
                options
            }
            .navigationTitle("Customize")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var options: some View {
        Form {
            Section("Font") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(LyricsTheme.Typeface.allCases, id: \.self) { face in
                            chip(face.label, selected: engine.theme.typeface == face) {
                                engine.theme.typeface = face
                            } content: {
                                Text("Aa").font(face.font(24)).frame(width: 72, height: 48)
                            }
                        }
                    }
                }
                Picker("Size", selection: $engine.theme.size) {
                    Text("Small").tag(LyricsTheme.Size.small)
                    Text("Medium").tag(LyricsTheme.Size.medium)
                    Text("Large").tag(LyricsTheme.Size.large)
                }
                .pickerStyle(.segmented)
            }
            Section("Background") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(LyricsTheme.Backdrop.allCases, id: \.self) { backdrop in
                            chip(label(backdrop), selected: engine.theme.backdrop == backdrop) {
                                engine.theme.backdrop = backdrop
                            } content: {
                                swatch(backdrop)
                            }
                        }
                    }
                }
                if engine.theme.backdrop == .custom {
                    ColorPicker("Top color", selection: hex(\.topHex), supportsOpacity: false)
                    ColorPicker("Bottom color", selection: hex(\.bottomHex), supportsOpacity: false)
                }
            }
            Section("Text color") {
                Picker("Text color", selection: $engine.theme.ink) {
                    Text("White").tag(LyricsTheme.Ink.white)
                    Text("From cover").tag(LyricsTheme.Ink.cover)
                    Text("Custom").tag(LyricsTheme.Ink.custom)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if engine.theme.ink == .custom {
                    ColorPicker("Color", selection: hex(\.inkHex), supportsOpacity: false)
                }
            }
            Section {
                Picker("Visualizer", selection: $engine.theme.visualizer) {
                    Text("Waveform").tag(LyricsTheme.Visualizer.waveform)
                    Text("Equalizer").tag(LyricsTheme.Visualizer.equalizer)
                    Text("Line").tag(LyricsTheme.Visualizer.line)
                    Text("Off").tag(LyricsTheme.Visualizer.off)
                }
                Toggle("Album cover", isOn: $engine.theme.showCover)
                Toggle("Next line", isOn: $engine.theme.showNext)
            } header: {
                Text("Show")
            } footer: {
                Text("The visualizer follows the timing of the lyrics. iOS doesn't let Sing hear Spotify's sound. On the Lock Screen, Waveform fills as each line plays and Equalizer changes with each line.")
            }
            Section {
                Toggle("Stay-awake boost", isOn: $engine.stayAwake)
                NavigationLink("Connection history") { HistoryView() }
            } header: {
                Text("If the Lock Screen freezes")
            } footer: {
                Text("Tap ↻ on the Lock Screen first. iOS takes about two minutes to mark lyrics as stopped, but you can tap ↻ at any time. If it still freezes often, try the boost: it uses rough location only to keep Sing awake, never reads or saves where you are, and uses more battery.")
            }
            Section {
                Button("Reset look") { engine.theme = LyricsTheme() }
            }
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void,
                      @ViewBuilder content: () -> some View) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                content()
                    .background(.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(.white, lineWidth: selected ? 2.5 : 0)
                    }
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(selected ? .primary : .secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func swatch(_ backdrop: LyricsTheme.Backdrop) -> some View {
        var theme = engine.theme
        theme.backdrop = backdrop
        return ThemeBackground(theme: theme, art: sample.art).frame(width: 72, height: 48)
    }

    private func label(_ backdrop: LyricsTheme.Backdrop) -> String {
        switch backdrop {
        case .cover: "Album blur"
        case .coverColor: "Album color"
        case .black: "Black"
        case .midnight: "Midnight"
        case .ocean: "Ocean"
        case .sunset: "Sunset"
        case .forest: "Forest"
        case .neon: "Neon"
        case .custom: "Custom"
        }
    }

    private func hex(_ path: WritableKeyPath<LyricsTheme, UInt32>) -> Binding<Color> {
        Binding {
            Color(hex: engine.theme[keyPath: path])
        } set: { color in
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            func byte(_ value: CGFloat) -> UInt32 { UInt32((min(1, max(0, value)) * 255).rounded()) }
            engine.theme[keyPath: path] = byte(red) << 16 | byte(green) << 8 | byte(blue)
        }
    }
}

private struct HistoryView: View {
    @ObservedObject private var log = SyncLog.shared

    var body: some View {
        List {
            if log.events.isEmpty { Text("Nothing yet").foregroundStyle(.secondary) }
            ForEach(log.events) { event in
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.text)
                    Text(event.date, format: .dateTime.month().day().hour().minute().second())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Connection history")
        .toolbar { ShareLink(item: log.report) }
    }
}

// The in-app visualizer can move freely; the Lock Screen can't.
struct AppVisualizer: View {
    let style: LyricsTheme.Visualizer
    let seed: String
    let isPlaying: Bool
    let ink: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if style != .off {
            let base = BarLevels.make(seed: seed, count: 36)
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !isPlaying || reduceMotion)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    let levels = base.enumerated().map { index, level -> Double in
                        guard isPlaying else { return 0.08 }
                        guard !reduceMotion else { return level }
                        let place = Double(index)
                        let wave = style == .equalizer
                            ? 0.5 + 0.5 * sin(time * (4 + level * 5) + place * 1.7)
                            : 0.5 + 0.5 * sin(time * 3 - place * 0.45)
                        return level * (0.25 + 0.75 * wave)
                    }
                    let shape = Bars(levels: levels).path(in: CGRect(origin: .zero, size: size))
                    context.fill(shape, with: .linearGradient(
                        Gradient(colors: [ink, ink.opacity(0.35)]),
                        startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
                }
            }
            .frame(height: 64)
            .accessibilityHidden(true)
        }
    }
}
