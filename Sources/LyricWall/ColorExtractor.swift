import AppKit
import CoreGraphics

enum ColorExtractor {
    static func extractPalette(from image: NSImage) -> ArtworkPalette {
        let size = 48
        guard let cgImage = resizedCGImage(from: image, width: size, height: size),
              let data = cgImage.dataProvider?.data,
              let ptr = CFDataGetBytePtr(data) else {
            return .default
        }

        let bytesPerPixel = max(4, cgImage.bitsPerPixel / 8)
        let bytesPerRow = cgImage.bytesPerRow

        func readPixel(x: Int, y: Int) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
            let offset = y * bytesPerRow + x * bytesPerPixel
            let r = CGFloat(ptr[offset]) / 255.0
            let g = CGFloat(ptr[offset + 1]) / 255.0
            let b = CGFloat(ptr[offset + 2]) / 255.0
            return (r, g, b)
        }

        // Average right-edge strip (for seamless visual continuation from artwork into gradient)
        var edgeR: CGFloat = 0, edgeG: CGFloat = 0, edgeB: CGFloat = 0
        var edgeCount: CGFloat = 0
        for y in 0..<size {
            for x in (size - 10)..<size {
                let p = readPixel(x: x, y: y)
                edgeR += p.r; edgeG += p.g; edgeB += p.b
                edgeCount += 1
            }
        }
        let rawEdge = edgeCount > 0
            ? RGBColor(r: edgeR / edgeCount, g: edgeG / edgeCount, b: edgeB / edgeCount)
            : .defaultDeep

        // Overall average + saturation-weighted vibrant accent
        var avgR: CGFloat = 0, avgG: CGFloat = 0, avgB: CGFloat = 0
        var count: CGFloat = 0

        var vibR: CGFloat = 0, vibG: CGFloat = 0, vibB: CGFloat = 0
        var vibWeight: CGFloat = 0

        var darkR: CGFloat = 0, darkG: CGFloat = 0, darkB: CGFloat = 0
        var darkWeight: CGFloat = 0

        for y in 0..<size {
            for x in 0..<size {
                let p = readPixel(x: x, y: y)
                avgR += p.r; avgG += p.g; avgB += p.b
                count += 1

                let maxC = max(p.r, max(p.g, p.b))
                let minC = min(p.r, min(p.g, p.b))
                let sat = maxC > 0.001 ? (maxC - minC) / maxC : 0
                let lum = 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b

                let vW = pow(sat, 1.8) * (lum > 0.12 && lum < 0.85 ? 1.0 : 0.2)
                if vW > 0.02 {
                    vibR += p.r * vW; vibG += p.g * vW; vibB += p.b * vW
                    vibWeight += vW
                }

                let dW = max(0, 0.55 - lum)
                if dW > 0.05 {
                    darkR += p.r * dW; darkG += p.g * dW; darkB += p.b * dW
                    darkWeight += dW
                }
            }
        }

        let avg = count > 0 ? RGBColor(r: avgR / count, g: avgG / count, b: avgB / count) : .defaultMid
        let vibrant = vibWeight > 0.5
            ? RGBColor(r: vibR / vibWeight, g: vibG / vibWeight, b: vibB / vibWeight)
            : rawEdge
        let darkBase = darkWeight > 0.5
            ? RGBColor(r: darkR / darkWeight, g: darkG / darkWeight, b: darkB / darkWeight)
            : avg.darkened(by: 0.48)

        // Ensure white lyrics always have rich, high-contrast backdrop (like the SZA SOS concept)
        let deep = clampLuminance(darkBase.mixed(with: rawEdge, amount: 0.35), minL: 0.04, maxL: 0.16)
        let mid = clampLuminance(rawEdge.mixed(with: vibrant, amount: 0.30), minL: 0.12, maxL: 0.28)
        let accent = clampLuminance(vibrant.mixed(with: avg, amount: 0.20), minL: 0.18, maxL: 0.40)
        let edge = clampLuminance(rawEdge, minL: 0.06, maxL: 0.26)

        return ArtworkPalette(deep: deep, mid: mid, accent: accent, edge: edge)
    }

    private static func clampLuminance(_ color: RGBColor, minL: CGFloat, maxL: CGFloat) -> RGBColor {
        let lum = 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b
        if lum < 0.001 {
            return RGBColor(r: minL, g: minL, b: minL)
        }
        if lum > maxL {
            let scale = maxL / lum
            return RGBColor(r: color.r * scale, g: color.g * scale, b: color.b * scale)
        }
        if lum < minL {
            let scale = min(2.2, minL / lum)
            return RGBColor(
                r: min(1, color.r * scale),
                g: min(1, color.g * scale),
                b: min(1, color.b * scale)
            )
        }
        return color
    }

    private static func resizedCGImage(from image: NSImage, width: Int, height: Int) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        var imageRect = CGRect(origin: .zero, size: image.size)
        guard let cg = image.cgImage(forProposedRect: &imageRect, context: nil, hints: nil) else {
            return nil
        }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: rect)
        return ctx.makeImage()
    }
}
