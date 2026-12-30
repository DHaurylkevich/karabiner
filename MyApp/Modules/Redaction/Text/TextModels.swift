import Foundation

nonisolated struct TextFinding: Identifiable {
    let id = UUID()
    let range: Range<String.Index>
    let value: String
    let category: RedactionCategory
    var isEnabled: Bool = true
    let isManual: Bool
}

nonisolated enum TextMaskStyle: String, CaseIterable, Identifiable {
    case block
    case stars
    case label

    var id: String { rawValue }

    var title: String {
        switch self {
        case .block: return "Блоки"
        case .stars: return "Звёздочки"
        case .label: return "Метка"
        }
    }
}
