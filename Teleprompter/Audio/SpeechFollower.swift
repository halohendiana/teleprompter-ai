import AVFoundation
import Speech

/// Mengubah audio mikrofon menjadi daftar kata yang terus diperbarui.
final class SpeechFollower {
    /// Semua kata yang terdengar pada sesi berjalan (dinormalisasi). Dipanggil di main thread.
    var onWords: (([String]) -> Void)?
    /// Pesan bila pengenalan suara tidak bisa dipakai, `nil` bila pulih. Dipanggil di main thread.
    var onProblem: ((String?) -> Void)?

    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private var hints: [String] = []
    private var generation = 0
    private var isActive = false
    private var failures = 0
    private var carriedWords: [String] = []
    private var latestWords: [String] = []
    private var ignoredWords = 0
    private var rotation: DispatchWorkItem?

    // Diakses dari thread audio.
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?

    static func requestPermission(_ completion: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async { completion(status == .authorized) }
        }
    }

    func start(language: String, hints: [String]) {
        stop()
        self.hints = hints
        failures = 0
        carriedWords = []
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            onProblem?("Izin pengenalan suara belum diberikan. Teks berjalan dengan kecepatan tetap.")
            return
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language)) else {
            onProblem?("Bahasa ini tidak didukung pengenalan suara iPhone. Teks berjalan dengan kecepatan tetap.")
            return
        }
        self.recognizer = recognizer
        isActive = true
        beginTask()
    }

    func stop() {
        isActive = false
        generation += 1
        rotation?.cancel()
        setRequest(nil)?.endAudio()
        task?.cancel()
        task = nil
    }

    /// Setelah pengguna melompat ke bagian lain, kata-kata lama tidak boleh menarik posisi kembali.
    func forgetHistory() {
        carriedWords = []
        ignoredWords = latestWords.count
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); defer { lock.unlock() }
        request?.append(buffer)
    }

    func append(_ sampleBuffer: CMSampleBuffer) {
        lock.lock(); defer { lock.unlock() }
        request?.appendAudioSampleBuffer(sampleBuffer)
    }

    @discardableResult
    private func setRequest(_ new: SFSpeechAudioBufferRecognitionRequest?) -> SFSpeechAudioBufferRecognitionRequest? {
        lock.lock(); defer { lock.unlock() }
        let old = request
        request = new
        return old
    }

    private func beginTask() {
        guard isActive, let recognizer else { return }
        generation += 1
        let current = generation
        latestWords = []
        ignoredWords = 0

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.contextualStrings = hints
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        setRequest(request)?.endAudio()
        task?.cancel()

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self, self.isActive, self.generation == current else { return }
                if let result {
                    self.failures = 0
                    self.onProblem?(nil)
                    self.receive(result.bestTranscription.formattedString)
                }
                if error != nil {
                    self.recover()
                } else if result?.isFinal == true {
                    self.restart()
                }
            }
        }

        // Pengenalan lewat server Apple dibatasi sekitar satu menit per sesi, jadi sesi diganti sebelum itu.
        if !recognizer.supportsOnDeviceRecognition {
            let work = DispatchWorkItem { [weak self] in self?.restart() }
            rotation?.cancel()
            rotation = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 50, execute: work)
        }
    }

    private func receive(_ transcript: String) {
        latestWords = ScriptText.normalizedWords(in: transcript)
        let words = carriedWords + latestWords.dropFirst(min(ignoredWords, latestWords.count))
        if !words.isEmpty { onWords?(words) }
    }

    private func restart() {
        let words = carriedWords + latestWords.dropFirst(min(ignoredWords, latestWords.count))
        carriedWords = Array(words.suffix(6))
        beginTask()
    }

    private func recover() {
        failures += 1
        // Hening beberapa saat juga dilaporkan sebagai error, jadi pesan baru muncul bila terus berulang.
        if failures >= 4, recognizer?.isAvailable != true {
            onProblem?("Pengenalan suara tidak tersedia, periksa koneksi internet. Teks berjalan dengan kecepatan tetap.")
        }
        let current = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + min(3, 0.2 * Double(failures))) { [weak self] in
            guard let self, self.isActive, self.generation == current else { return }
            self.restart()
        }
    }
}
