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
    func toggleRect(id: UUID)
    func deleteSelected()
}

private enum CanvasMetrics {
    static let minZoom: CGFloat = 1.0
    static let maxZoom: CGFloat = 6.0
    static let canvasPadding: CGFloat = 12
    static let clickThreshold: CGFloat = 4
}

struct RedactionImageCanvas<Model: RedactionCanvasModel>: View {
    let model: Model
    let showOriginal: Bool

    @State private var zoomScale: CGFloat = 1.0
    @State private var magnificationBase: CGFloat?
    @State private var draftRect: CGRect?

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
                                for: rect,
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
                }
            }
            .padding(CanvasMetrics.canvasPadding)
    }

    @ViewBuilder
    private func rectOverlay(
        for rect: RedactionRect,
        isSelected: Bool,
        isHovered: Bool,
        in size: CGSize
    ) -> some View {
        let shape = PositionedRect(normalized: rect.normalizedRect, containerSize: size)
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
                     ? "Клик по области — выделить и удалить"
                     : "Тяните — скрыть · Клик — выбрать/удалить")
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

    // MARK: - Gestures & Geometry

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
                guard !showOriginal, dragDistance(value) >= CanvasMetrics.clickThreshold else { return }
                draftRect = normalizedRect(from: value.startLocation, to: value.location, in: size)
            }
            .onEnded { value in
                let isClick = dragDistance(value) < CanvasMetrics.clickThreshold || showOriginal
                let draft = normalizedRect(from: value.startLocation, to: value.location, in: size)
                draftRect = nil

                if isClick {
                    let point = CGPoint(
                        x: min(max(value.location.x / max(size.width, 1), 0), 1),
                        y: min(max(value.location.y / max(size.height, 1), 0), 1)
                    )
                    model.selectRect(at: point)
                } else {
                    model.addRect(draft)
                }
            }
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

    private func normalizedRect(from start: CGPoint, to end: CGPoint, in size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }

        let x1 = min(max(start.x / size.width, 0), 1)
        let y1 = min(max(start.y / size.height, 0), 1)
        let x2 = min(max(end.x / size.width, 0), 1)
        let y2 = min(max(end.y / size.height, 0), 1)

        return CGRect(x: min(x1, x2), y: min(y1, y2), width: abs(x2 - x1), height: abs(y2 - y1))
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
