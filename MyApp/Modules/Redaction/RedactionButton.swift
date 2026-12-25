import AppKit
import UniformTypeIdentifiers

struct RedactionButton: FileAccepting {
    let id = "redaction.file"
    let title = "Скрыть"
    let icon = "eye.slash"
    let allowedTypes: [UTType] = [.text, .image, .pdf]
    let service: RedactionService

    func handle(_ files: [URL]) async throws {
        for url in files {
            let result = try await service.redaction(url)
            print("Redaction:", url.lastPathComponent, "→", result)
        }
    }
}
