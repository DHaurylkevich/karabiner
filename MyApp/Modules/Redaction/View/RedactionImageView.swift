import CoreGraphics
import SwiftUI
import UniformTypeIdentifiers

struct RedactionImageView: View {
    let sourceURL: URL
    let baseImage: CGImage
    let redactor: ImageRedactor
    let onClose: () -> Void

    @State private var rects: [RedactionRect]
    @State private var nextManualNumber = 1
    @State private var maskStyle: ImageMaskStyle = .black
    @State private var showOriginal = false
    @State private var draftRect: CGRect?
    @State private var renderedImage: CGImage?
    @State private var renderTask: Task<Void, Never>?
    @State private var isSaving = false
    @State private var statusMessage: String?

    init(
        sourceURL: URL,
        baseImage: CGImage,
        initialRects: [RedactionRect] = [],
        redactor: ImageRedactor,
        onClose: @escaping () -> Void
    ) {
        self.sourceURL = sourceURL
        self.baseImage = baseImage
        self._rects = State(initialValue: initialRects)
        self.redactor = redactor
        self.onClose = onClose
    }

    private var activeCount: Int {
        rects.filter(\.isEnabled).count
    }

    private var displayedImage: CGImage {
        if showOriginal { return baseImage }
        return renderedImage ?? baseImage
    }

    var body: some View {
        RedactionEditorLayout(
            title: showOriginal ? "Исходное фото" : "Зажмите мышь, чтобы скрыть область",
            subtitle: "Скрыто областей: \(activeCount) из \(rects.count) · \(baseImage.width)×\(baseImage.height)",
            showOriginal: $showOriginal,
            statusMessage: statusMessage,
            minWidth: 680,
            minHeight: 460
        ) {
            canvasArea
        } sidebar: {
            sidebarContent
        } footer: {
            footerButtons
        }
        .onAppear {
            rerender()
        }
        .onDisappear {
            renderTask?.cancel()
        }
    }

    private var canvasArea: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: .windowBackgroundColor))

            Image(decorative: displayedImage, scale: 1)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .overlay {
                    GeometryReader { proxy in
                        ZStack(alignment: .topLeading) {
                            Color.clear
                                .contentShape(Rectangle())
                                .gesture(
                                    showOriginal ? nil : drawGesture(in: proxy.size)
                                )

                            if !showOriginal {
                                ForEach(rects.filter(\.isEnabled)) { rect in
                                    overlayRect(rect.normalizedRect, in: proxy.size)
                                        .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                                        .foregroundStyle(Color.accentColor.opacity(0.75))
                                        .allowsHitTesting(false)
                                }
                            }

                            if let draft = draftRect {
                                overlayRect(draft, in: proxy.size)
                                    .fill(Color.accentColor.opacity(0.2))
                                    .overlay {
                                        overlayRect(draft, in: proxy.size)
                                            .stroke(Color.accentColor, lineWidth: 1.5)
                                    }
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                }
                .padding(12)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        }
    }

    private func overlayRect(_ rect: CGRect, in size: CGSize) -> some Shape {
        PositionedRect(normalized: rect, containerSize: size)
    }

    @ViewBuilder
    private var sidebarContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Способ скрытия")
                .font(.subheadline.weight(.semibold))

            Picker("", selection: $maskStyle) {
                ForEach(ImageMaskStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: maskStyle) {
                rerender()
            }
        }

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Области (\(rects.count))")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if !rects.isEmpty {
                    Button("Очистить") {
                        rects.removeAll()
                        rerender()
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            if rects.isEmpty {
                Text("Проведите прямоугольник по любой части фото слева.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                List {
                    ForEach($rects) { $rect in
                        HStack(spacing: 8) {
                            Toggle("", isOn: $rect.isEnabled)
                                .toggleStyle(.checkbox)
                                .labelsHidden()
                                .onChange(of: rect.isEnabled) {
                                    rerender()
                                }

                            VStack(alignment: .leading, spacing: 1) {
                                if !rect.isManual {
                                    Text(rect.category.title)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                                Text(rect.label)
                                    .font(.system(size: 12))
                                    .foregroundStyle(rect.isEnabled ? .primary : .secondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Button {
                                rects.removeAll { $0.id == rect.id }
                                rerender()
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
                .listStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private var footerButtons: some View {
        Button(action: saveImage) {
            Text(isSaving ? "Сохранение…" : "Сохранить PNG…")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(isSaving)

        HStack(spacing: 8) {
            Button("Отменить", action: undoLast)
                .keyboardShortcut("z", modifiers: .command)
                .disabled(rects.isEmpty)
                .frame(maxWidth: .infinity)

            Button("Закрыть", action: onClose)
                .frame(maxWidth: .infinity)
        }
    }

    private func drawGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                draftRect = normalizedRect(from: value.startLocation, to: value.location, in: size)
            }
            .onEnded { value in
                let finalRect = normalizedRect(from: value.startLocation, to: value.location, in: size)
                draftRect = nil

                guard finalRect.width >= 0.015, finalRect.height >= 0.015 else { return }

                let item = RedactionRect(
                    normalizedRect: finalRect,
                    label: "Область \(nextManualNumber)",
                    category: .manual,
                    isManual: true
                )
                nextManualNumber += 1
                rects.append(item)
                statusMessage = nil
                rerender()
            }
    }

    private func undoLast() {
        guard !rects.isEmpty else { return }
        rects.removeLast()
        rerender()
    }

    private func normalizedRect(from start: CGPoint, to end: CGPoint, in size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }

        let x1 = min(max(start.x / size.width, 0), 1)
        let y1 = min(max(start.y / size.height, 0), 1)
        let x2 = min(max(end.x / size.width, 0), 1)
        let y2 = min(max(end.y / size.height, 0), 1)

        return CGRect(
            x: min(x1, x2),
            y: min(y1, y2),
            width: abs(x2 - x1),
            height: abs(y2 - y1)
        )
    }

    private func rerender() {
        renderTask?.cancel()
        let currentRects = rects
        let currentStyle = maskStyle
        let base = baseImage
        let redactor = self.redactor

        renderTask = Task.detached(priority: .userInitiated) {
            let result = redactor.render(baseImage: base, rects: currentRects, style: currentStyle)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                renderedImage = result
            }
        }
    }

    private func saveImage() {
        isSaving = true
        let currentRects = rects
        let currentStyle = maskStyle
        let base = baseImage
        let redactor = self.redactor

        Task { @MainActor in
            defer { isSaving = false }

            let data = await Task.detached(priority: .userInitiated) { () -> Data? in
                guard let finalImage = redactor.render(
                    baseImage: base,
                    rects: currentRects,
                    style: currentStyle
                ) else {
                    return nil
                }
                return redactor.pngData(from: finalImage)
            }.value

            guard let data else {
                statusMessage = "Не удалось подготовить PNG"
                return
            }

            guard let url = await FileSaveDialog.pickURL(
                suggestedFrom: sourceURL,
                fileExtension: "png",
                contentType: .png
            ) else {
                return
            }

            do {
                try data.write(to: url, options: .atomic)
                statusMessage = "Сохранено: \(url.lastPathComponent)"
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }
}

private struct PositionedRect: Shape {
    let normalized: CGRect
    let containerSize: CGSize

    func path(in _: CGRect) -> Path {
        let rect = CGRect(
            x: normalized.minX * containerSize.width,
            y: normalized.minY * containerSize.height,
            width: normalized.width * containerSize.width,
            height: normalized.height * containerSize.height
        )
        return Path(rect)
    }
}
