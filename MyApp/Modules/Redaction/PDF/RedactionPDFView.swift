import PDFKit
import SwiftUI

struct RedactionPDFView: View {
    @State private var model: RedactionPDFModel
    @State private var showOriginal = false
    let onClose: () -> Void

    init(
        sourceURL: URL,
        document: PDFDocument,
        pdfRedactor: PDFRedactor,
        imageRedactor: ImageRedactor,
        onClose: @escaping () -> Void
    ) {
        self._model = State(
            initialValue: RedactionPDFModel(
                sourceURL: sourceURL,
                document: document,
                pdfRedactor: pdfRedactor,
                imageRedactor: imageRedactor
            )
        )
        self.onClose = onClose
    }

    var body: some View {
        RedactionEditorLayout(
            title: showOriginal ? "Исходная страница PDF" : "Предпросмотр скрытия PDF",
            subtitle: model.subtitle,
            showOriginal: $showOriginal,
            statusMessage: model.statusMessage,
            minWidth: 740,
            minHeight: 500
        ) {
            canvasContent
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
    private var canvasContent: some View {
        if let canvasModel = model.currentPageCanvasModel {
            RedactionImageCanvas(model: canvasModel, showOriginal: showOriginal)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .windowBackgroundColor))
                ProgressView("Загрузка страницы…")
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            }
        }
    }

    @ViewBuilder
    private var sidebarContent: some View {
        if model.pageCount > 1 || model.currentSource != nil {
            pageNavigator
        }

        RedactionStylePicker(
            title: "Способ скрытия",
            selection: $model.maskStyle,
            label: \.title
        )

        VStack(alignment: .leading, spacing: 6) {
            RedactionListHeader(
                title: "На странице",
                count: model.currentRects.count,
                allEnabled: model.allEnabledOnPage,
                onToggleAll: { model.toggleAllOnPage() }
            )

            if model.isScanningAll && model.currentRects.isEmpty && model.currentSource == nil {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Ищем текст и данные на странице…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            } else if model.currentRects.isEmpty {
                Text("На этой странице ничего не найдено. Выделите область мышью слева.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                List {
                    ForEach(model.currentRects) { rect in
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

    private var pageNavigator: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Страница")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let source = model.currentSource {
                    Text(source.rawValue)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.12), in: Capsule())
                }
            }

            HStack(spacing: 8) {
                Button {
                    model.goToPreviousPage()
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(maxWidth: .infinity)
                }
                .disabled(!model.canGoPrevious)
                .keyboardShortcut("[", modifiers: .command)
                .help("Предыдущая страница (⌘[)")

                Text("\(model.currentPageIndex + 1) / \(model.pageCount)")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .frame(minWidth: 52)

                Button {
                    model.goToNextPage()
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(maxWidth: .infinity)
                }
                .disabled(!model.canGoNext)
                .keyboardShortcut("]", modifiers: .command)
                .help("Следующая страница (⌘])")
            }
        }
    }

    @ViewBuilder
    private var footerButtons: some View {
        Button {
            model.savePDF()
        } label: {
            Text(model.isSaving ? "Экспорт PDF…" : "Сохранить PDF…")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(model.isSaving)

        HStack(spacing: 8) {
            Button("Отменить") { model.undo() }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!model.canUndo)
                .frame(maxWidth: .infinity)

            Button("Закрыть", action: onClose)
                .frame(maxWidth: .infinity)
        }
    }
}
