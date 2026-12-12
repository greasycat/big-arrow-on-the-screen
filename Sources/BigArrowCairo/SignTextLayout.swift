import BigArrowCore
import CCairo
import Foundation

/// The sign's sentence laid out once with Pango: its size, its lines and where every copy chip
/// landed. Each chip is an object replacement character holding the chip's box, drawn over by
/// cairo afterwards, so a chip's click area is exactly where it is drawn.
struct SignTextLayout {
    let size: CGSize
    let lines: Int
    /// Each chip in top-left points of the text block, in reading order.
    let chips: [CGRect]
    let looks: [CopyChip]
    private let text: PangoText
    private let origin: CGPoint
    private let tint: ArrowColor

    static let placeholder = "\u{FFFC}"

    /// Lays out `text` centred in at most `maxWidth`.
    init(_ text: SignText, fontSize: CGFloat, appearance: SignAppearance, maxWidth: CGFloat) {
        var string = ""
        var starts: [Int] = []
        var looks: [CopyChip] = []
        for segment in text.segments {
            switch segment {
            case .plain(let plain):
                string += plain
            case .copy(let value):
                starts.append(string.utf8.count)
                looks.append(CopyChip(value: value, fontSize: fontSize, maxWidth: maxWidth, appearance: appearance))
                string += Self.placeholder
            }
        }
        let font = SignFonts.make(SignFonts.text, size: fontSize, weight: PANGO_WEIGHT_ULTRABOLD)
        defer { pango_font_description_free(font) }
        let pango = PangoText(string, font: font)
        pango.wrap(width: maxWidth)
        let cap = PangoText.capHeight(font)
        let boxes = looks.map { $0.box(capHeight: cap) }
        pango.reserve(Array(zip(starts, boxes)).map { (index: $0, box: $1) })
        let bounds = pango.logicalBounds
        origin = bounds.origin
        size = CGSize(width: ceil(bounds.width), height: ceil(bounds.height))
        lines = max(1, pango.lineCount)
        chips = zip(starts, boxes).map { start, box in
            pango.placed(start, box: box).offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        }
        (self.text, self.looks, tint) = (pango, looks, appearance.textTint)
    }

    /// Draws the sentence and its chips with the text block's top-left corner at `corner`, chip
    /// number `copied` showing a check instead of the copy icon.
    func draw(in cairo: Cairo, at corner: CGPoint, copied: Int? = nil) {
        cairo.set(tint)
        text.show(in: cairo.context, at: CGPoint(x: corner.x - origin.x, y: corner.y - origin.y))
        for (index, (chip, look)) in zip(chips, looks).enumerated() {
            let place = CGPoint(x: corner.x + chip.minX, y: corner.y + chip.minY)
            look.draw(in: cairo, at: place, icon: index == copied ? .check : .copy)
        }
    }
}
