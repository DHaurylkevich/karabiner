import CoreGraphics
import Foundation

nonisolated enum RedactionRectGeometry {
    static let unitBounds = CGRect(x: 0, y: 0, width: 1, height: 1)

    static func flipFromBottomLeft(_ rect: CGRect) -> CGRect {
        CGRect(
            x: rect.minX,
            y: 1 - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    static func paddedAndClamped(
        _ normalizedRect: CGRect,
        padX: CGFloat,
        padTop: CGFloat,
        padBottom: CGFloat
    ) -> CGRect {
        let padded = CGRect(
            x: normalizedRect.minX - padX,
            y: normalizedRect.minY - padTop,
            width: normalizedRect.width + padX * 2,
            height: normalizedRect.height + padTop + padBottom
        )
        let clamped = padded.intersection(unitBounds)
        return clamped.isNull ? .zero : clamped
    }

    static func paddedFromVisionText(_ visionRect: CGRect) -> CGRect {
        let topLeft = flipFromBottomLeft(visionRect)
        let padX = topLeft.height * 0.15
        let padY = topLeft.height * 0.12
        return paddedAndClamped(topLeft, padX: padX, padTop: padY, padBottom: padY)
    }

    static func paddedFromVisionFace(_ visionRect: CGRect) -> CGRect {
        let topLeft = flipFromBottomLeft(visionRect)
        return paddedAndClamped(
            topLeft,
            padX: topLeft.width * 0.16,
            padTop: topLeft.height * 0.22,
            padBottom: topLeft.height * 0.14
        )
    }

    static func isValidPixelSize(
        _ normalizedRect: CGRect,
        imageWidth: Int,
        imageHeight: Int,
        minPixels: CGFloat = 2
    ) -> Bool {
        normalizedRect.width * CGFloat(imageWidth) >= minPixels
            && normalizedRect.height * CGFloat(imageHeight) >= minPixels
    }

    static func sortTopLeft(_ rects: [CGRect]) -> [CGRect] {
        rects.sorted {
            if abs($0.minY - $1.minY) > 0.02 {
                return $0.minY < $1.minY
            }
            return $0.minX < $1.minX
        }
    }

    static func sortTopLeft(_ rects: [RedactionRect]) -> [RedactionRect] {
        rects.sorted {
            if abs($0.normalizedRect.minY - $1.normalizedRect.minY) > 0.02 {
                return $0.normalizedRect.minY < $1.normalizedRect.minY
            }
            return $0.normalizedRect.minX < $1.normalizedRect.minX
        }
    }

    static func smallestRectID(
        containing normalizedPoint: CGPoint,
        in rects: [RedactionRect]
    ) -> UUID? {
        rects
            .filter { $0.normalizedRect.contains(normalizedPoint) }
            .min { lhs, rhs in
                (lhs.normalizedRect.width * lhs.normalizedRect.height)
                    < (rhs.normalizedRect.width * rhs.normalizedRect.height)
            }?
            .id
    }
}
