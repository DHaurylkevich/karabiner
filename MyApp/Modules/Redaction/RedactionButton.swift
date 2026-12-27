import UniformTypeIdentifiers

@MainActor
struct RedactionButton: FileAccepting {
    let id = "redaction.file"
    let title = "Скрыть"
    let icon = "eye.slash"
    let allowedTypes: [UTType] = [.text, .image, .pdf]

    let service: RedactionService
    let onOpen: @MainActor (ImportedDocument) -> Void

    func handle(_ files: [URL]) async throws {
        guard let url = files.first else { return }
        let service = self.service
        let document = try await Task.detached(priority: .userInitiated) {
            try service.loadDocument(from: url)
        }.value
        onOpen(document)
    }
}
