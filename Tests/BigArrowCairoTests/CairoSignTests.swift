@testable import BigArrowCairo
import BigArrowCore
import CCairo
import Foundation
import Testing

@Suite("Cairo sign and PNG")
struct CairoSignTests {
    static let display = Display(
        index: 0, id: 1, frame: CGRect(x: 0, y: 0, width: 1600, height: 1000),
        visibleFrame: CGRect(x: 0, y: 28, width: 1600, height: 972), scale: 2
    )
    static var appearance: SignAppearance { SignAppearance(color: .black, size: .medium, corners: .round) }

    @Test("Every copy chip lies inside the sign, in reading order, and keeps its value")
    func chips() throws {
        let sign = CairoSign(text: try SignText.parse("Code {{483-112}} or {{A7}}"), appearance: Self.appearance, display: Self.display)
        #expect(sign.chips.map(\.value) == ["483-112", "A7"])
        let box = CGRect(origin: .zero, size: sign.size)
        for chip in sign.chips { #expect(box.contains(chip.rect)) }
        #expect(sign.chips[0].rect.minX < sign.chips[1].rect.minX)
    }

    @Test("The close button makes the sign wider, not taller")
    func closeButton() throws {
        var closing = Self.appearance
        closing.closeMark = .cross
        let text = try SignText.parse("Click here")
        let plain = CairoSign(text: text, appearance: Self.appearance, display: Self.display)
        let cross = CairoSign(text: text, appearance: closing, display: Self.display)
        #expect(cross.size.width > plain.size.width)
        #expect(cross.size.height == plain.size.height)
    }

    @Test("A long sentence shrinks the font until it fits the line limit, never below the minimum")
    func shrinks() throws {
        let words = Array(repeating: "words", count: 160).joined(separator: " ")
        let sign = CairoSign(text: try SignText.parse(words), appearance: Self.appearance, display: Self.display)
        #expect(sign.fontSize < ArrowSize.medium.metrics.fontSize)
        #expect(sign.fontSize >= ArrowMetrics.minimumFontSize)
        #expect(sign.lines <= ArrowMetrics.maximumLines || sign.fontSize == ArrowMetrics.minimumFontSize)
    }

    @Test("The PNG covers the arrow plus the margin at the display's scale, and says where it sits")
    func png() throws {
        let sign = CairoSign(text: try SignText.parse("Here"), appearance: Self.appearance, display: Self.display)
        let layout = OverlayLayout.plan(OverlayLayout.Request(
            target: .point(CGPoint(x: 900, y: 500)), display: Self.display, signSize: sign.size, style: .arrow, size: .medium, forced: nil
        ))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bigarrow-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let placed = try CairoPNG.write(layout, sign: sign, appearance: Self.appearance, to: url)
        let crop = CairoScene.drawnBounds(layout).insetBy(dx: -CairoPNG.margin, dy: -CairoPNG.margin)
        let image = try #require(cairo_image_surface_create_from_png(url.path))
        defer { cairo_surface_destroy(image) }
        #expect(Int(cairo_image_surface_get_width(image)) == Int(ceil(crop.width * 2)))
        #expect(Int(cairo_image_surface_get_height(image)) == Int(ceil(crop.height * 2)))
        #expect(placed == [Double(crop.minX), Double(crop.minY), 2])
    }

    @Test("The shadow blur keeps the total coverage and spreads it out")
    func blur() {
        var values = [Float](repeating: 0, count: 41 * 41)
        values[20 * 41 + 20] = 255
        for size in DropShadow.boxSizes(sigma: 5) {
            DropShadow.boxBlur(&values, width: 41, height: 41, radius: (size - 1) / 2)
        }
        #expect(abs(values.reduce(0, +) - 255) < 0.01)
        #expect(values[20 * 41 + 20] < 10)
        #expect(values[20 * 41 + 25] > 0)
    }
}
