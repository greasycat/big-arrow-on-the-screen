import BigArrowCore
import CCairo
import Foundation

/// One `{{value}}` of the sign, as on macOS: the value in a bold monospaced font and Feather's
/// copy icon on a rounded chip filled with the text colour, value and icon in the arrow colour.
/// A value wider than the sign is shortened in the middle; the whole value is copied.
struct CopyChip {
    let value: String
    let fontSize: CGFloat
    let appearance: SignAppearance
    let valueWidth: CGFloat

    /// Shares of the sign's font size, the same as the macOS chip's.
    static let valueShare: CGFloat = 0.78
    static let heightShare: CGFloat = 1.12
    static let paddingShare: CGFloat = 0.36
    static let gapShare: CGFloat = 0.28
    static let iconShare: CGFloat = 0.74

    init(value: String, fontSize: CGFloat, maxWidth: CGFloat, appearance: SignAppearance) {
        self.value = value
        self.fontSize = fontSize
        self.appearance = appearance
        let natural = ceil(Self.valueText(value, fontSize: fontSize).logicalBounds.width)
        let (padding, gap, icon) = ((fontSize * Self.paddingShare).rounded(), (fontSize * Self.gapShare).rounded(),
                                    (fontSize * Self.iconShare).rounded())
        valueWidth = min(natural, maxWidth - padding * 2 - gap - icon)
    }

    var height: CGFloat { ceil(fontSize * Self.heightShare) }
    var padding: CGFloat { (fontSize * Self.paddingShare).rounded() }
    var iconSize: CGFloat { (fontSize * Self.iconShare).rounded() }
    var gap: CGFloat { (fontSize * Self.gapShare).rounded() }
    var size: CGSize { CGSize(width: padding * 2 + valueWidth + gap + iconSize, height: height) }

    /// The chip's box relative to the text baseline, y down, centred on the cap height like macOS.
    func box(capHeight: CGFloat) -> CGRect {
        let bottom = ((capHeight - height) / 2).rounded()
        return CGRect(x: 0, y: -(bottom + height), width: size.width, height: height)
    }

    func draw(in cairo: Cairo, at origin: CGPoint, icon: FeatherIcon) {
        let corner = appearance.corners == .round ? height / 2 : height * 0.18
        cairo.fill(.roundedRect(CGRect(origin: origin, size: size), radius: corner), color: appearance.textTint)
        let text = Self.valueText(value, fontSize: fontSize)
        text.ellipsize(width: valueWidth)
        let lineHeight = ceil(text.logicalBounds.height)
        cairo.set(appearance.color)
        text.show(in: cairo.context, at: CGPoint(x: origin.x + padding, y: origin.y + ((height - lineHeight) / 2).rounded()))
        drawIcon(icon, in: cairo, at: CGPoint(x: origin.x + padding + valueWidth + gap, y: origin.y + (height - iconSize) / 2))
    }

    /// Feather's 24-unit, y-down outline scaled into the icon square and stroked like the original.
    /// The path is built scaled and the stroke made after restoring, so the line width stays in points.
    func drawIcon(_ icon: FeatherIcon, in cairo: Cairo, at origin: CGPoint) {
        let unit = iconSize / FeatherIcon.viewBox
        cairo_save(cairo.context)
        cairo_translate(cairo.context, origin.x, origin.y)
        cairo_scale(cairo.context, unit, unit)
        cairo.add(icon.path)
        cairo_restore(cairo.context)
        cairo.set(appearance.color)
        cairo_set_line_width(cairo.context, FeatherIcon.strokeWidth * unit * 1.15)
        cairo_set_line_cap(cairo.context, CAIRO_LINE_CAP_ROUND)
        cairo_set_line_join(cairo.context, CAIRO_LINE_JOIN_ROUND)
        cairo_stroke(cairo.context)
    }

    static func valueText(_ value: String, fontSize: CGFloat) -> PangoText {
        let font = SignFonts.make(SignFonts.value, size: (fontSize * valueShare).rounded(), weight: PANGO_WEIGHT_BOLD)
        defer { pango_font_description_free(font) }
        return PangoText(value, font: font)
    }
}
