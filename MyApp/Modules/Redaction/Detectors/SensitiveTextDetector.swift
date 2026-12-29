import Foundation
import NaturalLanguage

nonisolated struct SensitiveTextDetector: Sendable {
    private struct Rule {
        let category: RedactionCategory
        let pattern: String
        let priority: Int
        let captureGroup: Int
        let options: NSRegularExpression.Options

        init(
            category: RedactionCategory,
            pattern: String,
            priority: Int,
            captureGroup: Int = 0,
            options: NSRegularExpression.Options = []
        ) {
            self.category = category
            self.pattern = pattern
            self.priority = priority
            self.captureGroup = captureGroup
            self.options = options
        }
    }

    private struct Candidate {
        let range: Range<String.Index>
        let value: String
        let category: RedactionCategory
        let priority: Int
    }

    private static let rules: [Rule] = [
        // JWT (header.payload.signature)
        Rule(
            category: .secret,
            pattern: #"\beyJ[A-Za-z0-9_-]{8,}\.eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b"#,
            priority: 100
        ),
        // Provider API keys & tokens
        Rule(
            category: .secret,
            pattern: #"\b(?:sk-[A-Za-z0-9_-]{12,}|(?:sk|pk|rk)_(?:live|test)_[A-Za-z0-9]{16,}|AIza[0-9A-Za-z_-]{20,}|gh[pous]_[0-9A-Za-z]{20,}|github_pat_[0-9A-Za-z_]{20,}|glpat-[0-9A-Za-z_-]{20,}|AKIA[0-9A-Z]{16}|xox[bpars]-[0-9A-Za-z-]{10,})\b"#,
            priority: 100
        ),
        // Authorization: Bearer <token>
        Rule(
            category: .secret,
            pattern: #"\bBearer\s+([A-Za-z0-9._~+/-]{16,}=*)"#,
            priority: 96,
            captureGroup: 1
        ),
        // key=value / key: value secrets
        Rule(
            category: .secret,
            pattern: #"\b(?:password|passwd|pwd|secret|api[_-]?key|access[_-]?token|auth[_-]?token|private[_-]?key)\b\s*[:=]\s*["']?([^\s"',;]{6,})["']?"#,
            priority: 95,
            captureGroup: 1,
            options: [.caseInsensitive]
        ),
        Rule(
            category: .email,
            pattern: #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#,
            priority: 90
        ),
        Rule(
            category: .iban,
            pattern: #"\b[A-Z]{2}\d{2}[ ]?(?:[A-Z0-9]{4}[ ]?){2,7}[A-Z0-9]{1,4}\b"#,
            priority: 88
        ),
        Rule(
            category: .card,
            pattern: #"\b(?:\d[ -]?){12,18}\d\b"#,
            priority: 85
        ),
        Rule(
            category: .snils,
            pattern: #"\b\d{3}-\d{3}-\d{3}[ ]\d{2}\b"#,
            priority: 82
        ),
        Rule(
            category: .passport,
            pattern: #"\b\d{4}[ \t]\d{6}\b"#,
            priority: 80
        ),
        Rule(
            category: .phone,
            pattern: #"(?<![\dA-Za-z])(?:\+?\d[\d \t()-]{8,16}\d)(?![\dA-Za-z])"#,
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
        let captureGroup: Int
    }

    private static let compiledRules: [CompiledRule] = rules.compactMap { rule in
        guard let regex = try? NSRegularExpression(pattern: rule.pattern, options: rule.options) else {
            return nil
        }
        return CompiledRule(
            category: rule.category,
            regex: regex,
            priority: rule.priority,
            captureGroup: rule.captureGroup
        )
    }

    func detect(in text: String) -> [TextFinding] {
        var candidates = detectRegexCandidates(in: text)
        candidates.append(contentsOf: detectNameCandidates(in: text))
        candidates.append(contentsOf: detectCyrillicNameCandidates(in: text))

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

    // MARK: - Regex Detection

    private func detectRegexCandidates(in text: String) -> [Candidate] {
        var candidates: [Candidate] = []
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)

        for rule in Self.compiledRules {
            rule.regex.enumerateMatches(in: text, range: fullRange) { match, _, _ in
                guard let match,
                      rule.captureGroup < match.numberOfRanges else { return }
                let nsRange = match.range(at: rule.captureGroup)
                guard nsRange.location != NSNotFound,
                      let range = Range(nsRange, in: text) else { return }

                let value = String(text[range])
                guard isValid(value, for: rule.category) else { return }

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

        return candidates
    }

    private func isValid(_ value: String, for category: RedactionCategory) -> Bool {
        switch category {
        case .phone:
            return isValidPhone(value)
        case .card:
            return isValidLuhn(value)
        case .iban:
            return isValidIBAN(value)
        case .snils:
            return isValidSNILS(value)
        default:
            return true
        }
    }

    // MARK: - NLTagger Name Detection

    private func detectNameCandidates(in text: String) -> [Candidate] {
        guard !text.isEmpty else { return [] }

        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text

        var rawRanges: [Range<String.Index>] = []
        let options: NLTagger.Options = [.omitPunctuation, .omitWhitespace, .joinNames]

        tagger.enumerateTags(
            in: text.startIndex..<text.endIndex,
            unit: .word,
            scheme: .nameType,
            options: options
        ) { tag, tokenRange in
            if tag == .personalName {
                rawRanges.append(tokenRange)
            }
            return true
        }

        // Merge adjacent personalName tokens separated only by spaces or hyphens.
        var mergedRanges: [Range<String.Index>] = []
        for range in rawRanges {
            if let last = mergedRanges.last {
                let gap = text[last.upperBound..<range.lowerBound]
                if !gap.isEmpty && gap.allSatisfy({ $0 == " " || $0 == "\t" || $0 == "-" }) {
                    mergedRanges[mergedRanges.count - 1] = last.lowerBound..<range.upperBound
                    continue
                }
            }
            mergedRanges.append(range)
        }

        return mergedRanges.compactMap { range in
            let value = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard isValidPersonName(value) else { return nil }
            return Candidate(
                range: range,
                value: value,
                category: .name,
                priority: 60
            )
        }
    }

    private func isValidPersonName(_ value: String) -> Bool {
        guard value.count >= 3 else { return false }
        let letters = value.filter(\.isLetter)
        guard letters.count >= 3 else { return false }
        return value.allSatisfy { $0.isLetter || $0 == " " || $0 == "-" || $0 == "." }
    }

    private static let cyrillicNameRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"\b[А-ЯЁ][а-яё]{1,20}(?:-[А-ЯЁ][а-яё]{1,20})?(?:[ \t]+[А-ЯЁ][а-яё]{1,24}){1,2}\b"#
    )

    private func detectCyrillicNameCandidates(in text: String) -> [Candidate] {
        guard let regex = Self.cyrillicNameRegex else { return [] }
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
        var candidates: [Candidate] = []

        regex.enumerateMatches(in: text, range: fullRange) { match, _, _ in
            guard let match, let range = Range(match.range, in: text) else { return }
            let value = String(text[range])
            candidates.append(
                Candidate(
                    range: range,
                    value: value,
                    category: .name,
                    priority: 60
                )
            )
        }
        return candidates
    }

    // MARK: - Validators

    private static let snilsShapeRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"^\d{3}-\d{3}-\d{3}[ ]\d{2}$"#
    )
    private static let fourDigitGroupRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"^\d{4}(?:[ \t]\d{4})+$"#
    )

    private func isValidPhone(_ raw: String) -> Bool {
        let range = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        if let snilsRegex = Self.snilsShapeRegex,
           snilsRegex.firstMatch(in: raw, range: range) != nil {
            return false
        }
        if let groupRegex = Self.fourDigitGroupRegex,
           groupRegex.firstMatch(in: raw, range: range) != nil {
            return false
        }
        let digitsCount = raw.filter(\.isNumber).count
        return (10...15).contains(digitsCount)
    }

    private func isValidLuhn(_ raw: String) -> Bool {
        let digits = raw.compactMap(\.wholeNumberValue)
        guard (13...19).contains(digits.count) else { return false }
        // Reject trivial all-same-digit sequences like 0000 0000 0000 0000
        guard Set(digits).count > 1 else { return false }

        var sum = 0
        for (index, digit) in digits.reversed().enumerated() {
            if index % 2 == 1 {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
        }
        return sum % 10 == 0
    }

    private func isValidIBAN(_ raw: String) -> Bool {
        let cleaned = raw.filter { $0.isLetter || $0.isNumber }.uppercased()
        guard (15...34).contains(cleaned.count) else { return false }

        let rearranged = cleaned.dropFirst(4) + cleaned.prefix(4)
        var remainder = 0
        for scalar in rearranged.unicodeScalars {
            let value: Int
            if scalar.value >= 48 && scalar.value <= 57 {
                value = Int(scalar.value - 48)
                remainder = (remainder * 10 + value) % 97
            } else if scalar.value >= 65 && scalar.value <= 90 {
                value = Int(scalar.value - 55) // A=10 ... Z=35
                remainder = (remainder * 100 + value) % 97
            } else {
                return false
            }
        }
        return remainder == 1
    }

    private func isValidSNILS(_ raw: String) -> Bool {
        let digits = raw.compactMap(\.wholeNumberValue)
        guard digits.count == 11 else { return false }

        let body = digits.prefix(9)
        let number = body.reduce(0) { $0 * 10 + $1 }
        // Control sum rules apply for numbers > 001-001-998
        if number <= 1_001_998 {
            return true
        }

        let weightedSum = zip(body, stride(from: 9, through: 1, by: -1)).reduce(0) { $0 + $1.0 * $1.1 }
        var expected = weightedSum % 101
        if expected == 100 {
            expected = 0
        }
        let actual = digits[9] * 10 + digits[10]
        return expected == actual
    }
}
