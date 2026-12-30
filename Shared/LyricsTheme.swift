import Foundation

// Everything here travels inside the Live Activity's 4 KB state, so keep it small.
struct LyricsTheme: Codable, Hashable {
    enum Typeface: String, Codable, CaseIterable {
        case system, rounded, serif, mono, condensed, avenir, futura, typewriter, marker, chalk, didot, copperplate, script
    }
    enum Size: String, Codable, CaseIterable { case small, medium, large }
    enum Backdrop: String, Codable, CaseIterable {
        case cover, coverColor, black, midnight, ocean, sunset, forest, neon, custom
    }
    enum Visualizer: String, Codable, CaseIterable { case waveform, equalizer, line, off }
    enum Ink: String, Codable, CaseIterable { case white, cover, custom }

    var typeface = Typeface.system
    var size = Size.medium
    var backdrop = Backdrop.cover
    var visualizer = Visualizer.waveform
    var ink = Ink.white
    var inkHex: UInt32 = 0xFFD60A
    var topHex: UInt32 = 0x5E2BFF
    var bottomHex: UInt32 = 0x12002E
    var showCover = true
    var showNext = true

    init() {}

    // A field that a newer or older build does not know falls back to its default.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? box.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        typeface = read(.typeface, typeface)
        size = read(.size, size)
        backdrop = read(.backdrop, backdrop)
        visualizer = read(.visualizer, visualizer)
        ink = read(.ink, ink)
        inkHex = read(.inkHex, inkHex)
        topHex = read(.topHex, topHex)
        bottomHex = read(.bottomHex, bottomHex)
        showCover = read(.showCover, showCover)
        showNext = read(.showNext, showNext)
    }
}

struct SongArt: Codable, Hashable {
    let id: String
    let thumb: Data?
    let accent: UInt32

    var withoutThumb: SongArt { SongArt(id: id, thumb: nil, accent: accent) }
}

struct LyricsState: Codable, Hashable {
    static let byteLimit = 3800 // ActivityKit rejects a state over 4 KB.

    let title: String
    let artist: String
    let currentLine: String
    let nextLine: String
    let lineStart: Date?
    let lineEnd: Date?
    let isPlaying: Bool
    private(set) var art: SongArt?
    let theme: LyricsTheme?

    init(title: String = "", artist: String = "", currentLine: String = "",
         nextLine: String = "", lineStart: Date? = nil, lineEnd: Date? = nil,
         isPlaying: Bool = false, art: SongArt? = nil, theme: LyricsTheme? = nil) {
        // Bound UTF-8 bytes even for long sequences of combining characters.
        func short(_ text: String) -> String {
            String(decoding: text.utf8.prefix(180).map { $0 < 32 ? 32 : $0 }, as: UTF8.self)
        }
        self.title = short(title)
        self.artist = short(artist)
        self.currentLine = short(currentLine)
        self.nextLine = short(nextLine)
        self.lineStart = lineStart
        self.lineEnd = lineEnd
        self.isPlaying = isPlaying
        self.art = art
        self.theme = theme
        if art?.thumb != nil, encodedSize > Self.byteLimit { self.art = art?.withoutThumb }
    }

    var encodedSize: Int { (try? JSONEncoder().encode(self).count) ?? .max }

    var displayLine: String {
        if title.isEmpty { return "Paused" }
        if lineStart == nil { return "No synced lyrics" }
        return currentLine.isEmpty ? "♪" : currentLine
    }
}

enum BarLevels {
    // Swift's own hash changes per process; the app and the widget must draw the same bars.
    static func make(seed: String, count: Int) -> [Double] {
        var value: UInt64 = 0xcbf29ce484222325
        for byte in seed.utf8 { value = (value ^ UInt64(byte)) &* 0x100000001b3 }
        return (0..<count).map { index in
            value = value &+ 0x9e3779b97f4a7c15
            var mixed = value
            mixed = (mixed ^ (mixed >> 30)) &* 0xbf58476d1ce4e5b9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94d049bb133111eb
            mixed ^= mixed >> 31
            let random = Double(mixed % 1000) / 1000
            let swell = 0.5 + 0.5 * sin(Double(index) / Double(max(1, count)) * .pi * 5)
            return min(1, 0.18 + 0.5 * random + 0.32 * swell)
        }
    }
}
