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
    
    private var activeCount: Int {
        findings.filter(\.isEnabled).count
    }
    
    var body: some View {
        HStack(spacing: 0) {
            documentPane
            Divider()
            sidebarPane
                .frame(width: 280)
        }
        .frame(minWidth: 640, minHeight: 420)
    }
    
    private var documentPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(showOriginal ? "Исходный текст" : "Предпросмотр скрытия")
                        .font(.headline)
                    Text("Скрыто фрагментов: \(activeCount) из \(findings.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                Picker("", selection: $showOriginal) {
                    Text("Скрыто").tag(false)
                    Text("Оригинал").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 170)
            }
            
            ScrollView {
                Text(showOriginal ? originalText : redactedText)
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
            
            // Быстрое ручное доскрытие любой пропущенной фразы
            HStack(spacing: 8) {
                TextField("Доскрыть слово или фразу...", text: $manualPhrase)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addManual)
                
                Button("Скрыть", action: addManual)
                    .disabled(manualPhrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
    }
    
    private var sidebarPane: some View {
        VStack(alignment: .leading, spacing: 14) {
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
                Text("Найденное (\(findings.count))")
                    .font(.subheadline.weight(.semibold))
                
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
                                    .lineLimit(1)                                }
                                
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
            
            Spacer()
            
            if let statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            
            VStack(spacing: 8) {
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
        }
        .padding(16)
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
        Task { @MainActor in
            guard let url = await FileSaveDialog.pickURL(suggestedFrom: sourceURL) else {
                return
            }
            do {
                try service.writeText(redactedText, to: url)
                statusMessage = "Сохранено: \(url.lastPathComponent)"
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }
}
