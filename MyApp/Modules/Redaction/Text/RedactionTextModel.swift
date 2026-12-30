import AppKit
import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class RedactionTextModel {
    @ObservationIgnored let sourceURL: URL
    @ObservationIgnored let originalText: String
    @ObservationIgnored private let redactor: TextRedactor

    var findings: [TextFinding]
    var hoveredFindingId: UUID?
    var maskStyle: TextMaskStyle = .block
    var manualPhrase = ""
    var statusMessage: String?

    private var undoStack = UndoStack<[TextFinding]>()

    init(
        sourceURL: URL,
        originalText: String,
        initialFindings: [TextFinding],
        redactor: TextRedactor
    ) {
        self.sourceURL = sourceURL
        self.originalText = originalText
        self.findings = initialFindings
        self.redactor = redactor
    }

    var canUndo: Bool {
        undoStack.canUndo
    }

    var activeCount: Int {
        findings.filter(\.isEnabled).count
    }

    var allEnabled: Bool {
        !findings.isEmpty && activeCount == findings.count
    }

    var subtitle: String {
        "Скрыто фрагментов: \(activeCount) из \(findings.count)"
    }

    var canAddManual: Bool {
        !manualPhrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var redactedText: String {
        redactor.applyRedaction(to: originalText, findings: findings, style: maskStyle)
    }

    var highlightedOriginalText: AttributedString {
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

    var highlightedRedactedText: AttributedString {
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

            var masked = AttributedString(redactor.maskedValue(for: finding, style: maskStyle))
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

    func isEnabledBinding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: { [weak self] in
                self?.findings.first(where: { $0.id == id })?.isEnabled ?? false
            },
            set: { [weak self] newValue in
                self?.setFindingEnabled(id: id, isEnabled: newValue)
            }
        )
    }

    func setFindingEnabled(id: UUID, isEnabled: Bool) {
        guard let index = findings.firstIndex(where: { $0.id == id }),
              findings[index].isEnabled != isEnabled else { return }
        recordUndoSnapshot()
        findings[index].isEnabled = isEnabled
    }

    func toggleAll() {
        guard !findings.isEmpty else { return }
        recordUndoSnapshot()
        let nextState = !allEnabled
        for index in findings.indices {
            findings[index].isEnabled = nextState
        }
    }

    func removeFinding(id: UUID) {
        guard let index = findings.firstIndex(where: { $0.id == id }) else { return }
        recordUndoSnapshot()
        findings.remove(at: index)
        if hoveredFindingId == id {
            hoveredFindingId = nil
        }
    }

    func undo() {
        guard let previous = undoStack.pop() else { return }
        findings = previous
        if let hovered = hoveredFindingId, !findings.contains(where: { $0.id == hovered }) {
            hoveredFindingId = nil
        }
    }

    @discardableResult
    func addManual() -> Bool {
        let updated = redactor.addManualPhrase(manualPhrase, in: originalText, existing: findings)
        guard updated.count != findings.count else {
            statusMessage = "Совпадений не найдено или уже скрыто"
            return false
        }

        recordUndoSnapshot()
        findings = updated
        manualPhrase = ""
        statusMessage = "Добавлено в список скрытия"
        return true
    }

    func copyToClipboard() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(redactedText, forType: .string)
        statusMessage = "Скопировано в буфер обмена"
    }

    func saveFile() {
        let content = redactedText
        let sourceURL = self.sourceURL
        Task { @MainActor [weak self] in
            guard let url = await FileSaveDialog.pickURL(suggestedFrom: sourceURL) else {
                return
            }
            guard let self else { return }
            do {
                try content.write(to: url, atomically: true, encoding: .utf8)
                self.statusMessage = "Сохранено: \(url.lastPathComponent)"
            } catch {
                self.statusMessage = error.localizedDescription
            }
        }
    }

    private func recordUndoSnapshot() {
        undoStack.record(findings)
    }
}
