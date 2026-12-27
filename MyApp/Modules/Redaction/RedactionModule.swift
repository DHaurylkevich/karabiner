import SwiftUI

final class RedactionModule: ModuleContainer {
    private let service: RedactionService
    private let windowController: ToolWindowController
    private(set) var items: [any MenuItem] = []

    init(service: RedactionService = RedactionService()) {
        self.service = service
        self.windowController = ToolWindowController()
        self.items = [
            RedactionButton(service: service) { [weak self] document in
                self?.present(document)
            }
        ]
    }

    private func present(_ document: ImportedDocument) {
        let windowController = self.windowController

        switch document.payload {
        case .text(let text):
            let findings = service.detectFindings(in: text)
            let service = self.service

            windowController.show(
                title: "Скрытие — \(document.url.lastPathComponent)",
                autosaveName: "RedactionTextWindow"
            ) {
                RedactionTextView(
                    sourceURL: document.url,
                    originalText: text,
                    initialFindings: findings,
                    service: service,
                    onClose: { [weak windowController] in windowController?.close() }
                )
            }

        case .image(let cgImage):
            let redactor = service.imageRedactor
            let detector = service.imageDetector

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
            let pdfRedactor = service.pdfRedactor
            let imageRedactor = service.imageRedactor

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
