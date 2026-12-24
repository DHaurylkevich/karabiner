import AppKit
import UniformTypeIdentifiers

struct RedactionButton: FileAccepting {
    let id = "translator.clipboard"
    let title = "Скрыть"
    let icon = "character.bubble"
    let allowedTypes: [UTType] = [.item]

    func handle(_ files: [URL]) async throws {
        let paths = files
            .map { $0.path(percentEncoded: false) }
            .joined(separator: "\n")

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(paths, forType: .string)
    }
}
