import UIKit

/// Satu bidang tampil teleprompter. Dipakai oleh layar rekam maupun jendela melayang.
final class PrompterSurface {
    private(set) var layout: PrompterLayout?
    private(set) var scrollOffset: CGFloat = 0
    private var size: CGSize = .zero
    private var needsSnap = true
    private let margin: CGFloat = 14

    /// Baris yang sedang dibaca berada sedikit di bawah tepi atas, dekat lensa kamera.
    private var readingLine: CGFloat { max(margin, size.height * 0.28) }

    func configure(script: ScriptText, size: CGSize, fontSize: CGFloat) {
        let width = max(40, size.width - margin * 2)
        self.size = size
        if let layout, layout.script == script, layout.width == width, layout.fontSize == fontSize { return }
        layout = PrompterLayout(script: script, width: width, fontSize: fontSize)
        needsSnap = true
    }

    func step(position: Double, elapsed: TimeInterval) {
        guard let layout else { return }
        let target = layout.offset(forPosition: position)
        if needsSnap {
            scrollOffset = target
            needsSnap = false
        } else {
            scrollOffset += (target - scrollOffset) * CGFloat(1 - exp(-elapsed * 5))
        }
    }

    /// Geser manual dengan jari; mengembalikan kata yang kini berada di garis baca.
    func drag(by distance: CGFloat) -> Int? {
        guard let layout, let last = layout.lines.last else { return nil }
        scrollOffset = min(max(0, scrollOffset - distance), last.top)
        return layout.word(at: CGPoint(x: -1, y: scrollOffset + layout.lineHeight / 2))
    }

    func word(at point: CGPoint) -> Int? {
        layout?.word(at: CGPoint(x: point.x - margin, y: point.y - readingLine + scrollOffset))
    }

    func draw(in context: CGContext, currentWord: Int) {
        guard let layout else { return }
        context.saveGState()
        context.clip(to: CGRect(origin: .zero, size: size))
        context.translateBy(x: margin, y: readingLine - scrollOffset)
        let top = scrollOffset - readingLine
        layout.draw(in: context, visible: top...(top + size.height), currentWord: currentWord)
        context.restoreGState()
    }
}
