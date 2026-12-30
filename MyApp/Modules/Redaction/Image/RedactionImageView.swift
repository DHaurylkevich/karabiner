import CoreGraphics
import SwiftUI

struct RedactionImageView: View {
    @State private var model: RedactionImageModel
    @State private var showOriginal = false
    let onClose: () -> Void

    init(
        sourceURL: URL,
        baseImage: CGImage,
        initialRects: [RedactionRect] = [],
        redactor: ImageRedactor,
        detector: ImageTextDetector = ImageTextDetector(),
        autoDetect: Bool = true,
        onClose: @escaping () -> Void
    ) {
        self._model = State(
            initialValue: RedactionImageModel(
                sourceURL: sourceURL,
                baseImage: baseImage,
                initialRects: initialRects,
                redactor: redactor,
                detector: detector,
                autoDetect: autoDetect
            )
        )
        self.onClose = onClose
    }

    var body: some View {
        RedactionEditorLayout(
            title: showOriginal ? "Исходное фото" : "Выделите область, чтобы скрыть",
            subtitle: model.subtitle,
            showOriginal: $showOriginal,
            statusMessage: model.statusMessage,
            minWidth: 720,
            minHeight: 480
        ) {
            RedactionImageCanvas(model: model, showOriginal: showOriginal)
        } sidebar: {
            sidebarContent
        } footer: {
            footerButtons
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        .onChange(of: model.maskStyle) { model.rerender() }
    }

    @ViewBuilder
    private var sidebarContent: some View {
        RedactionStylePicker(
            title: "Способ скрытия",
            selection: $model.maskStyle,
            label: \.title
        )

        VStack(alignment: .leading, spacing: 6) {
            RedactionListHeader(
                title: "Области",
                count: model.rects.count,
                allEnabled: model.allEnabled,
                onToggleAll: { model.toggleAll() }
            )

            if model.isScanning && model.rects.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Распознаём текст и ищем чувствительные данные…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            } else if model.rects.isEmpty {
                Text("Ничего не найдено автоматически. Проведите прямоугольник по любой части фото слева.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                List {
                    ForEach(model.rects) { rect in
                        let isSelected = rect.id == model.selectedRectId
                        RedactionListRow(
                            isEnabled: model.isEnabledBinding(for: rect.id),
                            categoryTitle: rect.isManual ? nil : rect.category.title,
                            label: rect.label,
                            isMonospaced: !rect.isManual,
                            isStrikethrough: !rect.isManual && rect.isEnabled,
                            isSelected: isSelected,
                            onDelete: { model.deleteRect(id: rect.id) }
                        )
                        .onTapGesture {
                            model.selectedRectId = isSelected ? nil : rect.id
                        }
                        .onHover { hovering in
                            if hovering {
                                model.hoveredRectId = rect.id
                            } else if model.hoveredRectId == rect.id {
                                model.hoveredRectId = nil
                            }
                        }
                    }
                }
                .listStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private var footerButtons: some View {
        HStack(spacing: 8) {
            Button {
                model.saveImage()
            } label: {
                Text(model.isSaving ? "Сохранение…" : "Сохранить \(model.exportFormat.title)…")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(model.isSaving)
            
            Picker("Формат", selection: $model.exportFormat) {
                ForEach(ImageExportFormat.allCases) { format in
                    Text(format.title).tag(format)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.large)
            .fixedSize()
            .disabled(model.isSaving)
        }
        
        HStack(spacing: 8) {
            Button("Копировать") { model.copyImage() }
                .keyboardShortcut("c", modifiers: .command)
                .disabled(model.isSaving)
                .frame(maxWidth: .infinity)
            
            Button("Отменить") { model.undo() }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!model.canUndo)
                .frame(maxWidth: .infinity)
        }
        
        Button("Закрыть", action: onClose)
            .frame(maxWidth: .infinity)
    }
}
