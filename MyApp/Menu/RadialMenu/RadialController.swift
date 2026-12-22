import AppKit
import SwiftUI

@MainActor
final class RadialController {
    private var panel: RadialPanel?
    private var generation = 0

    @discardableResult
    func toggle(items: [RadialMenuItem]) -> Bool {
        if let panel, panel.isVisible {
            close()
            return false
        }

        show(items: items)
        return true
    }

    func show(items: [RadialMenuItem]) {
        generation += 1

        panel?.orderOut(nil)

        let panel = makePanel(items: items)
        positionCenteredOnCursor(panel: panel)

        panel.alphaValue = 0

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = RadialTokens.appearDuration
            panel.animator().alphaValue = 1
        }
    }

    func close() {
        guard let panel, panel.isVisible else { return }

        generation += 1
        let current = generation

        NSAnimationContext.runAnimationGroup { context in
            context.duration = RadialTokens.dismissDuration
            panel.animator().alphaValue = 0
        }

        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(RadialTokens.dismissDuration))

            guard let self,
                  self.generation == current,
                  let panel = self.panel else {
                return
            }

            panel.orderOut(nil)
            panel.alphaValue = 1
        }
    }

    private func makePanel(items: [RadialMenuItem]) -> RadialPanel {
        let panel = RadialPanel(
            contentRect: NSRect(
                x: 0,
                y: 0,
                width: RadialTokens.panelWidth,
                height: RadialTokens.panelHeight
            ),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.onEscape = { [weak self] in
            self?.close()
        }
        panel.contentView = NSHostingView(
            rootView: RadialMenuView(
                items: items,
                onClose: { [weak self] in
                    self?.close()
                }
            )
        )

        self.panel = panel
        return panel
    }

    private func positionCenteredOnCursor(panel: RadialPanel) {
        let cursor = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(cursor) } ?? NSScreen.main
        guard let screen else { return }

        let visibleFrame = screen.visibleFrame
        let panelSize = panel.frame.size
        let margin = RadialTokens.screenEdgeMargin

        let targetX = cursor.x - (panelSize.width / 2)
        let targetY = cursor.y - RadialTokens.ringCenterOffsetFromBottom

        let x = min(max(targetX, visibleFrame.minX + margin), visibleFrame.maxX - panelSize.width - margin)
        let y = min(max(targetY, visibleFrame.minY + margin), visibleFrame.maxY - panelSize.height - margin)

        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}
