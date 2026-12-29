import Foundation

nonisolated enum ImageMaskStyle: String, CaseIterable, Identifiable {
    case black
    case blur
    case pixelate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .black: return "Заливка"
        case .blur: return "Размытие"
        case .pixelate: return "Мозаика"
        }
    }
}

nonisolated struct RedactionRect: Identifiable, Equatable {
    let id = UUID()
    var normalizedRect: CGRect
    var label: String
    var category: RedactionCategory = .manual
    var isEnabled: Bool = true
    var isManual: Bool = true
}
