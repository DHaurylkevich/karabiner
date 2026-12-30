import SwiftUI

final class RedactionModule: ModuleContainer {
    private let textDetector: SensitiveTextDetector
    private let textRedactor: TextRedactor
    private let imageDetector: ImageTextDetector
    private let imageRedactor: ImageRedactor
    private let pdfRedactor: PDFRedactor
    private let windowController: ToolWindowController
    private(set) var items: [any MenuItem] = []

    init(
        textDetector: SensitiveTextDetector? = nil,
        textRedactor: TextRedactor? = nil,
        imageRedactor: ImageRedactor? = nil,
        imageDetector: ImageTextDetector? = nil,
        pdfRedactor: PDFRedactor? = nil,
        documentLoader: DocumentLoader? = nil
    ) {
        let resolvedTextDetector = textDetector ?? SensitiveTextDetector()
        let resolvedImageRedactor = imageRedactor ?? ImageRedactor()
        let resolvedImageDetector = imageDetector ?? ImageTextDetector(textDetector: resolvedTextDetector)
        let resolvedPDFRedactor = pdfRedactor ?? PDFRedactor(
            textDetector: resolvedTextDetector,
            imageDetector: resolvedImageDetector,
            imageRedactor: resolvedImageRedactor
        )
        let resolvedLoader = documentLoader ?? DocumentLoader(imageRedactor: resolvedImageRedactor)

        self.textDetector = resolvedTextDetector
        self.textRedactor = textRedactor ?? TextRedactor()
        self.imageRedactor = resolvedImageRedactor
        self.imageDetector = resolvedImageDetector
        self.pdfRedactor = resolvedPDFRedactor
        self.windowController = ToolWindowController()
        self.items = [
            RedactionButton(loader: resolvedLoader) { [weak self] document in
                self?.present(document)
            }
        ]
    }

    private func present(_ document: ImportedDocument) {
        let windowController = self.windowController

        switch document.payload {
        case .text(let text):
            let findings = textDetector.detect(in: text)
            let redactor = textRedactor

            windowController.show(
                title: "Скрытие — \(document.url.lastPathComponent)",
                autosaveName: "RedactionTextWindow"
            ) {
                RedactionTextView(
                    sourceURL: document.url,
                    originalText: text,
                    initialFindings: findings,
                    redactor: redactor,
                    onClose: { [weak windowController] in windowController?.close() }
                )
            }

        case .image(let cgImage):
            let redactor = imageRedactor
            let detector = imageDetector

            windowController.show(
                title: "Скрытие фото — \(document.url.lastPathComponent)",
                size: NSSize(width: 940, height: 640),
                autosaveName: "RedactionImageWindow"
            ) {
                RedactionImageView(
                    sourceURL: document.url,
                    baseImage: cgImage,
                    redactor: redactor,
                    detector: detector,
                    onClose: { [weak windowController] in windowController?.close() }
                )
            }

        case .pdf(let pdfDocument):
            let pdfRedactor = self.pdfRedactor
            let imageRedactor = self.imageRedactor

            windowController.show(
                title: "Скрытие PDF — \(document.url.lastPathComponent)",
                size: NSSize(width: 960, height: 660),
                autosaveName: "RedactionPDFWindow"
            ) {
                RedactionPDFView(
                    sourceURL: document.url,
                    document: pdfDocument,
                    pdfRedactor: pdfRedactor,
                    imageRedactor: imageRedactor,
                    onClose: { [weak windowController] in windowController?.close() }
                )
            }
        }
    }
}
