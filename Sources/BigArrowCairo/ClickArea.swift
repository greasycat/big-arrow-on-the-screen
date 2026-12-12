import BigArrowCore
import Foundation

/// Where a click lands on the arrow, as on macOS (`ClickRegion`): on the sign or the shaft, never
/// near the head or on the target mark, so a click meant for the target still reaches it. A copy
/// chip copies; anywhere else ends the arrow. Wayland input regions are rectangles and swallow
/// every click inside them, so the rectangles stay inside the shape: the sign without its
/// rounded corners, and squares inscribed in the shaft's clickable width.
public struct ClickArea: Sendable {
    /// Display-local top-left points.
    public let rectangles: [CGRect]
    public let chips: [CGRect]

    /// Extra width around the shaft that still counts as a hit, so the line is easy to click.
    static let shaftSlop: CGFloat = 12
    /// Distance around the tip, beyond the head's length, that always clicks through.
    static let tipMargin: CGFloat = 16
    static let markLineWidth: CGFloat = 6

    public init(layout: OverlayLayout, sign: CairoSign) {
        let origin = layout.signRect.origin
        chips = sign.chips.map { $0.rect.offsetBy(dx: origin.x, dy: origin.y) }
        let metrics = layout.size.metrics
        let reach = (metrics.stroke + Self.shaftSlop) / 2
        let clearance = metrics.headLength + Self.tipMargin
        let mark = layout.mark.area?.insetBy(dx: -Self.markLineWidth, dy: -Self.markLineWidth)
        let shaft = Self.squares(along: layout.arrow.shaftPath, reach: reach).filter { square in
            square.center.distance(to: layout.arrow.tip) > clearance + square.width && !(mark?.intersects(square) ?? false)
        }
        rectangles = Self.signBands(layout.signRect, radius: sign.cornerRadius) + shaft
    }

    /// The chip under `point`, if any.
    public func chip(at point: CGPoint) -> Int? {
        chips.firstIndex { $0.contains(point) }
    }

    /// A full-height band without the rounded ends and a full-width band without the rounded top
    /// and bottom: the pill minus its four corner arcs.
    static func signBands(_ rect: CGRect, radius: CGFloat) -> [CGRect] {
        guard radius > 0 else { return [rect] }
        return [rect.insetBy(dx: radius, dy: 0), rect.insetBy(dx: 0, dy: radius)].filter { !$0.isEmpty }
    }

    /// Axis-aligned squares inside circles of radius `reach` around points along the path, close
    /// enough together that they cover a band around the whole line.
    static func squares(along path: ArrowPath, reach: CGFloat) -> [CGRect] {
        let side = reach * 2.squareRoot()
        var squares: [CGRect] = []
        for line in path.polylines() {
            for (from, to) in zip(line, line.dropFirst()) {
                let steps = max(1, Int((from.distance(to: to) / (side / 2)).rounded(.up)))
                for step in 0..<steps {
                    let point = from + (to - from) * (CGFloat(step) / CGFloat(steps))
                    squares.append(CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side))
                }
            }
        }
        return squares
    }
}
