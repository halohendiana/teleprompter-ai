import CoreText
import UIKit

/// Naskah yang sudah dipotong per baris untuk satu lebar dan ukuran huruf tertentu.
final class PrompterLayout {
    struct Line {
        let ctLine: CTLine
        let textStart: Int
        let top: CGFloat
        let x: CGFloat
        let width: CGFloat
        /// Kata yang dimulai di baris ini.
        let words: Range<Int>
    }

    let script: ScriptText
    let width: CGFloat
    let fontSize: CGFloat
    let lineHeight: CGFloat
    private let ascent: CGFloat
    private(set) var lines: [Line] = []

    init(script: ScriptText, width: CGFloat, fontSize: CGFloat) {
        self.script = script
        self.width = width
        self.fontSize = fontSize
        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        ascent = font.ascender
        lineHeight = (font.lineHeight * 1.18).rounded()

        let source = script.text as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            // Warna diambil dari context saat menggambar, jadi sorotan tidak perlu layout ulang.
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]
        var top: CGFloat = 0
        var word = 0
        source.enumerateSubstrings(in: NSRange(location: 0, length: source.length), options: .byParagraphs) { paragraph, range, _, _ in
            guard let paragraph, !paragraph.trimmingCharacters(in: .whitespaces).isEmpty else {
                top += self.lineHeight * 0.5
                return
            }
            let typesetter = CTTypesetterCreateWithAttributedString(NSAttributedString(string: paragraph, attributes: attributes))
            var start = 0
            while start < range.length {
                let count = max(1, CTTypesetterSuggestLineBreak(typesetter, start, Double(width)))
                let line = CTTypesetterCreateLine(typesetter, CFRange(location: start, length: count))
                let lineWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line))
                let firstWord = word
                let end = range.location + start + count
                while word < script.words.count, script.words[word].range.location < end { word += 1 }
                self.lines.append(Line(ctLine: line, textStart: range.location, top: top,
                                       x: (width - lineWidth) / 2, width: lineWidth, words: firstWord..<word))
                top += self.lineHeight
                start += count
            }
        }
    }

    func lineIndex(forWord word: Int) -> Int {
        // Baris terakhir yang kata pertamanya belum melewati `word`.
        var low = 0, high = lines.count
        while low < high {
            let middle = (low + high) / 2
            if lines[middle].words.lowerBound <= word { low = middle + 1 } else { high = middle }
        }
        return max(0, low - 1)
    }

    /// Posisi vertikal yang bergerak halus di dalam baris, bukan meloncat tiap ganti baris.
    func offset(forPosition position: Double) -> CGFloat {
        guard !lines.isEmpty else { return 0 }
        let index = lineIndex(forWord: Int(position))
        let line = lines[index]
        let next = index + 1 < lines.count ? lines[index + 1].top : line.top + lineHeight
        let progress = (position - Double(line.words.lowerBound)) / Double(max(1, line.words.count))
        return line.top + (next - line.top) * min(max(progress, 0), 1)
    }

    func word(at point: CGPoint) -> Int? {
        guard let line = lines.last(where: { $0.top <= point.y && !$0.words.isEmpty }) ?? lines.first(where: { !$0.words.isEmpty }) else { return nil }
        return line.words.first { horizontalRange(ofWord: $0, in: line).contains(point.x) } ?? line.words.lowerBound
    }

    private func horizontalRange(ofWord word: Int, in line: Line) -> ClosedRange<CGFloat> {
        let range = script.words[word].range
        let a = CTLineGetOffsetForStringIndex(line.ctLine, range.location - line.textStart, nil)
        let b = CTLineGetOffsetForStringIndex(line.ctLine, range.location + range.length - line.textStart, nil)
        return (line.x + min(a, b))...(line.x + max(a, b))
    }

    /// Menggambar ke context dengan titik asal di kiri atas.
    func draw(in context: CGContext, visible: ClosedRange<CGFloat>, currentWord: Int) {
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        let spoken = UIColor(white: 1, alpha: 0.35).cgColor
        let upcoming = UIColor.white.cgColor
        let highlight = UIColor(red: 1, green: 0.84, blue: 0.2, alpha: 1).cgColor

        for line in lines where line.top + lineHeight >= visible.lowerBound && line.top <= visible.upperBound {
            guard line.words.contains(currentWord) else {
                draw(line, in: context, color: line.words.upperBound <= currentWord ? spoken : upcoming, clip: nil)
                continue
            }
            let current = horizontalRange(ofWord: currentWord, in: line)
            let before = -CGFloat.greatestFiniteMagnitude / 4 ... current.lowerBound
            let after = current.upperBound ... CGFloat.greatestFiniteMagnitude / 4
            let isRightToLeft = horizontalRange(ofWord: line.words.lowerBound, in: line).lowerBound
                > horizontalRange(ofWord: line.words.upperBound - 1, in: line).lowerBound
            draw(line, in: context, color: isRightToLeft ? upcoming : spoken, clip: before)
            draw(line, in: context, color: highlight, clip: current)
            draw(line, in: context, color: isRightToLeft ? spoken : upcoming, clip: after)
        }
    }

    private func draw(_ line: Line, in context: CGContext, color: CGColor, clip: ClosedRange<CGFloat>?) {
        context.saveGState()
        if let clip {
            let left = max(clip.lowerBound, -lineHeight)
            let right = min(clip.upperBound, width + lineHeight)
            context.clip(to: CGRect(x: left, y: line.top - lineHeight, width: max(0, right - left), height: lineHeight * 3))
        }
        context.setFillColor(color)
        context.textPosition = CGPoint(x: line.x, y: line.top + ascent)
        CTLineDraw(line.ctLine, context)
        context.restoreGState()
    }
}
