import XCTest
@testable import Teleprompter

final class SpeechMatcherTests: XCTestCase {
    private let script = """
    Halo semuanya, selamat datang kembali di channel saya. Hari ini kita akan membahas cara membuat \
    video yang menarik dengan iPhone. Pertama, siapkan naskah yang singkat dan jelas. Kedua, pastikan \
    pencahayaan cukup terang. Ketiga, bicaralah dengan tenang seperti sedang mengobrol dengan teman. \
    Kalau video ini bermanfaat, jangan lupa bagikan ke teman kalian. Sampai jumpa di video berikutnya.
    """

    private lazy var words = ScriptText(script).words.map(\.normalized)

    /// Memberi ucapan sedikit demi sedikit, seperti hasil sementara dari pengenal suara.
    private func speak(_ text: String, to matcher: inout SpeechMatcher) -> [Int] {
        let spoken = ScriptText.normalizedWords(in: text)
        return spoken.indices.map { index in
            matcher.update(spoken: Array(spoken[...index]))
            return matcher.position
        }
    }

    func testFollowsExactReadingWordByWord() {
        var matcher = SpeechMatcher(script: words)
        XCTAssertEqual(speak(script, to: &matcher), Array(1...words.count))
    }

    func testSurvivesMisheardMissingAndExtraWords() {
        var matcher = SpeechMatcher(script: words)
        let heard = "halo semua nya selamat datang di chanel saya eh hari ini kita bahas cara membuat vidio yang menarik dengan ipon"
        let positions = speak(heard, to: &matcher)
        XCTAssertEqual(positions, positions.sorted(), "Posisi tidak boleh mundur")
        XCTAssertTrue((18...20).contains(matcher.position), "Posisi akhir \(matcher.position)")
    }

    func testStaysPutDuringUnrelatedTalk() {
        var matcher = SpeechMatcher(script: words)
        _ = speak("halo semuanya selamat datang", to: &matcher)
        let before = matcher.position
        _ = speak("sebentar ya tolong matikan kipas anginnya dulu berisik sekali", to: &matcher)
        XCTAssertEqual(matcher.position, before)
    }

    func testSingleCommonWordDoesNotJumpFar() {
        var matcher = SpeechMatcher(script: words)
        _ = speak("teman", to: &matcher)
        XCTAssertEqual(matcher.position, 0)
    }

    func testReturnsWhenSentenceIsRepeated() {
        var matcher = SpeechMatcher(script: words)
        _ = speak("halo semuanya selamat datang kembali di channel saya", to: &matcher)
        XCTAssertEqual(matcher.position, 8)
        _ = speak("halo semuanya selamat datang", to: &matcher)
        XCTAssertEqual(matcher.position, 4)
    }

    func testJumpsWhenParagraphIsSkipped() {
        var matcher = SpeechMatcher(script: words)
        _ = speak("halo semuanya", to: &matcher)
        _ = speak("kalau video ini bermanfaat jangan lupa", to: &matcher)
        XCTAssertEqual(matcher.position, words.firstIndex(of: "lupa")! + 1)
    }

    func testRepeatedWordsAdvanceOnceEach() {
        let text = "anak-anak suka lari-lari di taman"
        var matcher = SpeechMatcher(script: ScriptText(text).words.map(\.normalized))
        XCTAssertEqual(speak("anak-anak suka lari-lari di taman", to: &matcher), Array(1...7))
    }

    func testLongScriptIsFastEnough() {
        let long = Array(repeating: words, count: 60).flatMap { $0 }
        var matcher = SpeechMatcher(script: long)
        let start = Date()
        for _ in 0..<20 { matcher.update(spoken: ["kata", "yang", "tidak", "pernah", "tertulis", "disini", "sama", "sekali"]) }
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
    }
}
