import CoreGraphics
import SwiftUI

@MainActor
protocol RedactionCanvasModel: AnyObject {
    var baseImage: CGImage { get }
    var rects: [RedactionRect] { get }
    var selectedRectId: UUID? { get }
    var hoveredRectId: UUID? { get }
    var selectedRect: RedactionRect? { get }
    func displayedImage(showOriginal: Bool) -> CGImage
    func selectRect(at normalizedPoint: CGPoint)
    func addRect(_ normalizedRect: CGRect)
    func updateRect(id: UUID, to normalizedRect: CGRect)
    func toggleRect(id: UUID)
    func deleteSelected()
}

private enum CanvasMetrics {
    static let minZoom: CGFloat = 1.0
    static let maxZoom: CGFloat = 6.0
    static let canvasPadding: CGFloat = 12
    static let clickThreshold: CGFloat = 4
    static let handleDiameter: CGFloat = 9
    static let handleHitSize: CGFloat = 18
}

private enum ResizeCorner: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight

    func point(in rect: CGRect) -> CGPoint {
        switch self {
        case .topLeft: CGPoint(x: rect.minX, y: rect.minY)
        case .topRight: CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomLeft: CGPoint(x: rect.minX, y: rect.maxY)
        case .bottomRight: CGPoint(x: rect.maxX, y: rect.maxY)
        }
    }

    var opposite: ResizeCorner {
        switch self {
        case .topLeft: .bottomRight
        case .topRight: .bottomLeft
        case .bottomLeft: .topRight
        case .bottomRight: .topLeft
        }
    }
}

struct RedactionImageCanvas<Model: RedactionCanvasModel>: View {
    let model: Model
    let showOriginal: Bool

