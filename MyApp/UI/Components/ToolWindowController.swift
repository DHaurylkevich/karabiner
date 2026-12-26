import AppKit
import SwiftUI

@MainActor
final class ToolWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var onClose: (() -> Void)?

    func show<Content: View>(
        title: String,
        size: NSSize = NSSize(width: 860, height: 560),
        minSize: NSSize = NSSize(width: 640, height: 420),
        autosaveName: String? = nil,
        onClose: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.onClose = onClose

        let window = makeOrReuseWindow(
            title: title,
            size: size,
            minSize: minSize,
            autosaveName: autosaveName
        )
        window.title = title
        window.contentView = NSHostingView(rootView: content())

        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
        onClose = nil
    }

    private func makeOrReuseWindow(
        title: String,
        size: NSSize,
        minSize: NSSize,
        autosaveName: String?
    ) -> NSWindow {
        if let window { return window }

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = title
        window.minSize = minSize
        window.isReleasedWhenClosed = false
        window.delegate = self

        // Сначала пытаемся восстановить сохранённую позицию, и только иначе центрируем
        if let autosaveName, window.setFrameAutosaveName(autosaveName) {
            // позиция восстановлена
        } else {
            window.center()
        }

        self.window = window
        return window
    }
}
