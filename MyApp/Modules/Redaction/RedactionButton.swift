import UniformTypeIdentifiers

@MainActor
struct RedactionButton: FileAccepting {
    let id = "redaction.file"
    let title = "Скрыть"
    let icon = "eye.slash"
    let allowedTypes: [UTType] = [.text, .image, .pdf]

    let loader: DocumentLoader
    let onOpen: @MainActor (ImportedDocument) -> Void

    func handle(_ files: [URL]) async throws {
        guard let url = files.first else { return }
        let loader = self.loader
        let document = try await Task.detached(priority: .userInitiated) {
            try loader.load(from: url)
        }.value
        onOpen(document)
    }
}