    @State private var zoomScale: CGFloat = 1.0
    @State private var magnificationBase: CGFloat?
    @State private var draftRect: CGRect?
    @State private var editingRect: (id: UUID, rect: CGRect)?
    @State private var moveOrigin: (id: UUID, rect: CGRect)?

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { viewport in
                let fitSize = fittedImageSize(for: viewport.size)
                let canvasSize = CGSize(
                    width: fitSize.width * zoomScale,
                    height: fitSize.height * zoomScale
                )

                ScrollView([.horizontal, .vertical]) {
                    imageLayer(canvasSize: canvasSize)
                        .frame(minWidth: viewport.size.width, minHeight: viewport.size.height)
                }
                .simultaneousGesture(pinchGesture)
            }
            .background(Color(nsColor: .windowBackgroundColor))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))

            toolbar
        }
    }

    private func imageLayer(canvasSize: CGSize) -> some View {
        Image(decorative: model.displayedImage(showOriginal: showOriginal), scale: 1)
            .resizable()
            .frame(width: canvasSize.width, height: canvasSize.height)
            .overlay {
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(interactionGesture(in: canvasSize))
                    
                    ForEach(model.rects) { rect in
                        let isSelected = rect.id == model.selectedRectId
                        let isHovered = rect.id == model.hoveredRectId
                        if isSelected || isHovered || (!showOriginal && rect.isEnabled) {
                            rectOverlay(
                                normalizedRect: displayRect(for: rect),
                                isSelected: isSelected,
                                isHovered: isHovered,
                                in: canvasSize
                            )
                        }
                    }
                    if let draftRect {
                        let shape = PositionedRect(normalized: draftRect, containerSize: canvasSize)
                        shape
                            .fill(Color.accentColor.opacity(0.2))
                            .overlay { shape.stroke(Color.accentColor, lineWidth: 1.5) }
                            .allowsHitTesting(false)
                    }
                    
                    if let selected = model.selectedRect {
                        resizeHandles(
                            for: selected.id,
                            rect: displayRect(for: selected),
                            in: canvasSize
                        )
                    }
                }
                .coordinateSpace(name: "canvas")
            }
            .padding(CanvasMetrics.canvasPadding)
    }

    private func displayRect(for rect: RedactionRect) -> CGRect {
            if let editingRect, editingRect.id == rect.id {
                return editingRect.rect
            }
            return rect.normalizedRect
        }
    
    @ViewBuilder
    private func rectOverlay(
        normalizedRect: CGRect,
        isSelected: Bool,
        isHovered: Bool,
        in size: CGSize
    ) -> some View {
        let shape = PositionedRect(normalized: normalizedRect, containerSize: size)
        let isEmphasized = isSelected || isHovered

        if showOriginal && isEmphasized {
            shape
                .fill(Color.accentColor.opacity(0.18))
                .overlay { shape.stroke(Color.accentColor, lineWidth: isSelected ? 2.5 : 2) }
                .allowsHitTesting(false)
        } else {
            shape
                .stroke(
                    style: StrokeStyle(
                        lineWidth: isSelected ? 2.5 : (isHovered ? 2 : 1.5),
                        dash: isEmphasized ? [] : [5, 4]
                    )
                )
                .foregroundStyle(isEmphasized ? Color.accentColor : Color.accentColor.opacity(0.65))
                .allowsHitTesting(false)
        }
    }

    private func resizeHandles(for id: UUID, rect: CGRect, in size: CGSize) -> some View {
        ForEach(ResizeCorner.allCases, id: \.self) { corner in
            let normalizedCorner = corner.point(in: rect)
            let anchor = corner.opposite.point(in: rect)

            Circle()
                .fill(Color.white)
                .overlay {
                    Circle().stroke(Color.accentColor, lineWidth: 1.75)
                }
                .frame(width: CanvasMetrics.handleDiameter, height: CanvasMetrics.handleDiameter)
                .frame(width: CanvasMetrics.handleHitSize, height: CanvasMetrics.handleHitSize)
                .contentShape(Rectangle())
                .position(
                    x: normalizedCorner.x * size.width,
                    y: normalizedCorner.y * size.height
                )
                .gesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .named("canvas"))
                        .onChanged { value in
                            let resized = resizedRect(anchor: anchor, draggedTo: value.location, in: size)
                            editingRect = (id, resized)
                        }
                        .onEnded { value in
                            let final = resizedRect(anchor: anchor, draggedTo: value.location, in: size)
                            editingRect = nil
                            model.updateRect(id: id, to: final)
                        }
                )
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            if let selected = model.selectedRect {
                Button {
                    model.toggleRect(id: selected.id)
                } label: {
                    Label(selected.isEnabled ? "Показать" : "Скрыть",
                          systemImage: selected.isEnabled ? "eye" : "eye.slash")
                }
                .controlSize(.small)

                Button(role: .destructive) {
                    model.deleteSelected()
                } label: {
                    Label("Удалить", systemImage: "trash")
                }
                .controlSize(.small)
                .keyboardShortcut(.delete, modifiers: [])
            } else {
                Text(showOriginal
                     ? "Клик по области — выбрать, перетащить или удалить"
                     : "Тяните — скрыть · Клик — выбрать/подвинуть")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 4) {
                Button {
                    zoomScale = clampedZoom(zoomScale / 1.25)
                } label: {
                    Image(systemName: "minus.magnifyingglass")
                }
                .buttonStyle(.borderless)
                .disabled(zoomScale <= CanvasMetrics.minZoom + 0.01)
                .keyboardShortcut("-", modifiers: .command)
                .help("Уменьшить (⌘−)")

                Button {
                    zoomScale = 1.0
                } label: {
                    Text("\(Int((zoomScale * 100).rounded()))%")
                        .font(.system(size: 11, design: .monospaced))
                        .frame(minWidth: 42)
                }
                .buttonStyle(.borderless)
                .keyboardShortcut("0", modifiers: .command)
                .help("По размеру окна (⌘0)")

                Button {
                    zoomScale = clampedZoom(zoomScale * 1.25)
                } label: {
                    Image(systemName: "plus.magnifyingglass")
                }
                .buttonStyle(.borderless)
                .disabled(zoomScale >= CanvasMetrics.maxZoom - 0.01)
                .keyboardShortcut("=", modifiers: .command)
                .help("Приблизить (⌘+)")
            }
        }
        .frame(height: 24)
    }

    private var pinchGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let base = magnificationBase ?? zoomScale
                if magnificationBase == nil {
                    magnificationBase = zoomScale
                }
                zoomScale = clampedZoom(base * value.magnification)
            }
            .onEnded { _ in
                magnificationBase = nil
            }
    }

    private func interactionGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard dragDistance(value) >= CanvasMetrics.clickThreshold else { return }

                if moveOrigin == nil,
                   let selected = model.selectedRect,
                   selected.normalizedRect.contains(normalizedPoint(value.startLocation, in: size)) {
                    moveOrigin = (selected.id, selected.normalizedRect)
                }

                if let origin = moveOrigin {
                    let dx = (value.location.x - value.startLocation.x) / max(size.width, 1)
                    let dy = (value.location.y - value.startLocation.y) / max(size.height, 1)
                    editingRect = (origin.id, movedRect(origin.rect, dx: dx, dy: dy))
                } else if !showOriginal {
                    draftRect = normalizedRect(from: value.startLocation, to: value.location, in: size)
                }
            }
            .onEnded { value in
                let isClick = dragDistance(value) < CanvasMetrics.clickThreshold
                let activeMove = moveOrigin
                let activeEdit = editingRect
                let draft = normalizedRect(from: value.startLocation, to: value.location, in: size)

                moveOrigin = nil
                editingRect = nil
                draftRect = nil

                if isClick {
                    model.selectRect(at: normalizedPoint(value.location, in: size))
                } else if let activeMove, let activeEdit {
                    model.updateRect(id: activeMove.id, to: activeEdit.rect)
                } else if !showOriginal {
                    model.addRect(draft)
                }
            }
    }

    private func movedRect(_ rect: CGRect, dx: CGFloat, dy: CGFloat) -> CGRect {
        let clampedX = min(max(rect.minX + dx, 0), max(0, 1 - rect.width))
        let clampedY = min(max(rect.minY + dy, 0), max(0, 1 - rect.height))
        return CGRect(x: clampedX, y: clampedY, width: rect.width, height: rect.height)
    }

    private func resizedRect(anchor: CGPoint, draggedTo location: CGPoint, in size: CGSize) -> CGRect {
        let current = normalizedPoint(location, in: size)
        let minW = min(0.5, max(2 / max(CGFloat(model.baseImage.width), 1), 0.002))
        let minH = min(0.5, max(2 / max(CGFloat(model.baseImage.height), 1), 0.002))

        let x = min(anchor.x, current.x)
        let y = min(anchor.y, current.y)
        let w = max(abs(current.x - anchor.x), minW)
        let h = max(abs(current.y - anchor.y), minH)

        let clampedX = min(x, 1 - w)
        let clampedY = min(y, 1 - h)
        return CGRect(x: max(0, clampedX), y: max(0, clampedY), width: w, height: h)
    }

    private func dragDistance(_ value: DragGesture.Value) -> CGFloat {
        hypot(value.location.x - value.startLocation.x, value.location.y - value.startLocation.y)
    }

    private func fittedImageSize(for viewport: CGSize) -> CGSize {
        let maxW = max(1, viewport.width - CanvasMetrics.canvasPadding * 2)
        let maxH = max(1, viewport.height - CanvasMetrics.canvasPadding * 2)
        let imgW = max(1, CGFloat(model.baseImage.width))
        let imgH = max(1, CGFloat(model.baseImage.height))
        let scale = min(maxW / imgW, maxH / imgH)
        return CGSize(width: imgW * scale, height: imgH * scale)
    }

    private func clampedZoom(_ value: CGFloat) -> CGFloat {
        min(max(value, CanvasMetrics.minZoom), CanvasMetrics.maxZoom)
    }

    private func normalizedPoint(_ point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(
            x: min(max(point.x / max(size.width, 1), 0), 1),
            y: min(max(point.y / max(size.height, 1), 0), 1)
        )
    }

    private func normalizedRect(from start: CGPoint, to end: CGPoint, in size: CGSize) -> CGRect {
        let p1 = normalizedPoint(start, in: size)
        let p2 = normalizedPoint(end, in: size)
        return CGRect(
            x: min(p1.x, p2.x),
            y: min(p1.y, p2.y),
            width: abs(p2.x - p1.x),
            height: abs(p2.y - p1.y)
        )
    }
}

private struct PositionedRect: Shape {
    let normalized: CGRect
    let containerSize: CGSize

    func path(in _: CGRect) -> Path {
        Path(
            CGRect(
                x: normalized.minX * containerSize.width,
                y: normalized.minY * containerSize.height,
                width: normalized.width * containerSize.width,
                height: normalized.height * containerSize.height
            )
        )
    }
}
