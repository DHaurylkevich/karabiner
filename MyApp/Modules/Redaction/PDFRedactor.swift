import CoreGraphics
import Foundation
import PDFKit

nonisolated enum PDFDetectionSource: String, Sendable {
    case embeddedText = "Текст"
    case ocr = "OCR"
    case mixed = "Текст + OCR"
    case none = "Нет текста"
}

nonisolated struct PDFPageAnalysis: Sendable {
    let rects: [RedactionRect]
    let source: PDFDetectionSource
}

nonisolated final class PDFRedactor: @unchecked Sendable {
    private let textDetector: SensitiveTextDetector
    private let imageDetector: ImageTextDetector
    private let imageRedactor: ImageRedactor

    private static let previewMaxDimension: CGFloat = 2000
    private static let exportMaxDimension: CGFloat = 2400

    init(
        textDetector: SensitiveTextDetector = SensitiveTextDetector(),
        imageDetector: ImageTextDetector? = nil,
        imageRedactor: ImageRedactor = ImageRedactor()
    ) {
        self.textDetector = textDetector
        self.imageDetector = imageDetector ?? ImageTextDetector(textDetector: textDetector)
        self.imageRedactor = imageRedactor
    }

    func displaySize(for page: PDFPage) -> CGSize {
        let cropBox = page.bounds(for: .cropBox)
        let rotation = normalizedRotation(page.rotation)
        if rotation == 90 || rotation == 270 {
            return CGSize(width: cropBox.height, height: cropBox.width)
        }
        return cropBox.size
    }

    func renderPage(
        _ page: PDFPage,
        maxDimension: CGFloat = previewMaxDimension
    ) -> CGImage? {
        let size = displaySize(for: page)
        guard size.width > 0, size.height > 0 else { return nil }

        let scale = min(maxDimension / size.width, maxDimension / size.height, 2.5)
        let pixelWidth = max(1, Int((size.width * scale).rounded()))
        let pixelHeight = max(1, Int((size.height * scale).rounded()))

        guard let ctx = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))

        ctx.saveGState()
        ctx.scaleBy(
            x: CGFloat(pixelWidth) / size.width,
            y: CGFloat(pixelHeight) / size.height
        )
        page.draw(with: .cropBox, to: ctx)
        ctx.restoreGState()

        return ctx.makeImage()
    }

    func detectSensitiveRegions(
        on page: PDFPage,
        renderedImage: CGImage
    ) throws -> PDFPageAnalysis {
        let embeddedText = page.string ?? ""
        let trimmedCount = embeddedText.trimmingCharacters(in: .whitespacesAndNewlines).count

        var embeddedRects: [RedactionRect] = []
        if trimmedCount > 0 {
            embeddedRects = detectInEmbeddedText(embeddedText, on: page)
        }

        // If the page has substantial embedded text, trust it and skip slower OCR.
        if trimmedCount >= 12 {
            return PDFPageAnalysis(rects: sortTopLeft(embeddedRects), source: .embeddedText)
        }

        // Otherwise treat it as a scan/image-heavy page and run Vision OCR.
        let ocrRects = try imageDetector.detect(in: renderedImage)
        if embeddedRects.isEmpty {
            let source: PDFDetectionSource = ocrRects.isEmpty ? .none : .ocr
            return PDFPageAnalysis(rects: ocrRects, source: source)
        }

        let merged = mergeNonOverlapping(primary: embeddedRects, secondary: ocrRects)
        let source: PDFDetectionSource = merged.count > embeddedRects.count ? .mixed : .embeddedText
        return PDFPageAnalysis(rects: sortTopLeft(merged), source: source)
    }

    /// Exports a brand-new rasterized PDF with redactions burned into page pixels
    /// so no hidden text layer or sensitive metadata survives in the output file.
    func exportRedactedPDF(
        document: PDFDocument,
        rectsByPage: [Int: [RedactionRect]],
        style: ImageMaskStyle
    ) -> Data? {
        let outputData = NSMutableData()
        guard let consumer = CGDataConsumer(data: outputData as CFMutableData),
              let pdfContext = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            return nil
        }

        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            let size = displaySize(for: page)
            guard size.width > 0, size.height > 0 else { continue }

            var mediaBox = CGRect(origin: .zero, size: size)
            guard let pageImage = renderPage(page, maxDimension: Self.exportMaxDimension) else {
                continue
            }
            let pageRects = rectsByPage[pageIndex] ?? []
            let finalImage = imageRedactor.render(
                baseImage: pageImage,
                rects: pageRects,
                style: style
            ) ?? pageImage

            pdfContext.beginPDFPage(
                [kCGPDFContextMediaBox as String: Data(bytes: &mediaBox, count: MemoryLayout<CGRect>.size)] as CFDictionary
            )
            pdfContext.draw(finalImage, in: mediaBox)
            pdfContext.endPDFPage()
        }

        pdfContext.closePDF()
        return outputData as Data
    }

    // MARK: - Helpers

    private func detectInEmbeddedText(_ text: String, on page: PDFPage) -> [RedactionRect] {
        let findings = textDetector.detect(in: text)
        guard !findings.isEmpty else { return [] }

        let size = displaySize(for: page)
        guard size.width > 0, size.height > 0 else { return [] }
        let transform = page.transform(for: .cropBox)

        var rects: [RedactionRect] = []
        for finding in findings {
            let nsRange = NSRange(finding.range, in: text)
            guard let selection = page.selection(for: nsRange) else { continue }

            let lines = selection.selectionsByLine()
            let pieces = lines.isEmpty ? [selection] : lines

            for piece in pieces {
                let pageBounds = piece.bounds(for: page)
                guard !pageBounds.isEmpty else { continue }

                let transformed = pageBounds.applying(transform)
                let normalized = CGRect(
                    x: transformed.minX / size.width,
                    y: 1 - (transformed.maxY / size.height),
                    width: transformed.width / size.width,
                    height: transformed.height / size.height
                )

                let padded = padAndClamp(normalized)
                guard padded.width > 0, padded.height > 0 else { continue }

                rects.append(
                    RedactionRect(
                        normalizedRect: padded,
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

    private func padAndClamp(_ rect: CGRect) -> CGRect {
        let padX = rect.height * 0.14
        let padY = rect.height * 0.10
        return rect
            .insetBy(dx: -padX, dy: -padY)
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    private func mergeNonOverlapping(
        primary: [RedactionRect],
        secondary: [RedactionRect]
    ) -> [RedactionRect] {
        var result = primary
        for candidate in secondary {
            let overlaps = primary.contains { existing in
                let inter = existing.normalizedRect.intersection(candidate.normalizedRect)
                guard !inter.isNull else { return false }
                let minArea = min(
                    existing.normalizedRect.width * existing.normalizedRect.height,
                    candidate.normalizedRect.width * candidate.normalizedRect.height
                )
                return minArea > 0 && (inter.width * inter.height) / minArea > 0.35
            }
            if !overlaps {
                result.append(candidate)
            }
        }
        return result
    }

    private func sortTopLeft(_ rects: [RedactionRect]) -> [RedactionRect] {
        rects.sorted {
            if abs($0.normalizedRect.minY - $1.normalizedRect.minY) > 0.02 {
                return $0.normalizedRect.minY < $1.normalizedRect.minY
            }
            return $0.normalizedRect.minX < $1.normalizedRect.minX
        }
    }

    private func normalizedRotation(_ rotation: Int) -> Int {
        ((rotation % 360) + 360) % 360
    }
}
