import Foundation

enum ScrollMode: String, CaseIterable, Identifiable {
    case voice, steady
    var id: String { rawValue }
    var title: String { self == .voice ? "Ikuti suara" : "Kecepatan tetap" }
}

enum FloatingShape: String, CaseIterable, Identifiable {
    case bar, wide, tall
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bar: return "Pipih"
        case .wide: return "Lebar"
        case .tall: return "Tinggi"
        }
    }
    var size: CGSize {
        switch self {
        case .bar: return CGSize(width: 360, height: 140)
        case .wide: return CGSize(width: 360, height: 204)
        case .tall: return CGSize(width: 300, height: 400)
        }
    }
}

/// Pengaturan dan naskah, tersimpan otomatis di iPhone.
final class PrompterSettings: ObservableObject {
    static let fontRange: ClosedRange<Double> = 18...96
    static let floatingFontRange: ClosedRange<Double> = 14...60
    static let speedRange: ClosedRange<Double> = 60...240
    static let languages = [("id-ID", "Indonesia"), ("en-US", "Inggris"), ("ms-MY", "Melayu")]

    private let store: UserDefaults

    @Published var script: String { didSet { store.set(script, forKey: "script") } }
    @Published var fontSize: Double { didSet { store.set(fontSize, forKey: "fontSize") } }
    @Published var floatingFontSize: Double { didSet { store.set(floatingFontSize, forKey: "floatingFontSize") } }
    @Published var mode: ScrollMode { didSet { store.set(mode.rawValue, forKey: "mode") } }
    @Published var wordsPerMinute: Double { didSet { store.set(wordsPerMinute, forKey: "wordsPerMinute") } }
    @Published var language: String { didSet { store.set(language, forKey: "language") } }
    @Published var backdrop: Double { didSet { store.set(backdrop, forKey: "backdrop") } }
    @Published var panelHeight: Double { didSet { store.set(panelHeight, forKey: "panelHeight") } }
    @Published var shape: FloatingShape { didSet { store.set(shape.rawValue, forKey: "shape") } }

    init(store: UserDefaults = .standard) {
        self.store = store
        func number(_ key: String, _ fallback: Double) -> Double { store.object(forKey: key) as? Double ?? fallback }
        script = store.string(forKey: "script") ?? ""
        fontSize = number("fontSize", 34)
        floatingFontSize = number("floatingFontSize", 26)
        mode = store.string(forKey: "mode").flatMap(ScrollMode.init) ?? .voice
        wordsPerMinute = number("wordsPerMinute", 130)
        language = store.string(forKey: "language") ?? "id-ID"
        backdrop = number("backdrop", 0.55)
        panelHeight = number("panelHeight", 0.5)
        shape = store.string(forKey: "shape").flatMap(FloatingShape.init) ?? .wide
    }
}
