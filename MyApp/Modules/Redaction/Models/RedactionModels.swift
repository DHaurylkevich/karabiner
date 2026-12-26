import CoreGraphics
import Foundation

nonisolated enum DocumentPayload {
    case text(String)
    case image(CGImage)
    case pdf(URL)

    var formatTitle: String {
        switch self {
        case .text: return "Текст"
        case .image: return "Фото"
        case .pdf: return "PDF"
        }
    }
}

nonisolated struct ImportedDocument {
    let url: URL
    let payload: DocumentPayload
}

nonisolated enum RedactionCategory: String, CaseIterable {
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

nonisolated enum RedactionError: LocalizedError {
    case isDirectory(URL)
    case notReadable(URL)
    case unsupportedFormat(URL)
    case emptyFile(URL)
    case unreadableText(URL)
    case unreadableImage(URL)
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
        case .unreadableImage(let url):
            return "Не удалось открыть изображение «\(url.lastPathComponent)»."
        case .formatNotReady(let title):
            return "Обработка формата «\(title)» ещё в разработке."
        }
    }
}
