import Foundation

enum DocumentPayload {
    case text(String)
    case image(URL)
    case pdf(URL)

    var formatTitle: String {
        switch self {
        case .text: return "Текст"
        case .image: return "Фото"
        case .pdf: return "PDF"
        }
    }
}

struct ImportedDocument {
    let url: URL
    let payload: DocumentPayload
}

enum RedactionCategory: String, CaseIterable {
    case email
    case phone
    case card
    case ip
    case secret
    case passport
    case manual

    var title: String {
        switch self {
        case .email: return "Email"
        case .phone: return "Телефон"
        case .card: return "Карта"
        case .ip: return "IP-адрес"
        case .secret: return "Ключ / токен"
        case .passport: return "Паспорт"
        case .manual: return "Вручную"
        }
    }
}

struct TextFinding: Identifiable {
    let id = UUID()
    let range: Range<String.Index>
    let value: String
    let category: RedactionCategory
    var isEnabled: Bool = true
    let isManual: Bool
}

enum TextMaskStyle: String, CaseIterable, Identifiable {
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

enum RedactionError: LocalizedError {
    case isDirectory(URL)
    case notReadable(URL)
    case unsupportedFormat(URL)
    case emptyFile(URL)
    case unreadableText(URL)
    case formatNotReady(String)

    var errorDescription: String? {
        switch self {
        case .isDirectory(let url):
            return "«\(url.lastPathComponent)» — это папка. Выберите один файл."
        case .notReadable(let url):
            return "Нет доступа к файлу «\(url.lastPathComponent)»."
        case .unsupportedFormat(let url):
            return "Формат файла «\(url.lastPathComponent)» пока не поддерживается."
        case .emptyFile(let url):
            return "Файл «\(url.lastPathComponent)» пуст."
        case .unreadableText(let url):
            return "Не удалось прочитать «\(url.lastPathComponent)» как текст."
        case .formatNotReady(let title):
            return "Обработка формата «\(title)» ещё в разработке."
        }
    }
}
