import AVFoundation
import SwiftUI

/// Pratinjau dan kendali jendela yang melayang di atas aplikasi lain.
struct FloatingView: View {
    @ObservedObject var settings: PrompterSettings
    @StateObject private var engine: PrompterEngine
    @StateObject private var window: FloatingWindow
    @State private var microphone = MicrophoneInput()
    @Environment(\.dismiss) private var dismiss

    init(settings: PrompterSettings) {
        self.settings = settings
        let engine = PrompterEngine(settings: settings)
        _engine = StateObject(wrappedValue: engine)
        _window = StateObject(wrappedValue: FloatingWindow(engine: engine))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    DisplayLayerView(displayLayer: window.displayLayer)
                        .aspectRatio(settings.shape.size, contentMode: .fit)
                        .frame(maxHeight: 320)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    if let notice = window.problem ?? engine.notice { NoticeLabel(text: notice) }
                    buttons
                    options
                    Text("Mulai teks, tekan Layangkan, lalu buka aplikasi lain. Jendela bisa digeser dan dicubit. Bila aplikasi lain mengambil mikrofon, misalnya saat Kamera merekam video, teks otomatis berjalan dengan kecepatan tetap.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("Jendela melayang")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Tutup") { dismiss() } }
            }
        }
        .onAppear(perform: begin)
        .onDisappear(perform: end)
        .onChange(of: settings.mode) { engine.applySettings() }
        .onChange(of: settings.language) { engine.applySettings() }
        .onChange(of: engine.isRunning) { window.playbackChanged() }
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            Button { engine.toggle() } label: {
                Label(engine.isRunning ? "Jeda" : "Mulai", systemImage: engine.isRunning ? "pause.fill" : "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button { window.toggle() } label: {
                Label(window.isFloating ? "Tutup jendela" : "Layangkan", systemImage: window.isFloating ? "pip.exit" : "pip.enter")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!window.isPossible)
        }
        .controlSize(.large)
    }

    private var options: some View {
        VStack(spacing: 14) {
            Picker("Mode", selection: $settings.mode) {
                ForEach(ScrollMode.allCases) { Text($0.title).tag($0) }
            }
            Picker("Bentuk", selection: $settings.shape) {
                ForEach(FloatingShape.allCases) { Text($0.title).tag($0) }
            }
            LabeledContent("Ukuran teks") {
                Slider(value: $settings.floatingFontSize, in: PrompterSettings.floatingFontRange, step: 1)
            }
            LabeledContent("Kecepatan") {
                Slider(value: $settings.wordsPerMinute, in: PrompterSettings.speedRange, step: 5)
            }
        }
        .pickerStyle(.segmented)
    }

    private func begin() {
        let speech = engine.speech
        microphone.onBuffer = { speech.append($0) }
        microphone.onAvailability = { [weak engine] available in
            engine?.setMicrophoneProblem(available ? nil : "Mikrofon dipakai aplikasi lain. Teks berjalan dengan kecepatan tetap.")
        }
        Permissions.requestVoice(for: engine) {
            microphone.start()
            window.activate()
        }
    }

    private func end() {
        engine.pause()
        window.deactivate()
        microphone.stop()
    }
}

private struct DisplayLayerView: UIViewRepresentable {
    let displayLayer: AVSampleBufferDisplayLayer

    func makeUIView(context: Context) -> Host {
        let host = Host()
        host.backgroundColor = .black
        host.layer.addSublayer(displayLayer)
        return host
    }

    func updateUIView(_ view: Host, context: Context) { view.setNeedsLayout() }

    final class Host: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.sublayers?.forEach { $0.frame = bounds }
            CATransaction.commit()
        }
    }
}
