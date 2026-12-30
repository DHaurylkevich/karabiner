import Foundation
import UniformTypeIdentifiers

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

nonisolated enum ImageExportFormat: String, CaseIterable, Identifiable {
    case png
    case jpeg
    case heic
    case tiff

    var id: String { rawValue }

    var title: String {
        switch self {
        case .png: return "PNG"
        case .jpeg: return "JPEG"
        case .heic: return "HEIC"
        case .tiff: return "TIFF"
        }
    }

    var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpeg: return "jpg"
        case .heic: return "heic"
        case .tiff: return "tiff"
        }
    }

    var utType: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .heic: return .heic
        case .tiff: return .tiff
        }
    }

    var supportsAlpha: Bool {
        switch self {
        case .png, .tiff: return true
        case .jpeg, .heic: return false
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
