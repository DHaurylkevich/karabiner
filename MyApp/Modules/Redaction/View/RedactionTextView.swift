import AppKit
import SwiftUI

struct RedactionTextView: View {
    let sourceURL: URL
    let originalText: String
    let service: RedactionService
    let onClose: () -> Void

    @State private var findings: [TextFinding]
    @State private var maskStyle: TextMaskStyle = .block
    @State private var showOriginal = false
    @State private var manualPhrase = ""
    @State private var statusMessage: String?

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
            attributed[lower..<upper].backgroundColor = finding.isEnabled
                ? Color.accentColor.opacity(0.22)
                : Color.secondary.opacity(0.14)
            if finding.isEnabled {
                attributed[lower..<upper].underlineStyle = .single
            }
        }
        return attributed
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
                Text(showOriginal ? highlightedOriginalText : AttributedString(redactedText))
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
        VStack(alignment: .leading, spacing: 6) {
            Text("Способ маскировки")
                .font(.subheadline.weight(.semibold))

            Picker("", selection: $maskStyle) {
                ForEach(TextMaskStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Найденное (\(findings.count))")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if !findings.isEmpty {
                    Button(allEnabled ? "Снять все" : "Выбрать все") {
                        let nextState = !allEnabled
                        for index in findings.indices {
                            findings[index].isEnabled = nextState
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            if findings.isEmpty {
                Text("Ничего не найдено автоматически. Добавьте фразу вручную слева.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                List {
                    ForEach($findings) { $finding in
                        HStack(spacing: 8) {
                            Toggle("", isOn: $finding.isEnabled)
                                .toggleStyle(.checkbox)
                                .labelsHidden()

                            VStack(alignment: .leading, spacing: 1) {
                                Text(finding.category.title)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(finding.value)
                                    .font(.system(size: 12, design: .monospaced))
                                    .strikethrough(finding.isEnabled)
                                    .foregroundStyle(finding.isEnabled ? .secondary : .primary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            if finding.isManual {
                                Button {
                                    findings.removeAll { $0.id == finding.id }
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                            }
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
        Button(action: saveFile) {
            Text("Сохранить…")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)

        HStack(spacing: 8) {
            Button("Копировать", action: copyToClipboard)
                .frame(maxWidth: .infinity)

            Button("Закрыть", action: onClose)
                .frame(maxWidth: .infinity)
        }
    }

    private func addManual() {
        let updated = service.addManualPhrase(manualPhrase, in: originalText, existing: findings)
        if updated.count == findings.count {
            statusMessage = "Совпадений не найдено или уже скрыто"
        } else {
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
