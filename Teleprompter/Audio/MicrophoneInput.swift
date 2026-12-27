import AVFoundation

/// Mikrofon untuk jendela melayang dan mode tanpa kamera. Tetap berjalan saat aplikasi di latar belakang.
final class MicrophoneInput {
    /// Dipanggil dari thread audio.
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?
    /// `false` saat aplikasi lain mengambil mikrofon. Dipanggil di main thread.
    var onAvailability: ((Bool) -> Void)?

    private let engine = AVAudioEngine()
    private let silence = AVAudioPlayerNode()
    private var observers: [NSObjectProtocol] = []
    private var wantsToRun = false
    private var isAvailable = true
    private var lastSound = Date()
    private var watchdog: Timer?
    private let soundLock = NSLock()

    static func requestPermission(_ completion: @escaping (Bool) -> Void) {
        AVAudioApplication.requestRecordPermission { granted in
            DispatchQueue.main.async { completion(granted) }
        }
    }

    init() {
        engine.attach(silence)
    }

    func start() {
        guard !wantsToRun else { return }
        wantsToRun = true
        observe()
        run()
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.checkSignal() }
    }

    func stop() {
        guard wantsToRun else { return }
        wantsToRun = false
        watchdog?.invalidate()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        halt()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func run() {
        do {
            let session = AVAudioSession.sharedInstance()
            // mixWithOthers: aplikasi kamera boleh memakai audio tanpa mematikan sesi ini.
            try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
            try session.setActive(true)

            // Jendela Picture in Picture menuntut sesi audio yang aktif, juga saat mikrofon diambil alih.
            let playback = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
            engine.connect(silence, to: engine.mainMixerNode, format: playback)

            let format = engine.inputNode.outputFormat(forBus: 0)
            if session.recordPermission == .granted, format.sampleRate > 0, format.channelCount > 0 {
                engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                    guard let self else { return }
                    if Self.hasSignal(buffer) { self.markSound() }
                    self.onBuffer?(buffer)
                }
            }
            engine.prepare()
            try engine.start()

            let quiet = AVAudioPCMBuffer(pcmFormat: playback, frameCapacity: 44_100)!
            quiet.frameLength = quiet.frameCapacity
            silence.scheduleBuffer(quiet, at: nil, options: .loops)
            silence.play()
        } catch {
            halt()
        }
    }

    private func halt() {
        silence.stop()
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    /// Mikrofon asli selalu punya derau; nol mutlak berarti iOS membisukan mikrofon untuk kita.
    private static func hasSignal(_ buffer: AVAudioPCMBuffer) -> Bool {
        guard let samples = buffer.floatChannelData?[0] else { return true }
        return (0..<Int(buffer.frameLength)).contains { samples[$0] != 0 }
    }

    private func markSound() {
        soundLock.lock(); lastSound = Date(); soundLock.unlock()
    }

    private func checkSignal() {
        soundLock.lock(); let quietFor = Date().timeIntervalSince(lastSound); soundLock.unlock()
        let available = quietFor < 1.5
        guard available != isAvailable else { return }
        isAvailable = available
        onAvailability?(available)
    }

    private func observe() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            self?.restart()
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.restart()
        })
    }

    private func restart() {
        guard wantsToRun else { return }
        halt()
        run()
    }
}
