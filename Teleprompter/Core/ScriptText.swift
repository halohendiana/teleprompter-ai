import Foundation

/// Naskah yang sudah dipecah menjadi kata, lengkap dengan posisinya di teks asli.
struct ScriptText: Equatable {
    struct Word: Equatable {
        let range: NSRange
        let normalized: String
    }

    let text: String
    let words: [Word]

    init(_ text: String) {
        self.text = text
        self.words = Self.split(text)
    }

    /// Dipakai juga untuk hasil pengenalan suara, supaya keduanya dipecah dengan aturan yang sama.
    static func normalizedWords(in text: String) -> [String] {
        split(text).map(\.normalized)
    }

    private static let wordPattern = try! NSRegularExpression(
        pattern: "[\\p{L}\\p{N}\\p{M}]+(?:['’][\\p{L}\\p{N}\\p{M}]+)*"
    )

    private static func split(_ text: String) -> [Word] {
        let source = text as NSString
        let whole = NSRange(location: 0, length: source.length)
        return wordPattern.matches(in: text, range: whole).map { match in
            let normalized = source.substring(with: match.range)
                .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .replacingOccurrences(of: "’", with: "")
                .replacingOccurrences(of: "'", with: "")
            return Word(range: match.range, normalized: normalized)
        }
    }
}
