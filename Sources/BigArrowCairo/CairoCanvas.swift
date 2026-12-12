import BigArrowCore
import CCairo
import Foundation

/// A transparent ARGB bitmap of a size in points at a backing scale, drawn in top-left points:
/// the space the layout uses, so nothing is flipped.
final class CairoCanvas {
    let surface: OpaquePointer
    let context: OpaquePointer
    let pixelWidth: Int
    let pixelHeight: Int
    let scale: CGFloat

    init(size: CGSize, scale: CGFloat) {
        pixelWidth = max(1, Int(ceil(size.width * scale)))
        pixelHeight = max(1, Int(ceil(size.height * scale)))
        self.scale = scale
        surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, Int32(pixelWidth), Int32(pixelHeight))
        context = cairo_create(surface)
        cairo_scale(context, scale, scale)
    }

    deinit {
        cairo_destroy(context)
        cairo_surface_destroy(surface)
    }

    var cairo: Cairo { Cairo(context: context) }
}

/// Drawing helpers on one cairo context.
struct Cairo {
    let context: OpaquePointer

    func set(_ color: ArrowColor, alpha: Double = 1) {
        cairo_set_source_rgba(context, color.red, color.green, color.blue, alpha)
    }

    /// Replaces the current path with `path`. Cairo has only cubic curves, so a quadratic one is
    /// raised to the cubic with the same shape.
    func add(_ path: ArrowPath) {
        cairo_new_path(context)
        var (current, start) = (CGPoint.zero, CGPoint.zero)
        for element in path.elements {
            switch element {
            case .move(let point):
                cairo_move_to(context, point.x, point.y)
                (current, start) = (point, point)
            case .line(let point):
                cairo_line_to(context, point.x, point.y)
                current = point
            case .quad(let point, let control):
                let (one, two) = (current + (control - current) * (2 / 3), point + (control - point) * (2 / 3))
                cairo_curve_to(context, one.x, one.y, two.x, two.y, point.x, point.y)
                current = point
            case .cubic(let point, let control1, let control2):
                cairo_curve_to(context, control1.x, control1.y, control2.x, control2.y, point.x, point.y)
                current = point
            case .close:
                cairo_close_path(context)
                current = start
            }
        }
    }

    /// Strokes with round caps and joins, like the macOS shape layers.
    func stroke(_ path: ArrowPath, color: ArrowColor, width: CGFloat) {
        add(path)
        set(color)
        cairo_set_line_width(context, width)
        cairo_set_line_cap(context, CAIRO_LINE_CAP_ROUND)
        cairo_set_line_join(context, CAIRO_LINE_JOIN_ROUND)
        cairo_stroke(context)
    }

    /// Fills, then strokes the same colour `outline` wide around it when it is above zero.
    func fill(_ path: ArrowPath, color: ArrowColor, outline: CGFloat = 0) {
        add(path)
        set(color)
        guard outline > 0 else {
            cairo_fill(context)
            return
        }
        cairo_fill_preserve(context)
        cairo_set_line_width(context, outline)
        cairo_set_line_join(context, CAIRO_LINE_JOIN_ROUND)
        cairo_stroke(context)
    }
}

extension ArrowPath {
    static func roundedRect(_ rect: CGRect, radius: CGFloat) -> ArrowPath {
        var path = ArrowPath()
        path.addRoundedRect(rect, radius: radius)
        return path
    }

    static func circle(center: CGPoint, radius: CGFloat) -> ArrowPath {
        var path = ArrowPath()
        path.move(to: CGPoint(x: center.x + radius, y: center.y))
        path.addUnitArc(from: 0, sweep: 2 * .pi) { center + $0 * radius }
        path.closeSubpath()
        return path
    }
}
