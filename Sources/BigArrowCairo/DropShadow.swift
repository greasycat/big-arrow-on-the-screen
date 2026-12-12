import CCairo
import Foundation

/// A black copy of a canvas's coverage, blurred. Cairo has no blur, so three box blurs stand in
/// for the Gaussian of a Core Animation shadow (Peter Kovesi, "Fast Almost-Gaussian Filtering", 2010).
enum DropShadow {
    static let passes = 3

    static func make(of content: CairoCanvas, sigma: CGFloat, opacity: Double) -> CairoCanvas {
        let (width, height) = (content.pixelWidth, content.pixelHeight)
        var alpha = coverage(of: content.surface, width: width, height: height)
        for size in boxSizes(sigma: Double(sigma)) {
            boxBlur(&alpha, width: width, height: height, radius: (size - 1) / 2)
        }
        let shadow = CairoCanvas(size: CGSize(width: width, height: height), scale: 1)
        cairo_surface_flush(shadow.surface)
        let stride = Int(cairo_image_surface_get_stride(shadow.surface))
        guard let data = cairo_image_surface_get_data(shadow.surface) else { return shadow }
        data.withMemoryRebound(to: UInt32.self, capacity: stride / 4 * height) { pixels in
            for y in 0..<height {
                for x in 0..<width {
                    let value = UInt32(min(255, (Double(alpha[y * width + x]) * opacity).rounded()))
                    // Premultiplied black: only the alpha byte is set.
                    pixels[y * stride / 4 + x] = value << 24
                }
            }
        }
        cairo_surface_mark_dirty(shadow.surface)
        return shadow
    }

    /// The alpha channel of an ARGB32 surface, one value per pixel.
    static func coverage(of surface: OpaquePointer, width: Int, height: Int) -> [Float] {
        cairo_surface_flush(surface)
        let stride = Int(cairo_image_surface_get_stride(surface))
        guard let data = cairo_image_surface_get_data(surface) else { return [] }
        var alpha = [Float](repeating: 0, count: width * height)
        data.withMemoryRebound(to: UInt32.self, capacity: stride / 4 * height) { pixels in
            for y in 0..<height {
                for x in 0..<width { alpha[y * width + x] = Float(pixels[y * stride / 4 + x] >> 24) }
            }
        }
        return alpha
    }

    /// Odd box widths whose repeated application matches a Gaussian of `sigma` (Kovesi, eq. 4).
    static func boxSizes(sigma: Double) -> [Int] {
        let n = Double(passes)
        let ideal = (12 * sigma * sigma / n + 1).squareRoot()
        var lower = Int(ideal.rounded(.down))
        if lower.isMultiple(of: 2) { lower -= 1 }
        let low = Double(lower)
        let count = Int(((12 * sigma * sigma - n * low * low - 4 * n * low - 3 * n) / (-4 * low - 4)).rounded())
        return (0..<passes).map { $0 < count ? lower : lower + 2 }
    }

    /// One horizontal and one vertical running-sum pass; outside the canvas counts as transparent.
    static func boxBlur(_ values: inout [Float], width: Int, height: Int, radius: Int) {
        guard radius > 0 else { return }
        values = pass(values, lines: (height, width), step: (1, width), radius: radius)
        values = pass(values, lines: (width, height), step: (width, 1), radius: radius)
    }

    /// Averages each of `lines.count` lines of `lines.length` values over a window of 2 `radius` + 1.
    static func pass(_ input: [Float], lines: (count: Int, length: Int), step: (along: Int, across: Int), radius: Int) -> [Float] {
        let (count, length) = lines
        var output = input
        let window = Float(2 * radius + 1)
        for line in 0..<count {
            let base = line * step.across
            var sum: Float = 0
            for index in 0..<min(radius, length) { sum += input[base + index * step.along] }
            for index in 0..<length {
                if index + radius < length { sum += input[base + (index + radius) * step.along] }
                if index - radius - 1 >= 0 { sum -= input[base + (index - radius - 1) * step.along] }
                output[base + index * step.along] = sum / window
            }
        }
        return output
    }
}
