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

        return faceRects + sortTopLeft(textRects)
    }

    func detectFaces(in image: CGImage) throws -> [RedactionRect] {
        guard image.width > 0, image.height > 0 else { return [] }

        let faceRequest = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        try handler.perform([faceRequest])

        return makeFaceRects(from: faceRequest.results ?? [])
    }

    private func makeFaceRects(from observations: [VNFaceObservation]) -> [RedactionRect] {
        let sortedBoxes = observations
            .map { toTopLeftFaceRect($0.boundingBox) }
            .filter { $0.width > 0 && $0.height > 0 }
            .sorted {
                if abs($0.minY - $1.minY) > 0.02 {
                    return $0.minY < $1.minY
                }
                return $0.minX < $1.minX
            }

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

        return rects
    }

    private func toTopLeftFaceRect(_ visionRect: CGRect) -> CGRect {
        let topLeft = CGRect(
            x: visionRect.minX,
            y: 1 - visionRect.maxY,
            width: visionRect.width,
            height: visionRect.height
        )

        let padX = topLeft.width * 0.16
        let padTop = topLeft.height * 0.22
        let padBottom = topLeft.height * 0.14

        let padded = CGRect(
            x: topLeft.minX - padX,
            y: topLeft.minY - padTop,
            width: topLeft.width + padX * 2,
            height: topLeft.height + padTop + padBottom
        )
        return padded.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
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

    private func sortTopLeft(_ rects: [RedactionRect]) -> [RedactionRect] {
        rects.sorted {
            if abs($0.normalizedRect.minY - $1.normalizedRect.minY) > 0.02 {
                return $0.normalizedRect.minY < $1.normalizedRect.minY
            }
            return $0.normalizedRect.minX < $1.normalizedRect.minX
        }
    }
}
