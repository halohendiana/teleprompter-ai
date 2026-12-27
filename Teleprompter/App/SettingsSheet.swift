import SwiftUI

struct SettingsSheet: View {
    @ObservedObject var settings: PrompterSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Gerakan teks") {
                    Picker("Mode", selection: $settings.mode) {
                        ForEach(ScrollMode.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Bahasa suara", selection: $settings.language) {
                        ForEach(PrompterSettings.languages, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    slider("Kecepatan tetap", value: $settings.wordsPerMinute, in: PrompterSettings.speedRange, step: 5,
                           label: "\(Int(settings.wordsPerMinute)) kata/menit")
                }
                Section("Layar rekam") {
                    slider("Ukuran teks", value: $settings.fontSize, in: PrompterSettings.fontRange, step: 1,
                           label: "\(Int(settings.fontSize))")
                    slider("Tinggi area teks", value: $settings.panelHeight, in: 0.25...0.85, step: 0.05,
                           label: "\(Int(settings.panelHeight * 100))%")
                    slider("Gelap latar teks", value: $settings.backdrop, in: 0...1, step: 0.05,
                           label: "\(Int(settings.backdrop * 100))%")
                }
                Section("Jendela melayang") {
                    slider("Ukuran teks", value: $settings.floatingFontSize, in: PrompterSettings.floatingFontRange, step: 1,
                           label: "\(Int(settings.floatingFontSize))")
                    Picker("Bentuk", selection: $settings.shape) {
                        ForEach(FloatingShape.allCases) { Text($0.title).tag($0) }
                    }
                }
            }
            .navigationTitle("Pengaturan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Selesai") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }

    private func slider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double, label: String) -> some View {
        VStack(alignment: .leading) {
            LabeledContent(title, value: label)
            Slider(value: value, in: range, step: step) { Text(title) }
        }
    }
}
