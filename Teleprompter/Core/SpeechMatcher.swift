import Foundation

/// Mencari posisi pembaca di naskah dari kata-kata terakhir yang terdengar.
///
/// Beberapa kata terakhir disejajarkan dengan naskah (local alignment), sehingga kata yang
/// salah dengar, terlewat, atau ditambahkan pembaca tidak membuat posisi meloncat.
struct SpeechMatcher {
    /// Naskah sebagai nomor kata di `vocabulary`, supaya tiap kata unik cukup dibandingkan sekali.
    private let script: [Int]
    private let vocabulary: [[Character]]
    /// Indeks kata berikutnya yang harus diucapkan.
    private(set) var position = 0

    private static let tailLength = 8
    private static let lookBehind = 14
    private static let lookAhead = 30

    init(script: [String]) {
        var numbers: [String: Int] = [:]
        var vocabulary: [[Character]] = []
        self.script = script.map { word in
            if let known = numbers[word] { return known }
            numbers[word] = vocabulary.count
            vocabulary.append(Array(word))
            return vocabulary.count - 1
        }
        self.vocabulary = vocabulary
    }

    mutating func seek(to index: Int) {
        position = min(max(index, 0), script.count)
    }

    /// - Parameter spoken: semua kata yang terdengar sejauh ini, sudah dinormalisasi.
    /// - Returns: `true` bila posisi berubah.
    @discardableResult
    mutating func update(spoken: [String]) -> Bool {
        let tail = Array(spoken.suffix(Self.tailLength))
        guard !tail.isEmpty, !script.isEmpty else { return false }

        // similarities[i][n]: kemiripan kata terdengar ke-i dengan kata nomor n.
        let similarities = tail.enumerated().map { index, heard in
            let heard = Array(heard)
            return vocabulary.map { Self.similarity(heard: heard, expected: $0, mayBePartial: index == tail.count - 1) }
        }

        let nearby = max(0, position - Self.lookBehind)..<min(script.count, position + Self.lookAhead)
        let found = bestEnd(of: similarities, in: nearby, minimumMatches: nil)
            // Pembaca mungkin melompati paragraf: cari di seluruh naskah, dengan bukti lebih kuat.
            ?? bestEnd(of: similarities, in: script.indices, minimumMatches: 4)

        guard let found, found != position else { return false }
        position = found
        return true
    }

    private struct Cell {
        var score = 0.0
        var matches = 0
        /// Panjang kata terakhir yang cocok; kata pendek adalah bukti yang lemah.
        var lastLength = 0
        var endsOnMatch = false
    }

    private func bestEnd(of tail: [[Double]], in window: Range<Int>, minimumMatches: Int?) -> Int? {
        guard !window.isEmpty else { return nil }
        var previous = [Cell](repeating: Cell(), count: window.count + 1)
        var best: (score: Double, position: Int)?

        for (row, similarities) in tail.enumerated() {
            var current = [Cell](repeating: Cell(), count: window.count + 1)
            let isLastWord = row == tail.count - 1
            for column in 1...window.count {
                let expected = script[window.lowerBound + column - 1]
                let similarity = similarities[expected]

                var cell = Cell()
                let diagonal = previous[column - 1]
                if similarity > 0 {
                    cell = Cell(score: diagonal.score + similarity, matches: diagonal.matches + 1,
                                lastLength: vocabulary[expected].count, endsOnMatch: true)
                } else if diagonal.score > 0.6 {
                    cell = Cell(score: diagonal.score - 0.6, matches: diagonal.matches, lastLength: diagonal.lastLength)
                }
                let extraHeard = previous[column]
                if extraHeard.score - 0.6 > cell.score {
                    cell = Cell(score: extraHeard.score - 0.6, matches: extraHeard.matches, lastLength: extraHeard.lastLength)
                }
                let skippedInScript = current[column - 1]
                if skippedInScript.score - 0.5 > cell.score {
                    cell = Cell(score: skippedInScript.score - 0.5, matches: skippedInScript.matches, lastLength: skippedInScript.lastLength)
                }
                current[column] = cell

                // Hanya kecocokan di dua kata terdengar terakhir yang menunjukkan posisi sekarang.
                guard cell.endsOnMatch, row >= tail.count - 2 else { continue }
                let candidate = window.lowerBound + column
                let distance = candidate - position
                let needed = minimumMatches ?? Self.matchesNeeded(distance: distance, wordLength: cell.lastLength)
                guard cell.matches >= needed else { continue }

                let penalty = distance >= 0 ? 0.04 * Double(distance) : 0.5 + 0.1 * Double(-distance)
                let staleness = isLastWord ? 0 : 0.3
                let score = cell.score - staleness - (minimumMatches == nil ? penalty : 0)
                if score > 0, score > (best?.score ?? 0) {
                    best = (score, candidate)
                }
            }
            previous = current
        }
        return best?.position
    }

    /// Makin jauh loncatannya, makin banyak kata cocok yang diperlukan.
    private static func matchesNeeded(distance: Int, wordLength: Int) -> Int {
        switch distance {
        case ..<0: return 3
        case 0...2: return 1
        case 3...4: return wordLength >= 5 ? 1 : 2
        case 5...12: return 2
        default: return 3
        }
    }

    private static func similarity(heard: [Character], expected: [Character], mayBePartial: Bool) -> Double {
        if heard == expected { return 1 }
        let shorter = min(heard.count, expected.count)
        let longer = max(heard.count, expected.count)
        guard shorter >= 4 else { return 0 }
        if mayBePartial, expected.starts(with: heard) { return 0.7 }
        guard Double(shorter) / Double(longer) >= 0.7 else { return 0 }
        let ratio = 1 - Double(editDistance(heard, expected)) / Double(longer)
        return ratio >= 0.7 ? ratio : 0
    }

    private static func editDistance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for i in 1...a.count {
            var diagonal = row[0]
            row[0] = i
            for j in 1...b.count {
                let substitution = diagonal + (a[i - 1] == b[j - 1] ? 0 : 1)
                diagonal = row[j]
                row[j] = min(substitution, row[j] + 1, row[j - 1] + 1)
            }
        }
        return row[b.count]
    }
}
