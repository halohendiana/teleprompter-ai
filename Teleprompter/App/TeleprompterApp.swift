import SwiftUI

@main
struct TeleprompterApp: App {
    @StateObject private var settings: PrompterSettings

    init() {
        let settings = PrompterSettings()
        #if DEBUG
        // Dipakai UI test untuk memulai dengan naskah tertentu.
        if let script = ProcessInfo.processInfo.environment["UITEST_SCRIPT"] {
            settings.script = script
            settings.fontSize = 34
            settings.mode = ProcessInfo.processInfo.environment["UITEST_MODE"].flatMap(ScrollMode.init) ?? .voice
        }
        #endif
        _settings = StateObject(wrappedValue: settings)
    }

    var body: some Scene {
        WindowGroup {
            EditorView(settings: settings)
                .tint(.orange)
        }
    }
}

enum Permissions {
    static func requestVoice(for engine: PrompterEngine, _ completion: @escaping () -> Void) {
        MicrophoneInput.requestPermission { granted in
            engine.setMicrophoneProblem(granted ? nil : "Izin mikrofon belum diberikan. Teks berjalan dengan kecepatan tetap.")
            SpeechFollower.requestPermission { _ in completion() }
        }
    }
}
