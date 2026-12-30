import Foundation

nonisolated struct TextRedactor: Sendable {
    func applyRedaction(
        to text: String,
        findings: [TextFinding],
        style: TextMaskStyle
    ) -> String {
        let active = findings
            .filter(\.isEnabled)
            .sorted { $0.range.lowerBound < $1.range.lowerBound }

        guard !active.isEmpty else { return text }

        var result = ""
        var cursor = text.startIndex

        for finding in active {
            guard finding.range.lowerBound >= cursor else { continue }
            result += text[cursor..<finding.range.lowerBound]
            result += maskedValue(for: finding, style: style)
            cursor = finding.range.upperBound
        }

        result += text[cursor...]
        return result
    }

    func maskedValue(for finding: TextFinding, style: TextMaskStyle) -> String {
        let length = min(max(finding.value.count, 3), 24)
        switch style {
        case .block: return String(repeating: "█", count: length)
        case .stars: return String(repeating: "*", count: length)
        case .label: return "[\(finding.category.title.uppercased())]"
        }
    }

    func addManualPhrase(
        _ rawPhrase: String,
        in text: String,
        existing: [TextFinding]
    ) -> [TextFinding] {
        let phrase = rawPhrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !phrase.isEmpty else { return existing }

        var additions: [TextFinding] = []
        var searchRange = text.startIndex..<text.endIndex

        while let found = text.range(of: phrase, options: [.caseInsensitive], range: searchRange) {
            let overlaps = existing.contains { $0.range.overlaps(found) }
                || additions.contains { $0.range.overlaps(found) }
            if !overlaps {
                additions.append(
                    TextFinding(
                        range: found,
                        value: String(text[found]),
                        category: .manual,
                        isManual: true
                    )
                )
            }
            searchRange = found.upperBound..<text.endIndex
        }

        guard !additions.isEmpty else { return existing }
        return (existing + additions).sorted { $0.range.lowerBound < $1.range.lowerBound }
    }
}
