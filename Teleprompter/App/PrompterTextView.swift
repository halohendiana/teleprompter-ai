import SwiftUI

/// Teks berjalan di layar rekam. Geser untuk pindah, ketuk kata untuk lompat, cubit untuk ubah ukuran.
struct PrompterTextView: UIViewRepresentable {
    let engine: PrompterEngine
    @ObservedObject var settings: PrompterSettings

    func makeUIView(context: Context) -> ScrollingText { ScrollingText(engine: engine) }

    func updateUIView(_ view: ScrollingText, context: Context) { view.setNeedsLayout() }

    static func dismantleUIView(_ view: ScrollingText, coordinator: ()) { view.stop() }

    final class ScrollingText: UIView {
        private let engine: PrompterEngine
        private let surface = PrompterSurface()
        private var link: CADisplayLink?
        private var isDragging = false
        private var pinchStart = 0.0

        init(engine: PrompterEngine) {
            self.engine = engine
            super.init(frame: .zero)
            backgroundColor = .clear
            contentMode = .redraw
            isAccessibilityElement = true
            accessibilityIdentifier = "prompter"
            addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pan)))
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap)))
            addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch)))
            let link = CADisplayLink(target: self, selector: #selector(tick))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) tidak dipakai") }

        /// CADisplayLink memegang view ini, jadi harus dihentikan saat layar ditutup.
        func stop() { link?.invalidate() }

        override func layoutSubviews() {
            super.layoutSubviews()
            surface.configure(script: engine.script, size: bounds.size, fontSize: engine.settings.fontSize)
            setNeedsDisplay()
        }

        override func draw(_ rect: CGRect) {
            guard let context = UIGraphicsGetCurrentContext() else { return }
            surface.draw(in: context, currentWord: engine.currentWord)
        }

        @objc private func tick(_ link: CADisplayLink) {
            let elapsed = min(link.targetTimestamp - link.timestamp, 0.1)
            if !isDragging {
                engine.advance(by: elapsed)
                surface.step(position: engine.position, elapsed: elapsed)
            }
            let word = "Kata \(engine.currentWord + 1)"
            if accessibilityValue != word { accessibilityValue = word }
            setNeedsDisplay()
        }

        @objc private func pan(_ gesture: UIPanGestureRecognizer) {
            isDragging = gesture.state == .began || gesture.state == .changed
            if let word = surface.drag(by: gesture.translation(in: self).y) { engine.seek(to: word) }
            gesture.setTranslation(.zero, in: self)
        }

        @objc private func tap(_ gesture: UITapGestureRecognizer) {
            if let word = surface.word(at: gesture.location(in: self)) { engine.seek(to: word) }
        }

        @objc private func pinch(_ gesture: UIPinchGestureRecognizer) {
            if gesture.state == .began { pinchStart = engine.settings.fontSize }
            let range = PrompterSettings.fontRange
            engine.settings.fontSize = min(max((pinchStart * gesture.scale).rounded(), range.lowerBound), range.upperBound)
        }
    }
}
