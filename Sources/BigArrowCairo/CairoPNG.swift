import BigArrowCore
import CCairo
import Foundation

/// Renders an arrow into a PNG instead of showing it (`--png`), for documentation and for looking
/// at a change without drawing over anybody's work. The same crop and margin as on macOS.
public enum CairoPNG {
    /// The rendered region: the arrow's bounding box plus the scene's margin, on a transparent background.
    static let margin = CairoScene.margin

    /// Writes the PNG and returns its top-left corner in global points and its pixels per point.
    @discardableResult
    public static func write(_ layout: OverlayLayout, sign: CairoSign, appearance: SignAppearance, to url: URL) throws -> [Double] {
        let crop = CairoScene.drawnBounds(layout).insetBy(dx: -margin, dy: -margin)
            .intersection(CGRect(origin: .zero, size: layout.display.frame.size))
        let scale = layout.display.scale
        let scene = CairoScene(layout: layout, sign: sign, appearance: appearance)
        let canvas = scene.render(size: crop.size, scale: scale, offset: crop.origin)
        cairo_surface_flush(canvas.surface)
        guard cairo_surface_write_to_png(canvas.surface, url.path) == CAIRO_STATUS_SUCCESS else {
            throw BigArrowError.badInput("cannot write a PNG to \(url.path)")
        }
        return [layout.display.frame.minX + crop.minX, layout.display.frame.minY + crop.minY, scale]
    }
}
