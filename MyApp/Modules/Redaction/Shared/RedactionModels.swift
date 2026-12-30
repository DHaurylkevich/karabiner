import CoreGraphics
import Foundation
import PDFKit

nonisolated enum DocumentPayload {
    case text(String)
    case image(CGImage)
    case pdf(PDFDocument)
}

nonisolated struct ImportedDocument {
    let url: URL
    let payload: DocumentPayload
}

nonisolated enum RedactionCategory: String, CaseIterable {
    case name
    case face
    case email
    case phone
    case card
    case iban
    case snils
    case passport
    case ip
    case secret
    case manual

    var title: String {
        switch self {
        case .name: return "Имя / ФИО"
        case .face: return "Лицо / фото"
        case .email: return "Email"
        case .phone: return "Телефон"
        case .card: return "Карта"
        case .iban: return "IBAN"
        case .snils: return "СНИЛС"
        case .passport: return "Паспорт"
        case .ip: return "IP-адрес"
        case .secret: return "Ключ / токен"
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
    case unreadablePDF(URL)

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
        case .unreadablePDF(let url):
            return "Не удалось открыть PDF «\(url.lastPathComponent)»."
        }
    }
}
