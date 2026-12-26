import AppKit
import UniformTypeIdentifiers

@MainActor
struct RadialMenuDispatcher {
    func click(_ item: any MenuItem) {
        if let button = item as? any Tappable {
            run { try await button.tap() }
        } else if let target = item as? any FileAccepting {
            run {
                guard let files = await pickFiles(target.allowedTypes) else { return }
                try await target.handle(files)
            }
        }
    }
    
    private static let openPanel: NSOpenPanel = {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
//        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        return panel
    }()

    private func pickFiles(_ types: [UTType]) async -> [URL]? {
        await withCheckedContinuation { continuation in
            let panel = Self.openPanel
            panel.allowedContentTypes = types
            NSApp.activate()
            panel.begin { response in
                continuation.resume(returning: response == .OK ? panel.urls : nil)
            }
        }
    }
    
    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        Task {
            do { try await action() }
            catch { NSAlert(error: error).runModal() }
        }
    }
    
    func drop(_ files: [URL], on target: any FileAccepting) -> Bool {
        guard files.allSatisfy(target.accepts) else { return false }
        run { try await target.handle(files) }
        
        return true
    }
}
