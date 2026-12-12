import BigArrowCore
import CCairo
import Foundation

/// The sign's fonts. macOS draws SF Pro Rounded Heavy; Linux has no one system face, so
/// fontconfig takes the first installed family of each list.
enum SignFonts {
    static let text = "Nunito, Rubik, Noto Sans, DejaVu Sans, sans-serif"
    static let value = "JetBrains Mono, Noto Sans Mono, DejaVu Sans Mono, monospace"

    /// A font description the caller frees with `pango_font_description_free`.
    static func make(_ families: String, size: CGFloat, weight: PangoWeight) -> OpaquePointer {
        guard let font = pango_font_description_new() else { preconditionFailure("Pango cannot allocate a font description") }
        pango_font_description_set_family(font, families)
        pango_font_description_set_weight(font, weight)
        pango_font_description_set_absolute_size(font, Double(size) * Double(PANGO_SCALE))
        return font
    }
}

/// One Pango layout in points, owning its context. Glyph positions are not rounded to whole
/// points, so the layout keeps its shape at every backing scale.
final class PangoText {
    let layout: OpaquePointer

    init(_ text: String, font: OpaquePointer) {
        let context = pango_font_map_create_context(pango_cairo_font_map_get_default())
        pango_context_set_round_glyph_positions(context, 0)
        layout = pango_layout_new(context)
        g_object_unref(UnsafeMutableRawPointer(context))
        pango_layout_set_font_description(layout, font)
        pango_layout_set_text(layout, text, -1)
    }

    deinit {
        g_object_unref(UnsafeMutableRawPointer(layout))
    }

    /// Centred lines of at most `width`, breaking inside a word only when it alone is too wide.
    func wrap(width: CGFloat) {
        pango_layout_set_width(layout, Self.units(width))
        pango_layout_set_wrap(layout, PANGO_WRAP_WORD_CHAR)
        pango_layout_set_alignment(layout, PANGO_ALIGN_CENTER)
    }

    /// One line of at most `width`, shortened in the middle with an ellipsis.
    func ellipsize(width: CGFloat) {
        pango_layout_set_width(layout, Self.units(width))
        pango_layout_set_ellipsize(layout, PANGO_ELLIPSIZE_MIDDLE)
    }

    /// Reserves `box` (relative to the baseline, y down) for the one character at each byte index.
    func reserve(_ boxes: [(index: Int, box: CGRect)]) {
        let list = pango_attr_list_new()
        for (index, box) in boxes {
            var rect = Self.rectangle(box)
            guard let attribute = pango_attr_shape_new(&rect, &rect) else { continue }
            attribute.pointee.start_index = UInt32(index)
            attribute.pointee.end_index = UInt32(index + 3)
            pango_attr_list_insert(list, attribute)
        }
        pango_layout_set_attributes(layout, list)
        pango_attr_list_unref(list)
    }

    var logicalBounds: CGRect {
        var logical = PangoRectangle()
        pango_layout_get_extents(layout, nil, &logical)
        return Self.rect(logical)
    }

    var lineCount: Int { Int(pango_layout_get_line_count(layout)) }

    /// How far a capital rises above the baseline, measured on an "H" (Pango has no metric for it).
    static func capHeight(_ font: OpaquePointer) -> CGFloat {
        let letter = PangoText("H", font: font)
        var ink = PangoRectangle()
        pango_layout_get_extents(letter.layout, &ink, nil)
        return CGFloat(pango_layout_get_baseline(letter.layout) - ink.y) / CGFloat(PANGO_SCALE)
    }

    /// Where the reserved character at `index` landed: its x, and `box` hung from its line's baseline.
    func placed(_ index: Int, box: CGRect) -> CGRect {
        var position = PangoRectangle()
        pango_layout_index_to_pos(layout, Int32(index), &position)
        var (line, x): (Int32, Int32) = (0, 0)
        pango_layout_index_to_line_x(layout, Int32(index), 0, &line, &x)
        let iterator = pango_layout_get_iter(layout)
        defer { pango_layout_iter_free(iterator) }
        for _ in 0..<line { pango_layout_iter_next_line(iterator) }
        let baseline = CGFloat(pango_layout_iter_get_baseline(iterator)) / CGFloat(PANGO_SCALE)
        return CGRect(x: CGFloat(position.x) / CGFloat(PANGO_SCALE), y: baseline + box.minY, width: box.width, height: box.height)
    }

    /// Draws with the context's current colour, the layout's top-left corner at `point`.
    func show(in context: OpaquePointer, at point: CGPoint) {
        cairo_move_to(context, point.x, point.y)
        pango_cairo_update_layout(context, layout)
        pango_cairo_show_layout(context, layout)
    }

    static func units(_ points: CGFloat) -> Int32 { Int32((points * CGFloat(PANGO_SCALE)).rounded()) }

    static func rectangle(_ rect: CGRect) -> PangoRectangle {
        PangoRectangle(x: units(rect.minX), y: units(rect.minY), width: units(rect.width), height: units(rect.height))
    }

    static func rect(_ rectangle: PangoRectangle) -> CGRect {
        let scale = CGFloat(PANGO_SCALE)
        return CGRect(
            x: CGFloat(rectangle.x) / scale, y: CGFloat(rectangle.y) / scale,
            width: CGFloat(rectangle.width) / scale, height: CGFloat(rectangle.height) / scale
        )
    }
}
