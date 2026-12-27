import AVFoundation
import Photos

/// Kamera dengan perekam video. Audionya dibagi ke pengenal suara, sehingga teks bisa
/// mengikuti ucapan sambil merekam.
final class CameraRecorder: NSObject, ObservableObject {
    enum SaveResult: Equatable { case saved, failed(String) }

    @Published private(set) var isReady = false
    @Published private(set) var isRecording = false
    @Published private(set) var recordingStart: Date?
    @Published private(set) var position: AVCaptureDevice.Position = .front
    @Published var saveResult: SaveResult?

    let session = AVCaptureSession()
    /// Dipanggil dari thread audio.
    var onAudio: ((CMSampleBuffer) -> Void)?

    private let queue = DispatchQueue(label: "camera")
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    private var videoInput: AVCaptureDeviceInput?
    private var rotation: AVCaptureDevice.RotationCoordinator?

    // Hanya diakses di `queue`.
    private var writer: AVAssetWriter?
    private var videoWriter: AVAssetWriterInput?
    private var audioWriter: AVAssetWriterInput?
    private var wantsRecording = false
    private var recordsPortrait: Bool?

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else { return }
            self.queue.async {
                self.configure()
                self.session.startRunning()
                let running = self.session.isRunning
                DispatchQueue.main.async { self.isReady = running }
            }
        }
    }

    func stop() {
        if isRecording { stopRecording() }
        queue.async { self.session.stopRunning() }
        isReady = false
    }

    func flip() {
        guard !isRecording else { return }
        let next: AVCaptureDevice.Position = position == .front ? .back : .front
        position = next
        queue.async {
            self.session.beginConfiguration()
            self.useCamera(next)
            self.session.commitConfiguration()
        }
    }

    func startRecording() {
        guard isReady, !isRecording else { return }
        isRecording = true
        recordingStart = Date()
        queue.async {
            // Arah video dikunci sesuai posisi iPhone saat mulai merekam.
            if let connection = self.videoOutput.connection(with: .video),
               let angle = self.rotation?.videoRotationAngleForHorizonLevelCapture,
               connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
                self.recordsPortrait = Int(angle) % 180 == 90
            } else {
                self.recordsPortrait = nil
            }
            self.wantsRecording = true
        }
    }

    func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        recordingStart = nil
        queue.async { self.finishWriting() }
    }

    private func configure() {
        guard videoInput == nil else { return }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if session.canSetSessionPreset(.hd1920x1080) { session.sessionPreset = .hd1920x1080 }
        useCamera(.front)
        if let microphone = AVCaptureDevice.default(for: .audio),
           let input = try? AVCaptureDeviceInput(device: microphone), session.canAddInput(input) {
            session.addInput(input)
        }
        videoOutput.setSampleBufferDelegate(self, queue: queue)
        audioOutput.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
        if session.canAddOutput(audioOutput) { session.addOutput(audioOutput) }
    }

    private func useCamera(_ position: AVCaptureDevice.Position) {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let input = try? AVCaptureDeviceInput(device: camera) else { return }
        let old = videoInput
        if let old { session.removeInput(old) }
        if session.canAddInput(input) {
            session.addInput(input)
            videoInput = input
            rotation = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: nil)
        } else if let old {
            session.addInput(old)
        }
    }

    private func beginWriting(with first: CMSampleBuffer) {
        guard let image = CMSampleBufferGetImageBuffer(first) else { return }
        // Frame yang masih memakai arah sebelumnya dilewati, supaya ukuran video tidak salah.
        if let recordsPortrait, recordsPortrait != (CVPixelBufferGetHeight(image) > CVPixelBufferGetWidth(image)) { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Teleprompter-\(UUID().uuidString).mov")
        do {
            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
            let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.hevc,
                AVVideoWidthKey: CVPixelBufferGetWidth(image),
                AVVideoHeightKey: CVPixelBufferGetHeight(image),
            ])
            let audio = AVAssetWriterInput(mediaType: .audio, outputSettings:
                audioOutput.recommendedAudioSettingsForAssetWriter(writingTo: .mov))
            for input in [video, audio] {
                input.expectsMediaDataInRealTime = true
                if writer.canAdd(input) { writer.add(input) }
            }
            guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
            writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(first))
            self.writer = writer
            videoWriter = video
            audioWriter = audio
        } catch {
            wantsRecording = false
            report(.failed(error.localizedDescription))
            DispatchQueue.main.async { self.isRecording = false; self.recordingStart = nil }
        }
    }

    private func finishWriting() {
        wantsRecording = false
        guard let writer else { return }
        videoWriter?.markAsFinished()
        audioWriter?.markAsFinished()
        self.writer = nil
        writer.finishWriting {
            guard writer.status == .completed else {
                self.report(.failed(writer.error?.localizedDescription ?? "Video gagal ditulis."))
                return
            }
            self.saveToPhotos(writer.outputURL)
        }
    }

    private func saveToPhotos(_ url: URL) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                self.report(.failed("Izin menyimpan ke Foto belum diberikan. Aktifkan di Pengaturan."))
                return
            }
            PHPhotoLibrary.shared().performChanges({
                let options = PHAssetResourceCreationOptions()
                options.shouldMoveFile = true
                PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: options)
            }, completionHandler: { saved, error in
                self.report(saved ? .saved : .failed(error?.localizedDescription ?? "Video gagal disimpan."))
            })
        }
    }

    private func report(_ result: SaveResult) {
        DispatchQueue.main.async { self.saveResult = result }
    }
}

extension CameraRecorder: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === audioOutput {
            onAudio?(sampleBuffer)
            if writer != nil, let audioWriter, audioWriter.isReadyForMoreMediaData { audioWriter.append(sampleBuffer) }
            return
        }
        guard wantsRecording else { return }
        if writer == nil { beginWriting(with: sampleBuffer) }
        if writer != nil, let videoWriter, videoWriter.isReadyForMoreMediaData { videoWriter.append(sampleBuffer) }
    }
}
