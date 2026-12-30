import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

nonisolated final class ImageRedactor: @unchecked Sendable {
    private let ciContext = CIContext()

    func loadNormalizedCGImage(from data: Data) -> CGImage? {
        guard let ciImage = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            return nil
        }
        return ciContext.createCGImage(ciImage, from: ciImage.extent)
    }

    func render(
        baseImage: CGImage,
        rects: [RedactionRect],
        style: ImageMaskStyle
    ) -> CGImage? {
        let active = rects.filter(\.isEnabled)
        guard !active.isEmpty else { return baseImage }

        let width = baseImage.width
        let height = baseImage.height

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.draw(baseImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        let ciBase = (style == .black) ? nil : CIImage(cgImage: baseImage)

        for rect in active {
            let box = pixelRect(
                from: rect.normalizedRect,
                width: CGFloat(width),
                height: CGFloat(height)
            )
            guard box.width >= 1, box.height >= 1 else { continue }

            switch style {
            case .black:
                ctx.saveGState()
                ctx.setFillColor(CGColor(red: 0.04, green: 0.06, blue: 0.1, alpha: 1))
                ctx.fill(box)
                ctx.restoreGState()

            case .blur, .pixelate:
                guard let ciBase,
                      let cropped = filteredCrop(from: ciBase, box: box, style: style) else {
                    continue
                }
                ctx.draw(cropped, in: box)
            }
        }

        return ctx.makeImage()
    }

    func exportData(from image: CGImage, format: ImageExportFormat) -> Data? {
        let outputImage = format.supportsAlpha ? image : (opaqueCopy(of: image) ?? image)
        let data = NSMutableData()

        guard let destination = CGImageDestinationCreateWithData(
            data,
            format.utType.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }

        var options: [CFString: Any]?
        if format == .jpeg || format == .heic {
            options = [kCGImageDestinationLossyCompressionQuality: 0.9]
        }

        CGImageDestinationAddImage(destination, outputImage, options as CFDictionary?)

        guard CGImageDestinationFinalize(destination), data.length > 0 else {
            return nil
        }
        return data as Data
    }
    
    private func opaqueCopy(of image: CGImage) -> CGImage? {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        guard let ctx = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            return nil
        }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(bounds)
        ctx.draw(image, in: bounds)
        return ctx.makeImage()
    }
    
    private func pixelRect(from normalized: CGRect, width: CGFloat, height: CGFloat) -> CGRect {
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let x = max(0, min(width, normalized.minX * width))
        let w = max(0, min(width - x, normalized.width * width))
        let y = max(0, min(height, (1 - normalized.maxY) * height))
        let h = max(0, min(height - y, normalized.height * height))
        return CGRect(x: x, y: y, width: w, height: h).integral.intersection(bounds)
    }

    private func filteredCrop(
        from ciBase: CIImage,
        box: CGRect,
        style: ImageMaskStyle
    ) -> CGImage? {
        let filterName: String
        let paramKey: String
        let paramValue: CGFloat
        let padding: CGFloat

        switch style {
        case .black:
            return nil
        case .blur:
            let radius = max(12, min(box.width, box.height) * 0.28)
            filterName = "CIGaussianBlur"
            paramKey = kCIInputRadiusKey
            paramValue = radius
            padding = ceil(radius * 2)
        case .pixelate:
            let scale = max(10, min(box.width, box.height) / 5)
            filterName = "CIPixellate"
            paramKey = kCIInputScaleKey
            paramValue = scale
            padding = ceil(scale)
        }

        let expanded = box.insetBy(dx: -padding, dy: -padding).intersection(ciBase.extent)
        guard !expanded.isNull, !expanded.isEmpty else { return nil }

        let region = ciBase.cropped(to: expanded).clampedToExtent()
        guard let filter = CIFilter(name: filterName) else { return nil }
        filter.setValue(region, forKey: kCIInputImageKey)
        filter.setValue(paramValue, forKey: paramKey)

        guard let output = filter.outputImage else { return nil }
        return ciContext.createCGImage(output, from: box)
    }
    
    
}
