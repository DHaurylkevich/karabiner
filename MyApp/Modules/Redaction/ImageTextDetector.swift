import CoreGraphics
import Foundation
import Vision

nonisolated struct ImageTextDetector: Sendable {
    private let textDetector: SensitiveTextDetector

    init(textDetector: SensitiveTextDetector = SensitiveTextDetector()) {
        self.textDetector = textDetector
    }

    func detect(in image: CGImage) throws -> [RedactionRect] {
        guard image.width > 0, image.height > 0 else { return [] }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["ru-RU", "en-US"]
        request.usesLanguageCorrection = false

        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        try handler.perform([request])

        guard let observations = request.results, !observations.isEmpty else {
            return []
        }

        var rects: [RedactionRect] = []

        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let line = candidate.string
            let findings = textDetector.detect(in: line)

            for finding in findings {
                guard let box = try? candidate.boundingBox(for: finding.range) else {
                    continue
                }
                let normalized = toTopLeftPaddedRect(box.boundingBox)
                guard normalized.width > 0, normalized.height > 0 else { continue }

                rects.append(
                    RedactionRect(
                        normalizedRect: normalized,
                        label: finding.value,
                        category: finding.category,
                        isEnabled: true,
                        isManual: false
                    )
                )
            }
        }

        return rects.sorted {
            if abs($0.normalizedRect.minY - $1.normalizedRect.minY) > 0.02 {
                return $0.normalizedRect.minY < $1.normalizedRect.minY
            }
            return $0.normalizedRect.minX < $1.normalizedRect.minX
        }
    }

    private func toTopLeftPaddedRect(_ visionRect: CGRect) -> CGRect {
        let topLeft = CGRect(
            x: visionRect.minX,
            y: 1 - visionRect.maxY,
            width: visionRect.width,
            height: visionRect.height
        )

        let padX = topLeft.height * 0.15
        let padY = topLeft.height * 0.12
        let padded = topLeft.insetBy(dx: -padX, dy: -padY)
        return padded.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }
}
