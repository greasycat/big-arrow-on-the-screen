@testable import BigArrowCairo
import BigArrowCore
import Foundation
import Testing

@Suite("Click area")
struct ClickAreaTests {
    static let display = Display(
        index: 0, id: 1, frame: CGRect(x: 0, y: 0, width: 1600, height: 1000),
        visibleFrame: CGRect(x: 0, y: 0, width: 1600, height: 1000), scale: 1
    )

    static func planned(style: ArrowStyle, shape: ArrowShape) throws -> (OverlayLayout, CairoSign) {
        let appearance = SignAppearance(color: .black, size: .medium, corners: .round)
        let sign = CairoSign(text: try SignText.parse("Copy {{A7-31}} now"), appearance: appearance, display: Self.display)
        let box = CGRect(x: 1000, y: 250, width: 200, height: 80)
        let target: TargetShape = style == .arrow ? .point(box.center) : .rect(box)
        let layout = OverlayLayout.plan(OverlayLayout.Request(
            target: target, display: Self.display, signSize: sign.size, style: style, size: .medium, forced: nil, shape: shape
        ))
        return (layout, sign)
    }

    @Test("Every clickable rectangle lies on the sign or within the shaft's reach, never near the head or the mark",
          arguments: [(ArrowStyle.arrow, ArrowShape.bend), (.box, .zigzag), (.ring, .spiral)])
    func staysOnTheArrow(style: ArrowStyle, shape: ArrowShape) throws {
        let (layout, planned) = try Self.planned(style: style, shape: shape)
        let area = ClickArea(layout: layout, sign: planned)
        let reach = (layout.size.metrics.stroke + ClickArea.shaftSlop) / 2
        let segments = layout.arrow.shaftPath.polylines().flatMap { line in Array(zip(line, line.dropFirst())) }
        let clearance = layout.size.metrics.headLength + ClickArea.tipMargin
        for rect in area.rectangles where !layout.signRect.encloses(rect) {
            let corners = [rect.minX, rect.maxX].flatMap { x in [rect.minY, rect.maxY].map { CGPoint(x: x, y: $0) } }
            let nearest = corners.map { corner in segments.map { Self.distance(corner, $0.0, $0.1) }.min() ?? .infinity }.max() ?? 0
            #expect(nearest <= reach + 1, "a clickable square leaves the shaft by \(nearest - reach) pt")
            #expect(rect.center.distance(to: layout.arrow.tip) > clearance)
            if let mark = layout.mark.area { #expect(!mark.intersects(rect)) }
        }
        #expect(area.rectangles.count > 2)
    }

    /// Distance from `point` to the segment from `start` to `end`.
    static func distance(_ point: CGPoint, _ start: CGPoint, _ end: CGPoint) -> CGFloat {
        let along = end - start
        let length = along.dot(along)
        let t = length > 0 ? min(1, max(0, (point - start).dot(along) / length)) : 0
        return point.distance(to: start + along * t)
    }

    @Test("The rounded corners of the sign stay click-through; its middle does not")
    func signCorners() throws {
        let (layout, sign) = try Self.planned(style: .arrow, shape: .bend)
        let area = ClickArea(layout: layout, sign: sign)
        let rect = layout.signRect
        #expect(!area.rectangles.contains { $0.contains(CGPoint(x: rect.minX + 1, y: rect.minY + 1)) })
        #expect(area.rectangles.contains { $0.contains(rect.center) })
    }

    @Test("A click on the copy chip finds it, in display-local points")
    func chip() throws {
        let (layout, sign) = try Self.planned(style: .arrow, shape: .bend)
        let area = ClickArea(layout: layout, sign: sign)
        let chip = try #require(area.chips.first)
        #expect(layout.signRect.contains(chip))
        #expect(area.chip(at: chip.center) == 0)
        #expect(area.chip(at: CGPoint(x: layout.signRect.minX + 5, y: layout.signRect.midY)) == nil)
    }
}
