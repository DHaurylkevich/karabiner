import AppKit
import UniformTypeIdentifiers

@MainActor
enum FileSaveDialog {
    static func pickURL(
        suggestedFrom sourceURL: URL,
        suffix: String = "_redacted",
        fileExtension: String? = nil,
        contentType: UTType? = nil
    ) async -> URL? {
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let ext = fileExtension ?? (sourceURL.pathExtension.isEmpty ? "txt" : sourceURL.pathExtension)

        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(baseName)\(suffix).\(ext)"
        panel.directoryURL = sourceURL.deletingLastPathComponent()
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [contentType ?? UTType(filenameExtension: ext) ?? .data]

        return await withCheckedContinuation { continuation in
            panel.begin { response in
                continuation.resume(returning: response == .OK ? panel.url : nil)
            }
        }
    }
}
