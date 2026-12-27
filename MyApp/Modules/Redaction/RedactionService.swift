import Foundation
import PDFKit
import UniformTypeIdentifiers

nonisolated struct RedactionService: Sendable {
    private let textDetector: SensitiveTextDetector
    let imageDetector: ImageTextDetector
    let imageRedactor: ImageRedactor
    let pdfRedactor: PDFRedactor

    init(
        textDetector: SensitiveTextDetector = SensitiveTextDetector(),
        imageRedactor: ImageRedactor = ImageRedactor(),
        imageDetector: ImageTextDetector? = nil,
        pdfRedactor: PDFRedactor? = nil
    ) {
        self.textDetector = textDetector
        self.imageRedactor = imageRedactor
        let resolvedImageDetector = imageDetector ?? ImageTextDetector(textDetector: textDetector)
        self.imageDetector = resolvedImageDetector
        self.pdfRedactor = pdfRedactor ?? PDFRedactor(
            textDetector: textDetector,
            imageDetector: resolvedImageDetector,
            imageRedactor: imageRedactor
        )
    }

    func detectFindings(in text: String) -> [TextFinding] {
        textDetector.detect(in: text)
    }

    func loadDocument(from url: URL) throws -> ImportedDocument {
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
            let data = try Data(contentsOf: url)
            guard !data.isEmpty else {
                throw RedactionError.emptyFile(url)
            }
            guard let document = PDFDocument(data: data), document.pageCount > 0 else {
                throw RedactionError.unreadablePDF(url)
            }
            return ImportedDocument(url: url, payload: .pdf(document))
        }

        if type.conforms(to: .image) {
            let data = try Data(contentsOf: url)
            guard !data.isEmpty else {
                throw RedactionError.emptyFile(url)
            }
            guard let cgImage = imageRedactor.loadNormalizedCGImage(from: data) else {
                throw RedactionError.unreadableImage(url)
            }
            return ImportedDocument(url: url, payload: .image(cgImage))
        }

        if type.conforms(to: .text) {
            let text = try readText(from: url)
            return ImportedDocument(url: url, payload: .text(text))
        }

        throw RedactionError.unsupportedFormat(url)
    }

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

    private func readText(from url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        guard !data.isEmpty else {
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
}
