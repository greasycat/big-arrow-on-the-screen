import BigArrowCore
import CCairo
import Foundation

/// The finished picture of one layout, stacked like the macOS layer tree (`OverlayLayers`): the
/// arrow reads as one shape, every contrast border sits below every coloured fill, and the
/// coloured shaft is drawn over the sign so it grows out of it. By default one drop shadow for
/// the whole thing; `--border white-black` adds a thin black edge outside the border instead,
/// and `--border black` replaces the border with a thin black outline. Widths are the macOS ones.
public struct CairoScene {
    let layout: OverlayLayout
    let sign: CairoSign
    let appearance: SignAppearance
    /// The copy chip that shows a check, for a moment after its value was copied.
    public var copied: Int?

    static let outlineWidth: CGFloat = 6
    /// The thin black line, added to a stroke's width: 1.5 pt on each side.
    static let edgeWidth: CGFloat = 3
    static let markLineWidth: CGFloat = 6
    static let shadowRadius: CGFloat = 10
    static let shadowDrop: CGFloat = 3
    static let shadowOpacity: Double = 0.35
    /// How far the shadow reaches past the arrow: the blur spreads over about twice its radius.
    public static let shadowReach: CGFloat = shadowRadius * 2 + shadowDrop

    public init(layout: OverlayLayout, sign: CairoSign, appearance: SignAppearance) {
        self.layout = layout
        self.sign = sign
        self.appearance = appearance
    }

    /// Room around the drawn parts: wider than the shadow reaches, so the shadow is never cut off.
    static let margin: CGFloat = max(40, shadowReach + 12)

    /// Union of sign, arrow and mark in display-local top-left points.
    static func drawnBounds(_ layout: OverlayLayout) -> CGRect {
        let rect = layout.signRect.union(layout.arrow.shaftPath.bounds).union(layout.arrow.headPath.bounds)
        return layout.mark.area.map(rect.union) ?? rect
    }

    /// Paints the scene into a whole display's pixels (premultiplied ARGB, the byte order of
    /// cairo's ARGB32 and wl_shm's ARGB8888), clear everywhere else. Only the region around the
    /// arrow is drawn and blurred, snapped to whole pixels so nothing is resampled.
    public func paint(into pixels: UnsafeMutableRawPointer, width: Int, height: Int, scale: CGFloat) {
        let region = Self.drawnBounds(layout).insetBy(dx: -Self.margin, dy: -Self.margin)
        let box = CGRect(x: region.minX * scale, y: region.minY * scale, width: region.width * scale, height: region.height * scale)
            .integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        let target = cairo_image_surface_create_for_data(
            pixels.assumingMemoryBound(to: UInt8.self), CAIRO_FORMAT_ARGB32, Int32(width), Int32(height), Int32(width * 4)
        )
        let context = cairo_create(target)
        defer {
            cairo_destroy(context)
            cairo_surface_flush(target)
            cairo_surface_destroy(target)
        }
        cairo_set_operator(context, CAIRO_OPERATOR_SOURCE)
        cairo_set_source_rgba(context, 0, 0, 0, 0)
        cairo_paint(context)
        guard !box.isNull, !box.isEmpty else { return }
        let points = CGRect(x: box.minX / scale, y: box.minY / scale, width: box.width / scale, height: box.height / scale)
        let canvas = render(size: points.size, scale: scale, offset: points.origin)
        cairo_set_source_surface(context, canvas.surface, box.minX, box.minY)
        cairo_rectangle(context, box.minX, box.minY, box.width, box.height)
        cairo_fill(context)
    }

    /// The scene on a transparent canvas of `size` points, display-local point `offset` at its top-left corner.
    func render(size: CGSize, scale: CGFloat, offset: CGPoint) -> CairoCanvas {
        let content = CairoCanvas(size: size, scale: scale)
        cairo_translate(content.context, -offset.x, -offset.y)
        draw(in: content.cairo)
        guard appearance.border.hasShadow else { return content }
        let result = CairoCanvas(size: size, scale: scale)
        let shadow = DropShadow.make(of: content, sigma: Self.shadowRadius / 2 * scale, opacity: Self.shadowOpacity)
        cairo_identity_matrix(result.context)
        cairo_set_source_surface(result.context, shadow.surface, 0, Self.shadowDrop * scale)
        cairo_paint(result.context)
        cairo_set_source_surface(result.context, content.surface, 0, 0)
        cairo_paint(result.context)
        return result
    }

    /// Everything but the shadow, in display-local top-left points.
    func draw(in cairo: Cairo) {
        let arrow = layout.arrow
        let origin = layout.signRect.origin
        let borders = Self.borders(appearance)
        drawMark(in: cairo, borders: borders)
        // Every black edge (the sign's too) below every white border, or a black line cuts through the white.
        for border in borders.dropLast() { drawBorder(border, in: cairo) }
        sign.drawEdge(in: cairo, at: origin)
        if let border = borders.last { drawBorder(border, in: cairo) }
        sign.drawBody(in: cairo, at: origin)
        cairo.stroke(arrow.shaftPath, color: appearance.color, width: layout.size.metrics.stroke)
        cairo.fill(arrow.root.path, color: appearance.color)
        cairo.fill(arrow.headPath, color: appearance.color)
        sign.drawText(in: cairo, at: origin, copied: copied)
    }

    /// One border colour around shaft, head and root, `extra` points wider than the coloured part.
    func drawBorder(_ border: (color: ArrowColor, extra: CGFloat), in cairo: Cairo) {
        let arrow = layout.arrow
        cairo.stroke(arrow.shaftPath, color: border.color, width: layout.size.metrics.stroke + border.extra)
        cairo.fill(arrow.headPath, color: border.color, outline: border.extra)
        cairo.fill(arrow.root.path, color: border.color, outline: border.extra)
    }

    /// The border colours of every part, outermost first.
    static func borders(_ look: SignAppearance) -> [(color: ArrowColor, extra: CGFloat)] {
        switch look.border {
        case .shadow: [(look.borderTint, outlineWidth)]
        case .whiteBlack: [(look.edgeTint, outlineWidth + edgeWidth), (look.borderTint, outlineWidth)]
        case .black: [(look.edgeTint, edgeWidth)]
        }
    }

    /// Box or ring around the target, border only, no fill: the human must see exactly what is pointed at.
    func drawMark(in cairo: Cairo, borders: [(color: ArrowColor, extra: CGFloat)]) {
        let path: ArrowPath
        switch layout.mark {
        case .none: return
        case .box(let rect): path = .roundedRect(rect, radius: 12)
        case .ring(let center, let radius): path = .circle(center: center, radius: radius)
        }
        for border in borders { cairo.stroke(path, color: border.color, width: Self.markLineWidth + border.extra) }
        cairo.stroke(path, color: appearance.color, width: Self.markLineWidth)
    }
}
