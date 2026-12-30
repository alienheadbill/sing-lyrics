import AVFoundation
import Combine

@MainActor
final class BackgroundAudio {
    private var engine: AVAudioEngine?
    private var observers: Set<AnyCancellable> = []
    private var wanted = false

    var isRunning: Bool { engine?.isRunning == true }

    func start() {
        wanted = true
        observe()
        ensureRunning()
    }

    // Safe to call often. A failure (a phone call, say) is retried at the next poll.
    func ensureRunning() {
        guard wanted, !isRunning else { return }
        do {
            try play()
            SyncLog.shared.add("Background audio started")
        } catch {
            engine = nil
            SyncLog.shared.add("Background audio couldn't start; will retry")
        }
    }

    private func observe() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        center.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let self, let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                      let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
                if type == .began {
                    SyncLog.shared.add("Audio interrupted (call, Siri or alarm)")
                    self.tearDown()
                } else {
                    self.ensureRunning()
                }
            }.store(in: &observers)

        center.publisher(for: AVAudioSession.mediaServicesWereResetNotification)
            .merge(with: center.publisher(for: .AVAudioEngineConfigurationChange),
                   center.publisher(for: AVAudioSession.routeChangeNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let self else { return }
                if notification.name == .AVAudioEngineConfigurationChange {
                    guard let source = notification.object as? AVAudioEngine, source === self.engine else { return }
                }
                // Other route notices are frequent and harmless while the engine still runs.
                if notification.name == AVAudioSession.mediaServicesWereResetNotification { self.tearDown() }
                self.ensureRunning()
            }.store(in: &observers)
    }

    private func tearDown() {
        engine?.stop()
        engine = nil
    }

    private func play() throws {
        tearDown()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, options: [.mixWithOthers])
        try session.setActive(true)

        // Silent audio is best effort. iOS can still suspend this personal app.
        let graph = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100)!
        buffer.frameLength = buffer.frameCapacity
        buffer.floatChannelData![0].initialize(repeating: 0, count: Int(buffer.frameLength))
        graph.attach(player)
        graph.connect(player, to: graph.mainMixerNode, format: format)
        player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        try graph.start()
        player.play()
        engine = graph
    }

    func stop() {
        wanted = false
        observers.removeAll()
        tearDown()
        try? AVAudioSession.sharedInstance().setActive(false)
    }
}
