import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct RedactionButton: FileAccepting {
    let id = "redaction.file"
    let title = "Скрыть"
    let icon = "eye.slash"
    let allowedTypes: [UTType] = [.text, .image, .pdf]
    let service: RedactionService
    private let windowController = ToolWindowController()
    
    func handle(_ files: [URL]) async throws {
        guard let url = files.first else { return }
    
        let document = try await service.redaction(url)
        
        if case .text(let text) = document.payload {
            let findings = service.detectFindings(in: text)
            windowController.show(
                title: "Скрытие — \(url.lastPathComponent)",
                autosaveName: "RedactionTextWindow"
            ) {
                RedactionTextView(
                    sourceURL: url,
                    originalText: text,
                    initialFindings: findings,
                    service: service,
                    onClose: { windowController.close() }
                )
            }
        }
    }
}

