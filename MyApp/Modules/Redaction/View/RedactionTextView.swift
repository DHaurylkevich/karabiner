import AppKit
import SwiftUI

struct RedactionTextView: View {
    let sourceURL: URL
    let originalText: String
    let service: RedactionService
    let onClose: () -> Void

    @State private var findings: [TextFinding]
    @State private var undoStack: [[TextFinding]] = []
    @State private var hoveredFindingId: UUID?
    @State private var maskStyle: TextMaskStyle = .block
    @State private var showOriginal = false
    @State private var manualPhrase = ""
    @State private var statusMessage: String?

    private static let maxUndoDepth = 30

    init(
        sourceURL: URL,
        originalText: String,
        initialFindings: [TextFinding],
        service: RedactionService,
        onClose: @escaping () -> Void
    ) {
        self.sourceURL = sourceURL
        self.originalText = originalText
        self._findings = State(initialValue: initialFindings)
        self.service = service
        self.onClose = onClose
    }

    private var redactedText: String {
        service.applyRedaction(to: originalText, findings: findings, style: maskStyle)
    }

    private var highlightedOriginalText: AttributedString {
        var attributed = AttributedString(originalText)
        for finding in findings {
            guard let lower = AttributedString.Index(finding.range.lowerBound, within: attributed),
                  let upper = AttributedString.Index(finding.range.upperBound, within: attributed) else {
                continue
            }
            let isHovered = finding.id == hoveredFindingId
            if isHovered {
                attributed[lower..<upper].backgroundColor = Color.accentColor.opacity(0.45)
                attributed[lower..<upper].underlineStyle = .single
            } else {
                attributed[lower..<upper].backgroundColor = finding.isEnabled
                    ? Color.accentColor.opacity(0.22)
                    : Color.secondary.opacity(0.14)
                if finding.isEnabled {
                    attributed[lower..<upper].underlineStyle = .single
                }
            }
        }
        return attributed
    }

    private var highlightedRedactedText: AttributedString {
        guard let hoveredFindingId else {
            return AttributedString(redactedText)
        }

        let active = findings
            .filter(\.isEnabled)
            .sorted { $0.range.lowerBound < $1.range.lowerBound }

        var result = AttributedString()
        var cursor = originalText.startIndex

        for finding in active {
            guard finding.range.lowerBound >= cursor else { continue }
            result += AttributedString(originalText[cursor..<finding.range.lowerBound])

            var masked = AttributedString(service.maskedValue(for: finding, style: maskStyle))
            if finding.id == hoveredFindingId {
                masked.backgroundColor = Color.accentColor.opacity(0.42)
                masked.foregroundColor = Color.accentColor
            }
            result += masked
            cursor = finding.range.upperBound
        }

        result += AttributedString(originalText[cursor...])
        return result
    }

    private var activeCount: Int {
        findings.filter(\.isEnabled).count
    }

    private var allEnabled: Bool {
        !findings.isEmpty && activeCount == findings.count
    }

    var body: some View {
        RedactionEditorLayout(
            title: showOriginal ? "Исходный текст" : "Предпросмотр скрытия",
            subtitle: "Скрыто фрагментов: \(activeCount) из \(findings.count)",
            showOriginal: $showOriginal,
            statusMessage: statusMessage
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
                Text(showOriginal ? highlightedOriginalText : highlightedRedactedText)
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
                TextField("Доскрыть слово или фразу...", text: $manualPhrase)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addManual)

                Button("Скрыть", action: addManual)
                    .disabled(manualPhrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    @ViewBuilder
    private var sidebarContent: some View {
        RedactionStylePicker(
            title: "Способ маскировки",
            selection: $maskStyle,
            label: \.title
        )

        VStack(alignment: .leading, spacing: 6) {
            RedactionListHeader(
                title: "Найденное",
                count: findings.count,
                allEnabled: allEnabled,
                onToggleAll: toggleAll
            )

            if findings.isEmpty {
                Text("Ничего не найдено автоматически. Добавьте фразу вручную слева.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                List {
                    ForEach(findings) { finding in
                        RedactionListRow(
                            isEnabled: isEnabledBinding(for: finding.id),
                            categoryTitle: finding.category.title,
                            label: finding.value,
                            isMonospaced: true,
                            isStrikethrough: finding.isEnabled,
                            isSelected: finding.id == hoveredFindingId,
                            showDelete: finding.isManual,
                            onDelete: { removeFinding(id: finding.id) }
                        )
                        .onHover { hovering in
                            if hovering {
                                hoveredFindingId = finding.id
                            } else if hoveredFindingId == finding.id {
                                hoveredFindingId = nil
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
        Button(action: saveFile) {
            Text("Сохранить…")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)

        HStack(spacing: 8) {
            Button("Копировать", action: copyToClipboard)
                .frame(maxWidth: .infinity)

            Button("Отменить", action: undo)
                .keyboardShortcut("z", modifiers: .command)
                .disabled(undoStack.isEmpty)
                .frame(maxWidth: .infinity)
        }

        Button("Закрыть", action: onClose)
            .frame(maxWidth: .infinity)
    }

    private func recordUndoSnapshot() {
        undoStack.append(findings)
        if undoStack.count > Self.maxUndoDepth {
            undoStack.removeFirst()
        }
    }

    private func undo() {
        guard let previous = undoStack.popLast() else { return }
        findings = previous
        if let hovered = hoveredFindingId, !findings.contains(where: { $0.id == hovered }) {
            hoveredFindingId = nil
        }
    }

    private func isEnabledBinding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: {
                findings.first(where: { $0.id == id })?.isEnabled ?? false
            },
            set: { newValue in
                guard let index = findings.firstIndex(where: { $0.id == id }),
                      findings[index].isEnabled != newValue else { return }
                recordUndoSnapshot()
                findings[index].isEnabled = newValue
            }
        )
    }

    private func toggleAll() {
        guard !findings.isEmpty else { return }
        recordUndoSnapshot()
        let nextState = !allEnabled
        for index in findings.indices {
            findings[index].isEnabled = nextState
        }
    }

    private func removeFinding(id: UUID) {
        guard let index = findings.firstIndex(where: { $0.id == id }) else { return }
        recordUndoSnapshot()
        findings.remove(at: index)
        if hoveredFindingId == id {
            hoveredFindingId = nil
        }
    }

    private func addManual() {
        let updated = service.addManualPhrase(manualPhrase, in: originalText, existing: findings)
        if updated.count == findings.count {
            statusMessage = "Совпадений не найдено или уже скрыто"
        } else {
            recordUndoSnapshot()
            findings = updated
            manualPhrase = ""
            showOriginal = false
            statusMessage = "Добавлено в список скрытия"
        }
    }

    private func copyToClipboard() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(redactedText, forType: .string)
        statusMessage = "Скопировано в буфер обмена"
    }

    private func saveFile() {
        let content = redactedText
        Task { @MainActor in
            guard let url = await FileSaveDialog.pickURL(suggestedFrom: sourceURL) else {
                return
            }
            do {
                try content.write(to: url, atomically: true, encoding: .utf8)
                statusMessage = "Сохранено: \(url.lastPathComponent)"
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }
}
