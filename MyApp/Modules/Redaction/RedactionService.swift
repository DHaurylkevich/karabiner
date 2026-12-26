import Foundation
import AppKit
import UniformTypeIdentifiers

struct RedactionService {
    private let textDetector = SensitiveTextDetector()
    
    func detectFindings(in text: String) -> [TextFinding] {
        textDetector.detect(in: text)
    }
//        url
//        1. Импорт документа
    func importDocument(from url: URL) throws -> ImportedDocument {
        let needsStop = url.startAccessingSecurityScopedResource()
        defer {
            if needsStop {
                url.stopAccessingSecurityScopedResource()
            }
        }
        
        let values = try url.resourceValues(forKeys: [.contentTypeKey, .isDirectoryKey])
        if values.isDirectory == true {
            throw RedactionError.isDirectory(url)
        }
        
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw RedactionError.notReadable(url)
        }
        
        guard let type = values.contentType else {
            throw RedactionError.unsupportedFormat(url)
        }
        
        if type.conforms(to: .pdf) {
            return ImportedDocument(url: url, payload: .pdf(url))
        }
        
        if type.conforms(to: .image) {
            return ImportedDocument(url: url, payload: .image(url))
        }
        
        if type.conforms(to: .text) {
            let text = try readText(from: url)
            return ImportedDocument(url: url, payload: .text(text))
        }
        
        throw RedactionError.unsupportedFormat(url)
    }
        
    func redaction(_ url: URL) async throws -> ImportedDocument {
        let doc = try importDocument(from: url)
        switch doc.payload {
        case .text:
            return doc
        case .image, .pdf:
            throw RedactionError.formatNotReady(doc.payload.formatTitle)
        }
    }

    private func readText(from url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        if data.isEmpty {
            throw RedactionError.emptyFile(url)
        }
        
        guard let text = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .windowsCP1251) else {
            throw RedactionError.unreadableText(url)
        }
        
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RedactionError.emptyFile(url)
        }
        
        return text
    }
    
    // Этап 7: применяем активные диапазоны и формируем скрытый текст
    func applyRedaction(
        to text: String,
        findings: [TextFinding],
        style: TextMaskStyle
    ) -> String {
        let active = findings
            .filter(\.isEnabled)
            .sorted { $0.range.lowerBound < $1.range.lowerBound }

        guard !active.isEmpty else { return text }

        var result = ""
        var cursor = text.startIndex

        for finding in active {
            guard finding.range.lowerBound >= cursor else { continue }
            result += text[cursor..<finding.range.lowerBound]
            result += maskedValue(for: finding, style: style)
            cursor = finding.range.upperBound
        }

        result += text[cursor...]
        return result
    }

    func maskedValue(for finding: TextFinding, style: TextMaskStyle) -> String {
        let length = min(max(finding.value.count, 3), 24)
        switch style {
        case .block: return String(repeating: "█", count: length)
        case .stars: return String(repeating: "*", count: length)
        case .label: return "[\(finding.category.title.uppercased())]"
        }
    }

    // Ручное доскрытие любой фразы (регистронезависимо, без пересечений)
    func addManualPhrase(
        _ rawPhrase: String,
        in text: String,
        existing: [TextFinding]
    ) -> [TextFinding] {
        let phrase = rawPhrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !phrase.isEmpty else { return existing }

        var additions: [TextFinding] = []
        var searchRange = text.startIndex..<text.endIndex

        while let found = text.range(of: phrase, options: [.caseInsensitive], range: searchRange) {
            let overlaps = existing.contains { $0.range.overlaps(found) }
                || additions.contains { $0.range.overlaps(found) }
            if !overlaps {
                additions.append(
                    TextFinding(
                        range: found,
                        value: String(text[found]),
                        category: .manual,
                        isManual: true
                    )
                )
            }
            searchRange = found.upperBound..<text.endIndex
        }

        guard !additions.isEmpty else { return existing }
        return (existing + additions).sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    // Этап 8: асинхронное сохранение через NSSavePanel (оригинал не перезаписываем)
    @MainActor
    func saveText(_ text: String, suggestedFrom sourceURL: URL) async throws -> URL? {
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let ext = sourceURL.pathExtension.isEmpty ? "txt" : sourceURL.pathExtension

        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(baseName)_redacted.\(ext)"
        panel.directoryURL = sourceURL.deletingLastPathComponent()
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [UTType(filenameExtension: ext) ?? .plainText]

        let savedURL: URL? = await withCheckedContinuation { continuation in
            panel.begin { response in
                continuation.resume(returning: response == .OK ? panel.url : nil)
            }
        }

        guard let savedURL else { return nil }
        try text.write(to: savedURL, atomically: true, encoding: .utf8)
        return savedURL
    }
//
//           Получение файла, проверка доступности, определение формата.
//        2. Извлечение содержимого (Extraction)
//           
//           Получение текста и информации о расположении его частей в исходном документе.
//        3. Анализ содержимого (Detection)
//           
//           Поиск потенциально конфиденциальной информации.
//        4. Формирование предложений (Mapping)
//           
//           Преобразование найденных фрагментов в конкретные области исходного документа.
//        5. Предварительный просмотр (Preview)
//           
//           Отображение найденной информации пользователю с визуальным выделением.
//        6. Проверка пользователем (Review)
//           
//           Подтверждение, отклонение, изменение найденных областей и добавление собственных.
//        7. Редактирование (Redaction)
//           
//           Физическое удаление или необратимое закрытие выбранной информации.
//        8. Экспорт (Export)
//           
//           Создание нового документа и проверка результата.
//    А и надо будет добавить детальную подсветку найденных персональных данных (email, телефоны, IP) прямо в предпросмотре текста в модуле скрытия.
}

