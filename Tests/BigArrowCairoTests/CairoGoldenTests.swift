@testable import BigArrowCairo
import BigArrowCore
import CCairo
import Foundation
import Testing

/// Draws the scene of macOS's golden snapshot test with cairo and compares it to the same
/// committed golden PNG, which Core Graphics rendered, with the same tolerances.
@Suite("Cairo golden snapshot")
struct CairoGoldenTests {
    static let canvas = CGSize(width: 640, height: 400)
    static let allowedDifference = 0.005
    static let channelTolerance = 24

    @Test("Cairo draws the arrow like the Core Graphics golden file")
    func matchesGolden() throws {
        let rendered = try render()
        let golden = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../BigArrowCoreTests/Fixtures/golden-arrow.png").standardizedFileURL
        let image = try #require(cairo_image_surface_create_from_png(golden.path))
        defer { cairo_surface_destroy(image) }
        try #require(cairo_surface_status(image) == CAIRO_STATUS_SUCCESS, "cannot read \(golden.path)")
        let difference = try Self.difference(Self.pixels(rendered.surface), Self.pixels(image))
        #expect(difference <= Self.allowedDifference, "\(difference * 100)% of pixels differ")
    }

    func render() throws -> CairoCanvas {
        let display = Display(index: 0, id: 1, frame: CGRect(origin: .zero, size: Self.canvas),
                              visibleFrame: CGRect(origin: .zero, size: Self.canvas), scale: 1)
        let layout = OverlayLayout.plan(OverlayLayout.Request(
            target: .point(CGPoint(x: 470, y: 120)), display: display, signSize: CGSize(width: 220, height: 64),
            style: .arrow, size: .medium, forced: .bottomLeft
        ))
        let canvas = CairoCanvas(size: Self.canvas, scale: 1)
        let cairo = canvas.cairo
        cairo_set_source_rgb(canvas.context, 1, 1, 1)
        cairo_paint(canvas.context)
        let color = try ArrowColor.parse("red")
        cairo.stroke(layout.arrow.shaftPath, color: color, width: ArrowSize.medium.metrics.stroke)
        cairo.fill(layout.arrow.headPath, color: color)
        cairo.fill(layout.arrow.root.path, color: color)
        var sign = ArrowPath()
        sign.addRoundedRect(layout.signRect, radius: 0)
        cairo.fill(sign, color: color)
        return canvas
    }

    /// Every pixel's four channels, premultiplied, in the surface's byte order.
    static func pixels(_ surface: OpaquePointer) throws -> [UInt8] {
        cairo_surface_flush(surface)
        let (width, height) = (Int(cairo_image_surface_get_width(surface)), Int(cairo_image_surface_get_height(surface)))
        let stride = Int(cairo_image_surface_get_stride(surface))
        let data = try #require(cairo_image_surface_get_data(surface))
        var result: [UInt8] = []
        for row in 0..<height {
            result += UnsafeBufferPointer(start: data + row * stride, count: width * 4)
        }
        return result
    }

    static func difference(_ lhs: [UInt8], _ rhs: [UInt8]) throws -> Double {
        try #require(lhs.count == rhs.count, "image sizes differ")
        var differing = 0
        for pixel in stride(from: 0, to: lhs.count, by: 4) {
            let delta = (0..<4).map { abs(Int(lhs[pixel + $0]) - Int(rhs[pixel + $0])) }.max() ?? 0
            if delta > channelTolerance { differing += 1 }
        }
        return Double(differing) / Double(lhs.count / 4)
    }
}
