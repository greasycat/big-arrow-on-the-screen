import BigArrowCore
import CCairo
import Foundation

/// A copy chip of the sign: where it is (top-left points of the sign) and what a click copies.
public struct SignChip: Sendable {
    public let rect: CGRect
    public let value: String
}

/// The sign, as macOS's `SignRenderer` draws it: a pill (or square) in the arrow colour with its
/// border, heavy text with a copy chip for every `{{value}}`, and with `--close-button` an X in
/// its right end. Drawn in three parts so the scene can put the arrow's borders and root between
/// them, in the same order as the macOS layers. Sizes and spacing are the macOS ones.
public struct CairoSign {
    public let size: CGSize
    public let fontSize: CGFloat
    public let lines: Int
    public let chips: [SignChip]
    let text: SignTextLayout
    let frame: SignFrame
    let appearance: SignAppearance

    static let outline: CGFloat = 3.5
    /// The thin black line of `--border white-black` and `black`, as wide as the arrow's per side.
    static let edge: CGFloat = 1.5
    static let seamOverlap: CGFloat = 0.5

    public init(text sign: SignText, appearance: SignAppearance, display: Display) {
        let maxWidth = display.frame.width * ArrowMetrics.maximumSignWidthShare - SignFrame.paddingX * 2
        var fontSize = appearance.size.metrics.fontSize
        var layout = SignTextLayout(sign, fontSize: fontSize, appearance: appearance, maxWidth: maxWidth)
        // Shrinks the font until the text fits in the line limit, never below the minimum.
        while layout.lines > ArrowMetrics.maximumLines, fontSize > ArrowMetrics.minimumFontSize {
            fontSize = max(fontSize - 2, ArrowMetrics.minimumFontSize)
            layout = SignTextLayout(sign, fontSize: fontSize, appearance: appearance, maxWidth: maxWidth)
        }
        let cross = appearance.closeMark == .cross ? max(SignFrame.crossMinimum, (fontSize * SignFrame.crossShare).rounded()) : 0
        frame = SignFrame(text: layout.size, cross: cross)
        (text, self.appearance, self.fontSize, size, lines) = (layout, appearance, fontSize, frame.pill, layout.lines)
        let textOrigin = frame.textRect.origin
        chips = zip(layout.chips, sign.copyValues).map { rect, value in
            SignChip(rect: rect.offsetBy(dx: textOrigin.x, dy: textOrigin.y), value: value)
        }
    }

    /// The thin black line of `--border white-black` and `black`; nothing for the default.
    func drawEdge(in cairo: Cairo, at origin: CGPoint) {
        let width = Self.edgeWidth(appearance.border)
        guard width > 0 else { return }
        stroke(CGRect(origin: origin, size: size), in: cairo, line: (width, appearance.edgeTint), fill: nil)
    }

    /// Fill and border, inside the edge. It overlaps the edge by half a point so no seam shows.
    func drawBody(in cairo: Cairo, at origin: CGPoint) {
        let inset = max(0, Self.edgeWidth(appearance.border) - Self.seamOverlap)
        let rect = CGRect(origin: origin, size: size).insetBy(dx: inset, dy: inset)
        if appearance.border == .black {
            cairo.fill(.roundedRect(rect, radius: appearance.corners.radius(height: rect.height)), color: appearance.color)
            return
        }
        stroke(rect, in: cairo, line: (Self.outline, appearance.borderTint), fill: appearance.color)
    }

    /// The sentence, its chips (chip number `copied` showing a check) and the X button.
    func drawText(in cairo: Cairo, at origin: CGPoint, copied: Int? = nil) {
        let corner = CGPoint(x: origin.x + frame.textRect.minX, y: origin.y + frame.textRect.minY)
        text.draw(in: cairo, at: corner, copied: copied)
        guard let center = frame.crossCenter else { return }
        drawCross(in: cairo, center: CGPoint(x: origin.x + center.x, y: origin.y + center.y))
    }

    /// The X button: a filled circle with the X on it, colours from `closeTint` and `closeXTint`.
    func drawCross(in cairo: Cairo, center: CGPoint) {
        let diameter = frame.cross
        cairo.fill(.circle(center: center, radius: diameter / 2), color: appearance.closeTint)
        let arm = diameter * 0.2
        var cross = ArrowPath()
        cross.addLines(between: [CGPoint(x: center.x - arm, y: center.y - arm), CGPoint(x: center.x + arm, y: center.y + arm)])
        cross.addLines(between: [CGPoint(x: center.x - arm, y: center.y + arm), CGPoint(x: center.x + arm, y: center.y - arm)])
        cairo.stroke(cross, color: appearance.closeXTint, width: max(2.5, diameter * 0.11))
    }

    /// The radius of the sign's outer corners.
    public var cornerRadius: CGFloat { appearance.corners.radius(height: size.height) }

    static func edgeWidth(_ border: ArrowBorder) -> CGFloat {
        border == .shadow ? 0 : edge
    }

    /// Strokes (and optionally fills) the pill with the line fully inside `rect`.
    func stroke(_ rect: CGRect, in cairo: Cairo, line: (width: CGFloat, color: ArrowColor), fill: ArrowColor?) {
        let inner = rect.insetBy(dx: line.width / 2, dy: line.width / 2)
        let pill = ArrowPath.roundedRect(inner, radius: appearance.corners.radius(height: inner.height))
        if let fill { cairo.fill(pill, color: fill) }
        cairo.stroke(pill, color: line.color, width: line.width)
    }
}

/// The pill around the text, top-left points: room for the X button at the right end when there is one.
struct SignFrame {
    static let paddingX: CGFloat = 30
    static let paddingY: CGFloat = 16
    /// The X: its diameter as a share of the font size (at least the minimum, an easy target),
    /// the gap after the text, and its margin to the sign's edge.
    static let crossShare: CGFloat = 0.8
    static let crossMinimum: CGFloat = 26
    static let crossGap: CGFloat = 12
    static let crossMargin: CGFloat = 20

    let pill: CGSize
    let textRect: CGRect
    let cross: CGFloat
    let crossCenter: CGPoint?

    init(text: CGSize, cross: CGFloat) {
        let height = ceil(text.height + Self.paddingY * 2)
        let crossInset = min(height / 2, cross / 2 + Self.crossMargin)
        let trailing = cross > 0 ? Self.crossGap + cross / 2 + crossInset : Self.paddingX
        pill = CGSize(width: ceil(Self.paddingX + text.width + trailing), height: height)
        textRect = CGRect(x: Self.paddingX, y: (height - text.height) / 2, width: text.width, height: text.height)
        self.cross = cross
        crossCenter = cross > 0 ? CGPoint(x: pill.width - crossInset, y: height / 2) : nil
    }
}
