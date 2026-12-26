import Foundation

nonisolated struct SensitiveTextDetector: Sendable {
    private struct Rule {
        let category: RedactionCategory
        let pattern: String
        let priority: Int
    }

    private struct Candidate {
        let range: Range<String.Index>
        let value: String
        let category: RedactionCategory
        let priority: Int
    }

    private static let rules: [Rule] = [
        Rule(
            category: .secret,
            pattern: #"\b(?:sk-[A-Za-z0-9_-]{12,}|AIza[0-9A-Za-z_-]{20,}|ghp_[0-9A-Za-z]{20,}|AKIA[0-9A-Z]{16}|xox[bpars]-[0-9A-Za-z-]{10,})\b"#,
            priority: 100
        ),
        Rule(
            category: .email,
            pattern: #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#,
            priority: 90
        ),
        Rule(
            category: .card,
            pattern: #"\b(?:\d{4}[ -]?){3}\d{4}\b"#,
            priority: 85
        ),
        Rule(
            category: .passport,
            pattern: #"\b\d{4}[ \t]\d{6}\b"#,
            priority: 80
        ),
        Rule(
            category: .phone,
            pattern: #"(?:\+?\d[\d \t()-]{8,16}\d)"#,
            priority: 75
        ),
        Rule(
            category: .ip,
            pattern: #"\b(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)\b"#,
            priority: 65
        )
    ]
    
    private struct CompiledRule {
        let category: RedactionCategory
        let regex: NSRegularExpression
        let priority: Int
    }

    private static let compiledRules: [CompiledRule] = rules.compactMap { rule in
        guard let regex = try? NSRegularExpression(pattern: rule.pattern) else { return nil }
        return CompiledRule(category: rule.category, regex: regex, priority: rule.priority)
    }

    func detect(in text: String) -> [TextFinding] {
        var candidates: [Candidate] = []
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)

        for rule in Self.compiledRules {
            rule.regex.enumerateMatches(in: text, range: fullRange) { match, _, _ in
                guard let match, let range = Range(match.range, in: text) else { return }
                let value = String(text[range])

                if rule.category == .phone && !isValidPhone(value) {
                    return
                }

                candidates.append(
                    Candidate(
                        range: range,
                        value: value,
                        category: rule.category,
                        priority: rule.priority
                    )
                )
            }
        }

        candidates.sort {
            if $0.priority != $1.priority { return $0.priority > $1.priority }
            let lhsCount = $0.value.count
            let rhsCount = $1.value.count
            if lhsCount != rhsCount { return lhsCount > rhsCount }
            return $0.range.lowerBound < $1.range.lowerBound
        }

        var accepted: [Candidate] = []
        for candidate in candidates {
            let overlaps = accepted.contains { $0.range.overlaps(candidate.range) }
            if !overlaps {
                accepted.append(candidate)
            }
        }

        return accepted
            .sorted { $0.range.lowerBound < $1.range.lowerBound }
            .map {
                TextFinding(
                    range: $0.range,
                    value: $0.value,
                    category: $0.category,
                    isManual: false
                )
            }
    }

    private func isValidPhone(_ raw: String) -> Bool {
        let digitsCount = raw.filter(\.isNumber).count
        return (10...15).contains(digitsCount)
    }
}
