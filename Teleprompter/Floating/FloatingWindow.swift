import AVKit
import UIKit

/// Jendela Picture in Picture berisi naskah, satu-satunya cara resmi di iOS untuk tampil
/// di atas aplikasi lain. Setiap frame digambar sendiri lalu dikirim sebagai video.
final class FloatingWindow: NSObject, ObservableObject {
    @Published private(set) var isFloating = false
    @Published private(set) var isPossible = false
    @Published var problem: String?

    let displayLayer = AVSampleBufferDisplayLayer()

    private let engine: PrompterEngine
    private let surface = PrompterSurface()
    private let scale: CGFloat = 3
    private var controller: AVPictureInPictureController?
    private var possibleObservation: NSKeyValueObservation?
    private var timer: DispatchSourceTimer?
    private var lastFrame = CACurrentMediaTime()
    private var pool: CVPixelBufferPool?
    private var poolSize: CGSize = .zero
    private var formatDescription: CMVideoFormatDescription?
    private let startTime = CMClockGetTime(CMClockGetHostTimeClock())

    init(engine: PrompterEngine) {
        self.engine = engine
        super.init()
        displayLayer.videoGravity = .resizeAspect
        var timebase: CMTimebase?
        CMTimebaseCreateWithSourceClock(allocator: nil, sourceClock: CMClockGetHostTimeClock(), timebaseOut: &timebase)
        if let timebase {
            CMTimebaseSetTime(timebase, time: startTime)
            CMTimebaseSetRate(timebase, rate: 1)
            displayLayer.controlTimebase = timebase
        }
    }

    /// Dipanggil setelah sesi audio aktif dan layer sudah tampil di layar.
    func activate() {
        guard timer == nil else { return }
        lastFrame = CACurrentMediaTime()
        // Timer, bukan CADisplayLink, karena harus tetap jalan saat aplikasi di latar belakang.
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: 1.0 / 24.0)
        timer.setEventHandler { [weak self] in self?.renderFrame() }
        timer.resume()
        self.timer = timer

        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            problem = "Perangkat ini tidak mendukung jendela melayang."
            return
        }
        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer, playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        // Cukup geser ke Layar Utama, naskah langsung melayang.
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        possibleObservation = controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] controller, _ in
            let possible = controller.isPictureInPicturePossible
            DispatchQueue.main.async { self?.isPossible = possible }
        }
        self.controller = controller
    }

    func deactivate() {
        controller?.stopPictureInPicture()
        controller = nil
        possibleObservation = nil
        timer?.cancel()
        timer = nil
    }

    func toggle() {
        guard let controller else { return }
        if controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
        } else {
            controller.startPictureInPicture()
        }
    }

    func playbackChanged() {
        controller?.invalidatePlaybackState()
    }

    private func renderFrame() {
        let now = CACurrentMediaTime()
        let elapsed = min(now - lastFrame, 0.25)
        lastFrame = now
        let size = engine.settings.shape.size
        surface.configure(script: engine.script, size: size, fontSize: engine.settings.floatingFontSize)
        engine.advance(by: elapsed)
        surface.step(position: engine.position, elapsed: elapsed)

        let renderer = displayLayer.sampleBufferRenderer
        if renderer.status == .failed || renderer.requiresFlushToResumeDecoding { renderer.flush() }
        if let sample = makeSample(size: size) { renderer.enqueue(sample) }
    }

    private func makeSample(size: CGSize) -> CMSampleBuffer? {
        let width = Int(size.width * scale), height = Int(size.height * scale)
        if pool == nil || poolSize != size {
            pool = nil
            formatDescription = nil
            let attributes: [CFString: Any] = [
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey: width,
                kCVPixelBufferHeightKey: height,
                kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
                kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            ]
            CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
            poolSize = size
        }
        guard let pool else { return nil }
        var created: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &created)
        guard let pixels = created else { return nil }

        CVPixelBufferLockBaseAddress(pixels, [])
        if let context = CGContext(data: CVPixelBufferGetBaseAddress(pixels), width: width, height: height, bitsPerComponent: 8,
                                   bytesPerRow: CVPixelBufferGetBytesPerRow(pixels), space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
            context.setFillColor(UIColor.black.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: scale, y: -scale)
            surface.draw(in: context, currentWord: engine.currentWord)
        }
        CVPixelBufferUnlockBaseAddress(pixels, [])

        if formatDescription == nil {
            CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pixels, formatDescriptionOut: &formatDescription)
        }
        guard let formatDescription else { return nil }
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pixels, formatDescription: formatDescription,
                                                 sampleTiming: &timing, sampleBufferOut: &sample)
        if let sample, let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as? [NSMutableDictionary] {
            attachments.first?[kCMSampleAttachmentKey_DisplayImmediately as String] = true
        }
        return sample
    }
}

extension FloatingWindow: AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        isFloating = true
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        isFloating = false
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        problem = "Jendela melayang gagal dibuka: \(error.localizedDescription)"
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        completionHandler(true)
    }
}

extension FloatingWindow: AVPictureInPictureSampleBufferPlaybackDelegate {
    func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {
        playing ? engine.start() : engine.pause()
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        // Rentang terbatas membuat iOS menampilkan tombol mundur dan maju di jendela.
        let hours = CMTime(seconds: 6 * 3600, preferredTimescale: 600)
        return CMTimeRange(start: startTime - hours, end: startTime + hours)
    }

    func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool {
        !engine.isRunning
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    func pictureInPictureController(_ controller: AVPictureInPictureController, skipByInterval skipInterval: CMTime,
                                    completion completionHandler: @escaping () -> Void) {
        engine.seek(to: engine.currentWord + (skipInterval.seconds < 0 ? -10 : 10))
        completionHandler()
    }
}
