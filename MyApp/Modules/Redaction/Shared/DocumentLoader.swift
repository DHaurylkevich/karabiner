import Foundation
import PDFKit
import UniformTypeIdentifiers

nonisolated struct DocumentLoader: Sendable {
    private let imageRedactor: ImageRedactor

    init(imageRedactor: ImageRedactor = ImageRedactor()) {
        self.imageRedactor = imageRedactor
    }

    func load(from url: URL) throws -> ImportedDocument {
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
