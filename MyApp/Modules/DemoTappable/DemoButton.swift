import AppKit

struct DemoButton: Tappable {
    let id = "demo.note"
    let title = "Заметка"
    let icon = "note.text"
    let service: DemoService

    func tap() async throws {
        let pasteboard = NSPasteboard.general
        guard let text = pasteboard.string(forType: .string) else { return }
        let result = try await service.tap(text)
        pasteboard.clearContents()
        pasteboard.setString(result, forType: .string)
    }
}
