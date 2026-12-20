import AppKit

final class RadialMenuView: NSView {
    enum Tokens {
        static let outerRadius: CGFloat = 104
        static let innerHoleRatio: CGFloat = 0.37
        static let innerRadius: CGFloat = outerRadius * innerHoleRatio
        static let sectorGap: CGFloat = 0.04
        static let strokeWidth: CGFloat = 1
        static let panelPadding: CGFloat = 24

        static let symbolPointSize: CGFloat = 18
        static let symbolWeight: NSFont.Weight = .medium

        static let titleFontSize: CGFloat = 12
        static let titleFontWeight: NSFont.Weight = .medium

        static var canvasSide: CGFloat {
            (outerRadius + panelPadding) * 2
        }
    }

    enum Colors {
        static let hoveredFill = NSColor.controlAccentColor
        static let unhoveredFill = NSColor.windowBackgroundColor.withAlphaComponent(0.92)
        static let stroke = NSColor.separatorColor.withAlphaComponent(0.5)

        static let hoveredSymbol = NSColor.white
        static let unhoveredSymbol = NSColor.labelColor

        static let centerTitle = NSColor.labelColor
    }

    var onDismiss: (() -> Void)?

    var items: [RadialMenuItem] = [] {
        didSet {
            hoveredIndex = nil
            needsDisplay = true
        }
    }

    private var hoveredIndex: Int? {
        didSet {
            if oldValue != hoveredIndex {
                needsDisplay = true
            }
        }
    }

    private var trackingArea: NSTrackingArea?

    override var isFlipped: Bool { true }

    override var intrinsicContentSize: NSSize {
        NSSize(width: Tokens.canvasSide, height: Tokens.canvasSide)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }

        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        hoveredIndex = itemIndex(at: point)
    }

    override func mouseExited(with event: NSEvent) {
        hoveredIndex = nil
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let index = itemIndex(at: point) {
            items[index].action()
        }
        onDismiss?()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !items.isEmpty, let ctx = NSGraphicsContext.current?.cgContext else { return }

        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let iconRadius = (Tokens.innerRadius + Tokens.outerRadius) / 2

        for (index, item) in items.enumerated() {
            let isHovered = (index == hoveredIndex)
            let path = sectorPath(for: index, center: center)

            ctx.addPath(path)
            ctx.setFillColor((isHovered ? Colors.hoveredFill : Colors.unhoveredFill).cgColor)
            ctx.fillPath()

            ctx.addPath(path)
            ctx.setStrokeColor(Colors.stroke.cgColor)
            ctx.setLineWidth(Tokens.strokeWidth)
            ctx.strokePath()

            let (_, _, mid) = angles(for: index)
            let iconCenter = CGPoint(
                x: center.x + cos(mid) * iconRadius,
                y: center.y + sin(mid) * iconRadius
            )
            drawSymbol(named: item.symbolName, title: item.title, at: iconCenter, isHovered: isHovered)
        }

        if let hoveredIndex, items.indices.contains(hoveredIndex) {
            drawCenterTitle(items[hoveredIndex].title, at: center)
        }
    }

    private func angles(for index: Int) -> (start: CGFloat, end: CGFloat, mid: CGFloat) {
        let sliceAngle = (2 * CGFloat.pi) / CGFloat(items.count)
        let gap = items.count > 1 ? Tokens.sectorGap : 0

        let mid = -.pi / 2 + CGFloat(index) * sliceAngle
        let start = mid - sliceAngle / 2 + gap / 2
        let end = mid + sliceAngle / 2 - gap / 2

        return (start, end, mid)
    }

    private func sectorPath(for index: Int, center: CGPoint) -> CGPath {
        let (start, end, _) = angles(for: index)
        let path = CGMutablePath()

        path.addArc(center: center, radius: Tokens.outerRadius, startAngle: start, endAngle: end, clockwise: false)
        path.addArc(center: center, radius: Tokens.innerRadius, startAngle: end, endAngle: start, clockwise: true)
        path.closeSubpath()

        return path
    }

    private func itemIndex(at point: CGPoint) -> Int? {
        guard !items.isEmpty else { return nil }

        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let dx = point.x - center.x
        let dy = point.y - center.y
        let distance = hypot(dx, dy)

        guard distance >= Tokens.innerRadius && distance <= Tokens.outerRadius else { return nil }

        let twoPi = 2 * CGFloat.pi
        let sliceAngle = twoPi / CGFloat(items.count)

        var angle = atan2(dy, dx) + .pi / 2 + sliceAngle / 2
        angle = angle.truncatingRemainder(dividingBy: twoPi)
        if angle < 0 { angle += twoPi }

        return min(Int(angle / sliceAngle), items.count - 1)
    }

    private func drawSymbol(named name: String, title: String, at point: CGPoint, isHovered: Bool) {
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: title) else { return }

        let color = isHovered ? Colors.hoveredSymbol : Colors.unhoveredSymbol
        let config = NSImage.SymbolConfiguration(pointSize: Tokens.symbolPointSize, weight: Tokens.symbolWeight)
            .applying(.init(hierarchicalColor: color))
        let configured = symbol.withSymbolConfiguration(config) ?? symbol

        let size = configured.size
        let rect = CGRect(
            x: point.x - size.width / 2,
            y: point.y - size.height / 2,
            width: size.width,
            height: size.height
        )
        configured.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: true, hints: nil)
    }

    private func drawCenterTitle(_ text: String, at center: CGPoint) {
        let string = text as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: Tokens.titleFontSize, weight: Tokens.titleFontWeight),
            .foregroundColor: Colors.centerTitle
        ]
        let size = string.size(withAttributes: attrs)
        let rect = CGRect(
            x: center.x - size.width / 2,
            y: center.y - size.height / 2,
            width: size.width,
            height: size.height
        )
        string.draw(in: rect, withAttributes: attrs)
    }
}

#if DEBUG
import SwiftUI

private struct RadialMenuPreviewHost: NSViewRepresentable {
    let items: [RadialMenuItem]

    func makeNSView(context: Context) -> RadialMenuView {
        let view = RadialMenuView()
        view.items = items
        return view
    }

    func updateNSView(_ nsView: RadialMenuView, context: Context) {
        nsView.items = items
    }
}

#Preview("RadialMenuView") {
    RadialMenuPreviewHost(items: [
        RadialMenuItem(title: "Копировать", symbolName: "doc.on.doc") {},
        RadialMenuItem(title: "Вырезать", symbolName: "scissors") {},
        RadialMenuItem(title: "Вставить", symbolName: "doc.on.clipboard") {},
        RadialMenuItem(title: "Удалить", symbolName: "trash") {}
    ])
    .frame(
        width: RadialMenuView.Tokens.canvasSide,
        height: RadialMenuView.Tokens.canvasSide
    )
    .padding()
}
#endif
