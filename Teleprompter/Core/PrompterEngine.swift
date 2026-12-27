import Foundation

/// Menentukan kata mana yang sedang dibaca, dari suara atau dari kecepatan tetap.
final class PrompterEngine: ObservableObject {
    @Published private(set) var isRunning = false
    /// Keterangan singkat untuk pengguna, misalnya saat mikrofon tidak tersedia.
    @Published private(set) var notice: String?
    @Published private(set) var isFollowingVoice = false

    let script: ScriptText
    let settings: PrompterSettings
    let speech = SpeechFollower()

    private(set) var position = 0.0
    private var matcher: SpeechMatcher
    private var microphoneProblem: String?
    private var speechProblem: String?

    var currentWord: Int { min(Int(position.rounded(.down)), max(0, script.words.count - 1)) }

    init(settings: PrompterSettings) {
        self.settings = settings
        script = ScriptText(settings.script)
        matcher = SpeechMatcher(script: script.words.map(\.normalized))
        speech.onWords = { [weak self] words in self?.heard(words) }
        speech.onProblem = { [weak self] problem in self?.setSpeechProblem(problem) }
    }

    func start() {
        guard !isRunning, !script.words.isEmpty else { return }
        if currentWord >= script.words.count - 1 { seek(to: 0) }
        isRunning = true
        if settings.mode == .voice {
            speech.start(language: settings.language, hints: hints())
        }
        refreshStatus()
    }

    func pause() {
        guard isRunning else { return }
        isRunning = false
        speech.stop()
        refreshStatus()
    }

    func toggle() { isRunning ? pause() : start() }

    func seek(to word: Int) {
        matcher.seek(to: word)
        position = Double(matcher.position)
        speech.forgetHistory()
    }

    /// Dipanggil saat mode atau bahasa diganti di tengah jalan.
    func applySettings() {
        guard isRunning else { return }
        speech.stop()
        speechProblem = nil
        if settings.mode == .voice {
            matcher.seek(to: currentWord)
            speech.start(language: settings.language, hints: hints())
        }
        refreshStatus()
    }

    /// `nil` berarti mikrofon kembali tersedia.
    func setMicrophoneProblem(_ problem: String?) {
        guard microphoneProblem != problem else { return }
        microphoneProblem = problem
        voiceAvailabilityChanged()
    }

    private func setSpeechProblem(_ problem: String?) {
        guard speechProblem != problem else { return }
        speechProblem = problem
        voiceAvailabilityChanged()
    }

    private func voiceAvailabilityChanged() {
        let wasFollowing = isFollowingVoice
        refreshStatus()
        if isFollowingVoice, !wasFollowing {
            // Teks sempat berjalan sendiri, jadi lanjutkan mengikuti suara dari posisi sekarang.
            matcher.seek(to: currentWord)
            speech.forgetHistory()
        }
    }

    func heard(_ words: [String]) {
        guard isRunning, isFollowingVoice else { return }
        matcher.update(spoken: words)
    }

    func advance(by elapsed: TimeInterval) {
        guard isRunning else { return }
        let end = Double(script.words.count)
        if isFollowingVoice {
            position += (Double(matcher.position) - position) * (1 - exp(-elapsed * 10))
            if abs(Double(matcher.position) - position) < 0.05 { position = Double(matcher.position) }
        } else {
            position = min(end, position + elapsed * settings.wordsPerMinute / 60)
            if position >= end { pause() }
        }
    }

    private func refreshStatus() {
        let problem = microphoneProblem ?? speechProblem
        isFollowingVoice = isRunning && settings.mode == .voice && problem == nil
        notice = settings.mode == .voice ? problem : nil
    }

    /// Kata-kata naskah membantu pengenal suara mengenali nama dan istilah.
    private func hints() -> [String] {
        var seen = Set<String>()
        let source = script.text as NSString
        return Array(script.words.lazy
            .filter { $0.normalized.count >= 5 && seen.insert($0.normalized).inserted }
            .map { source.substring(with: $0.range) }
            .prefix(100))
    }
}
