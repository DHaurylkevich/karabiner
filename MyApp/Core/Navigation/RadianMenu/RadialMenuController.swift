import AppKit

private final class RadialMenuPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class RadialMenuController {
    private enum Timing {
        static let appearScale: CGFloat = 0.82
        static let appearAlphaDuration: TimeInterval = 0.14
        static let springMass: CGFloat = 0.9
        static let springStiffness: CGFloat = 340
        static let springDamping: CGFloat = 22

        static let disappearScale: CGFloat = 0.90
        static let disappearDuration: TimeInterval = 0.12
    }

    private enum KeyCode {
        static let escape: UInt16 = 53
    }

    private let menuView = RadialMenuView()
    private let panel: RadialMenuPanel

    private var localMonitor: Any?
    private var globalMonitor: Any?

    private var animationToken = 0
    private var isDismissing = false

    var isVisible: Bool { panel.isVisible }

    init() {
        let side = RadialMenuView.Tokens.canvasSide
        let frame = NSRect(x: 0, y: 0, width: side, height: side)

        panel = RadialMenuPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        menuView.wantsLayer = true
        menuView.layerContentsRedrawPolicy = .onSetNeedsDisplay
        menuView.frame = NSRect(origin: .zero, size: frame.size)
        menuView.onDismiss = { [weak self] in
            self?.dismiss()
        }
        panel.contentView = menuView
    }

    deinit {
        removeMonitors()
    }

    func show(at screenPoint: CGPoint = NSEvent.mouseLocation, items: [RadialMenuItem]) {
        animationToken += 1
        isDismissing = false

        menuView.items = items
        let side = RadialMenuView.Tokens.canvasSide
        let size = CGSize(width: side, height: side)
        menuView.frame = NSRect(origin: .zero, size: size)

        var origin = CGPoint(x: screenPoint.x - side / 2, y: screenPoint.y - side / 2)
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(screenPoint, $0.frame, false) }) ?? NSScreen.main {
            let visible = screen.visibleFrame
            origin.x = min(max(origin.x, visible.minX), visible.maxX - side)
            origin.y = min(max(origin.y, visible.minY), visible.maxY - side)
        }

        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.invalidateShadow()

        menuView.layer?.removeAllAnimations()
        menuView.layer?.transform = CATransform3DIdentity
        panel.alphaValue = 0

        panel.makeKeyAndOrderFront(nil)
        installMonitors()
        animateIn()
    }

    func dismiss() {
        guard panel.isVisible, !isDismissing else { return }
        isDismissing = true
        removeMonitors()

        animationToken += 1
        let token = animationToken

        animateOut { [weak self] in
            guard let self, self.animationToken == token else { return }
            self.panel.orderOut(nil)
            self.menuView.layer?.transform = CATransform3DIdentity
            self.isDismissing = false
        }
    }

    private func animateIn() {
        guard let layer = menuView.layer else {
            panel.alphaValue = 1
            return
        }

        let spring = CASpringAnimation(keyPath: "transform")
        spring.fromValue = centeredScaleTransform(Timing.appearScale)
        spring.toValue = CATransform3DIdentity
        spring.mass = Timing.springMass
        spring.stiffness = Timing.springStiffness
        spring.damping = Timing.springDamping
        spring.duration = spring.settlingDuration

        layer.transform = CATransform3DIdentity
        layer.add(spring, forKey: "appear")

        NSAnimationContext.runAnimationGroup { context in
            context.duration = Timing.appearAlphaDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
    }

    private func animateOut(completion: @escaping () -> Void) {
        if let layer = menuView.layer {
            let target = centeredScaleTransform(Timing.disappearScale)
            let scale = CABasicAnimation(keyPath: "transform")
            scale.fromValue = layer.presentation()?.transform ?? layer.transform
            scale.toValue = target
            scale.duration = Timing.disappearDuration
            scale.timingFunction = CAMediaTimingFunction(name: .easeIn)

            layer.transform = target
            layer.add(scale, forKey: "disappear")
        }

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Timing.disappearDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: completion)
    }

    private func centeredScaleTransform(_ scale: CGFloat) -> CATransform3D {
        let cx = menuView.bounds.midX
        let cy = menuView.bounds.midY
        var t = CATransform3DIdentity
        t = CATransform3DTranslate(t, cx, cy, 0)
        t = CATransform3DScale(t, scale, scale, 1)
        t = CATransform3DTranslate(t, -cx, -cy, 0)
        return t
    }

    private func installMonitors() {
        removeMonitors()

        localMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .keyDown]
        ) { [weak self] event in
            guard let self else { return event }

            if event.type == .keyDown && event.keyCode == KeyCode.escape {
                self.dismiss()
                return nil
            }
            if (event.type == .leftMouseDown || event.type == .rightMouseDown),
               event.window !== self.panel {
                self.dismiss()
            }
            return event
        }

        globalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            self?.dismiss()
        }
    }

    private func removeMonitors() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
    }
}
