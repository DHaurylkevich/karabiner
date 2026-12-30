import SwiftUI

struct RedactionTextView: View {
    @State private var model: RedactionTextModel
    @State private var showOriginal = false
    let onClose: () -> Void

    init(
        sourceURL: URL,
        originalText: String,
        initialFindings: [TextFinding],
        redactor: TextRedactor,
        onClose: @escaping () -> Void
    ) {
        self._model = State(
            initialValue: RedactionTextModel(
                sourceURL: sourceURL,
                originalText: originalText,
                initialFindings: initialFindings,
                redactor: redactor
            )
        )
        self.onClose = onClose
    }

    var body: some View {
        RedactionEditorLayout(
            title: showOriginal ? "Исходный текст" : "Предпросмотр скрытия",
            subtitle: model.subtitle,
            showOriginal: $showOriginal,
            statusMessage: model.statusMessage
        ) {
            documentArea
        } sidebar: {
            sidebarContent
        } footer: {
            footerButtons
        }
    }

    private var documentArea: some View {
        VStack(spacing: 12) {
            ScrollView {
                Text(showOriginal ? model.highlightedOriginalText : model.highlightedRedactedText)
                    .font(.system(size: 13, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(14)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))

            HStack(spacing: 8) {
                TextField("Доскрыть слово или фразу...", text: $model.manualPhrase)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addManual)

                Button("Скрыть", action: addManual)
                    .disabled(!model.canAddManual)
            }
        }
    }

    @ViewBuilder
    private var sidebarContent: some View {
        RedactionStylePicker(
            title: "Способ маскировки",
            selection: $model.maskStyle,
            label: \.title
        )

        VStack(alignment: .leading, spacing: 6) {
            RedactionListHeader(
                title: "Найденное",
                count: model.findings.count,
                allEnabled: model.allEnabled,
                onToggleAll: { model.toggleAll() }
            )

            if model.findings.isEmpty {
                Text("Ничего не найдено автоматически. Добавьте фразу вручную слева.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                List {
                    ForEach(model.findings) { finding in
                        RedactionListRow(
                            isEnabled: model.isEnabledBinding(for: finding.id),
                            categoryTitle: finding.category.title,
                            label: finding.value,
                            isMonospaced: true,
                            isStrikethrough: finding.isEnabled,
                            isSelected: finding.id == model.hoveredFindingId,
                            showDelete: finding.isManual,
                            onDelete: { model.removeFinding(id: finding.id) }
                        )
                        .onHover { hovering in
                            if hovering {
                                model.hoveredFindingId = finding.id
                            } else if model.hoveredFindingId == finding.id {
                                model.hoveredFindingId = nil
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
        Button {
            model.saveFile()
        } label: {
            Text("Сохранить…")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)

        HStack(spacing: 8) {
            Button("Копировать") { model.copyToClipboard() }
                .frame(maxWidth: .infinity)

            Button("Отменить") { model.undo() }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!model.canUndo)
                .frame(maxWidth: .infinity)
        }

        Button("Закрыть", action: onClose)
            .frame(maxWidth: .infinity)
    }

    private func addManual() {
        if model.addManual() {
            showOriginal = false
        }
    }
}
