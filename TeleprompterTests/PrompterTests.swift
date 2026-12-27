import XCTest
@testable import Teleprompter

final class PrompterTests: XCTestCase {
    private let text = "Baris pertama naskah ini cukup panjang untuk dipotong.\n\nParagraf kedua dimulai di sini."

    private func makeSettings(_ mode: ScrollMode) -> PrompterSettings {
        let name = "test-\(UUID().uuidString)"
        let settings = PrompterSettings(store: UserDefaults(suiteName: name)!)
        settings.script = text
        settings.mode = mode
        return settings
    }

    func testEveryWordBelongsToExactlyOneLine() {
        let script = ScriptText(text)
        for size in [18.0, 34, 96] {
            let layout = PrompterLayout(script: script, width: 300, fontSize: size)
            XCTAssertEqual(layout.lines.flatMap { Array($0.words) }, Array(script.words.indices), "Ukuran \(size)")
        }
    }

    func testLargerFontNeedsMoreLines() {
        let script = ScriptText(text)
        let small = PrompterLayout(script: script, width: 300, fontSize: 18)
        let large = PrompterLayout(script: script, width: 300, fontSize: 60)
        XCTAssertGreaterThan(large.lines.count, small.lines.count)
    }

    func testOffsetNeverMovesUpWhileReading() {
        let script = ScriptText(text)
        let layout = PrompterLayout(script: script, width: 300, fontSize: 34)
        let offsets = stride(from: 0.0, through: Double(script.words.count), by: 0.25).map(layout.offset)
        XCTAssertEqual(offsets, offsets.sorted())
    }

    func testSteadyModeUsesWordsPerMinute() {
        let settings = makeSettings(.steady)
        settings.wordsPerMinute = 120
        let engine = PrompterEngine(settings: settings)
        engine.start()
        for _ in 0..<20 { engine.advance(by: 0.1) }
        XCTAssertEqual(engine.position, 4, accuracy: 0.01)
    }

    func testVoiceModeWaitsForSpeechAndFallsBackWithoutMicrophone() {
        let engine = PrompterEngine(settings: makeSettings(.voice))
        engine.setMicrophoneProblem("dipakai aplikasi lain")
        engine.start()
        XCTAssertFalse(engine.isFollowingVoice)
        engine.advance(by: 1)
        XCTAssertGreaterThan(engine.position, 0, "Tanpa mikrofon teks tetap berjalan")
    }

    func testSettingsAreRemembered() {
        let store = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        let settings = PrompterSettings(store: store)
        settings.fontSize = 52
        settings.script = "Tes"
        let reopened = PrompterSettings(store: store)
        XCTAssertEqual(reopened.fontSize, 52)
        XCTAssertEqual(reopened.script, "Tes")
    }
}
