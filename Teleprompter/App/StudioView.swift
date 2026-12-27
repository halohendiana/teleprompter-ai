import SwiftUI

/// Kamera di belakang, naskah melayang di bagian atas dekat lensa.
struct StudioView: View {
    @ObservedObject var settings: PrompterSettings
    @StateObject private var engine: PrompterEngine
    @StateObject private var camera = CameraRecorder()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsSettings = false

    init(settings: PrompterSettings) {
        self.settings = settings
        _engine = StateObject(wrappedValue: PrompterEngine(settings: settings))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(session: camera.session, cameraID: "\(camera.position.rawValue)-\(camera.isReady)")
                .ignoresSafeArea()
            GeometryReader { geometry in
                VStack(spacing: 8) {
                    PrompterTextView(engine: engine, settings: settings)
                        .background(.black.opacity(settings.backdrop), in: RoundedRectangle(cornerRadius: 20))
                        .frame(height: geometry.size.height * settings.panelHeight)
                    if let notice = engine.notice { NoticeLabel(text: notice) }
                    Spacer(minLength: 0)
                    controls
                }
                .padding(.horizontal, 8)
            }
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .onAppear(perform: begin)
        .onDisappear(perform: end)
        .onChange(of: settings.mode) { engine.applySettings() }
        .onChange(of: settings.language) { engine.applySettings() }
        .onChange(of: scenePhase) {
            // iOS menghentikan kamera di latar belakang, jadi rekaman ditutup rapi lebih dulu.
            if scenePhase == .background {
                camera.stopRecording()
                engine.pause()
            }
        }
        .sheet(isPresented: $showsSettings) { SettingsSheet(settings: settings) }
        .alert("Rekaman", isPresented: Binding(get: { camera.saveResult != nil }, set: { if !$0 { camera.saveResult = nil } })) {
            Button("OK") {}
        } message: {
            switch camera.saveResult {
            case .failed(let reason): Text("Video tidak tersimpan. \(reason)")
            default: Text("Video tersimpan di aplikasi Foto.")
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            control("Tutup", icon: "xmark") { dismiss() }
            control("Perkecil teks", icon: "textformat.size.smaller") { resize(-2) }
            control("Perbesar teks", icon: "textformat.size.larger") { resize(2) }
            control(engine.isRunning ? "Jeda teks" : "Jalankan teks", icon: engine.isRunning ? "pause.fill" : "play.fill") { engine.toggle() }
            recordButton
            control("Tukar kamera", icon: "arrow.triangle.2.circlepath.camera") { camera.flip() }
                .disabled(camera.isRecording)
            control("Pengaturan", icon: "slider.horizontal.3") { showsSettings = true }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: 560)
        .background(.black.opacity(0.55), in: Capsule())
        .overlay(alignment: .top) {
            if let start = camera.recordingStart {
                Text(start, style: .timer)
                    .font(.footnote.monospacedDigit().bold())
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.red, in: Capsule())
                    .offset(y: -30)
            }
        }
        .foregroundStyle(.white)
    }

    private var recordButton: some View {
        Button {
            if camera.isRecording {
                camera.stopRecording()
                engine.pause()
            } else {
                camera.startRecording()
                engine.start()
            }
        } label: {
            ZStack {
                Circle().stroke(.white, lineWidth: 3).frame(width: 52, height: 52)
                RoundedRectangle(cornerRadius: camera.isRecording ? 5 : 21)
                    .fill(.red)
                    .frame(width: camera.isRecording ? 24 : 42, height: camera.isRecording ? 24 : 42)
            }
            .frame(maxWidth: .infinity)
        }
        .disabled(!camera.isReady)
        .opacity(camera.isReady ? 1 : 0.4)
        .accessibilityLabel(camera.isRecording ? "Berhenti merekam" : "Mulai merekam")
    }

    private func control(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title3).frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
        }
        .accessibilityLabel(title)
    }

    private func resize(_ change: Double) {
        let range = PrompterSettings.fontRange
        settings.fontSize = min(max(settings.fontSize + change, range.lowerBound), range.upperBound)
    }

    private func begin() {
        UIApplication.shared.isIdleTimerDisabled = true
        let speech = engine.speech
        camera.onAudio = { speech.append($0) }
        Permissions.requestVoice(for: engine) { camera.start() }
    }

    private func end() {
        UIApplication.shared.isIdleTimerDisabled = false
        engine.pause()
        camera.stop()
    }
}

struct NoticeLabel: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.footnote)
            .foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
    }
}
