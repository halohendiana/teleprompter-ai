import SwiftUI

struct EditorView: View {
    private enum Destination: String, Identifiable {
        case studio, floating
        var id: String { rawValue }
    }

    @ObservedObject var settings: PrompterSettings
    @State private var destination: Destination?
    @State private var pendingPaste: String?
    @State private var showsSettings = false
    @FocusState private var isEditing: Bool

    private var wordCount: Int { ScriptText(settings.script).words.count }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                editor
                actions
            }
            .padding([.horizontal, .bottom])
            .navigationTitle("Naskah")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Pengaturan", systemImage: "slider.horizontal.3") { showsSettings = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    PasteButton(payloadType: String.self) { items in
                        guard let text = items.first, !text.isEmpty else { return }
                        DispatchQueue.main.async { paste(text) }
                    }
                    .labelStyle(.titleAndIcon)
                    .accessibilityIdentifier("paste")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Selesai") { isEditing = false }
                }
            }
        }
        .confirmationDialog("Naskah sudah ada isinya", isPresented: Binding(
            get: { pendingPaste != nil }, set: { if !$0 { pendingPaste = nil } }
        ), titleVisibility: .visible) {
            Button("Ganti naskah", role: .destructive) {
                if let pendingPaste { settings.script = pendingPaste }
            }
            Button("Tambahkan di akhir") {
                if let pendingPaste { settings.script += "\n\n" + pendingPaste }
            }
            Button("Batal", role: .cancel) {}
        }
        .sheet(isPresented: $showsSettings) {
            SettingsSheet(settings: settings)
        }
        .fullScreenCover(item: $destination) { destination in
            switch destination {
            case .studio: StudioView(settings: settings)
            case .floating: FloatingView(settings: settings)
            }
        }
    }

    private var editor: some View {
        TextEditor(text: $settings.script)
            .font(.title3)
            .focused($isEditing)
            .scrollContentBackground(.hidden)
            .padding(8)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
            .overlay(alignment: .topLeading) {
                if settings.script.isEmpty {
                    Text("Ketik naskah di sini, atau salin dari aplikasi lain lalu tekan tombol tempel di kanan atas.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .padding(16)
                        .allowsHitTesting(false)
                }
            }
            .accessibilityIdentifier("script")
    }

    private var actions: some View {
        VStack(spacing: 10) {
            if wordCount > 0 {
                let seconds = Int(Double(wordCount) / settings.wordsPerMinute * 60)
                Text("\(wordCount) kata, sekitar \(seconds / 60) menit \(seconds % 60) detik")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                Button { open(.studio) } label: {
                    Label("Rekam", systemImage: "video.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("open-studio")
                Button { open(.floating) } label: {
                    Label("Melayang", systemImage: "pip.enter").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("open-floating")
            }
            .controlSize(.large)
            .disabled(wordCount == 0)
        }
    }

    private func open(_ destination: Destination) {
        isEditing = false
        self.destination = destination
    }

    private func paste(_ text: String) {
        if wordCount == 0 { settings.script = text } else { pendingPaste = text }
    }
}
