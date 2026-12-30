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

        let textRequest = VNRecognizeTextRequest()
        textRequest.recognitionLevel = .accurate
        textRequest.recognitionLanguages = ["ru-RU", "en-US"]
        textRequest.usesLanguageCorrection = false

        let faceRequest = VNDetectFaceRectanglesRequest()

        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        try handler.perform([textRequest, faceRequest])

        let faceRects = makeFaceRects(from: faceRequest.results ?? [])
        let textRects = makeTextRects(from: textRequest.results ?? [])

        return faceRects + RedactionRectGeometry.sortTopLeft(textRects)
    }

    func detectFaces(in image: CGImage) throws -> [RedactionRect] {
        guard image.width > 0, image.height > 0 else { return [] }

        let faceRequest = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        try handler.perform([faceRequest])

        return makeFaceRects(from: faceRequest.results ?? [])
    }

    private func makeFaceRects(from observations: [VNFaceObservation]) -> [RedactionRect] {
        let sortedBoxes = RedactionRectGeometry.sortTopLeft(
            observations
                .map { RedactionRectGeometry.paddedFromVisionFace($0.boundingBox) }
                .filter { $0.width > 0 && $0.height > 0 }
        )

        return sortedBoxes.enumerated().map { index, rect in
            RedactionRect(
                normalizedRect: rect,
                label: "Лицо \(index + 1)",
                category: .face,
                isEnabled: true,
                isManual: false
            )
        }
    }

    private func makeTextRects(from observations: [VNRecognizedTextObservation]) -> [RedactionRect] {
        var rects: [RedactionRect] = []

        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let line = candidate.string
            let findings = textDetector.detect(in: line)

            for finding in findings {
                guard let box = try? candidate.boundingBox(for: finding.range) else {
                    continue
                }
                let normalized = RedactionRectGeometry.paddedFromVisionText(box.boundingBox)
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

        return rects
    }
}
