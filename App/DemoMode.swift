import UIKit

// `-SingDemo` runs the app with an invented song, for screenshots and tests without Spotify.
enum DemoMode {
    static let isOn: Bool = {
        let asked = ProcessInfo.processInfo.arguments.contains("-SingDemo")
        #if DEBUG
        // The Lock Screen button relaunches the app without arguments.
        if asked { UserDefaults.standard.set(true, forKey: "demoMode") }
        return UserDefaults.standard.bool(forKey: "demoMode")
        #else
        return asked
        #endif
    }()
    private static let started = Date()

    static var track: SpotifyTrack {
        SpotifyTrack(id: "demo", name: "Mint Horizon", artist: "Sing Preview", album: "Demo",
                     artworkURL: nil, coverURL: nil,
                     clock: PlaybackClock(progress: 0, sampledAt: started, isPlaying: true, duration: 600))
    }

    static let lines: [LyricLine] = {
        let words = ["Paper moons above the pines", "Paint the dawn in mint-green lines",
                     "Every window hums a tune", "Slow and silver, late in June",
                     "Hold the morning, let it stay a little longer than we planned", "Carry me away"]
        return (0..<100).map { LyricLine(time: Double($0) * 6, text: words[$0 % words.count]) }
    }()

    @MainActor static func cover() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300)).image { context in
            UIColor(red: 0.05, green: 0.45, blue: 0.42, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 300))
            UIColor(red: 0.98, green: 0.72, blue: 0.35, alpha: 1).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 80, y: 50, width: 140, height: 140))
            UIColor(red: 0.03, green: 0.2, blue: 0.28, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 190, width: 300, height: 110))
        }
    }
}
