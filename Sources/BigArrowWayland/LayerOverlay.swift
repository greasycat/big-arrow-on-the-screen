import BigArrowCairo
import BigArrowCore
import CWayland
import Foundation

/// A transparent surface covering one output on the overlay layer, above every window and above
/// fullscreen ones: wlr-layer-shell with namespace `bigarrow`. It never takes keyboard focus, and
/// its input region is only the rectangles set clickable, so every other click goes through to
/// the window below. Drawing needs no permission. The buffer has the output's pixels and the
/// viewport maps it onto its logical size.
@MainActor
public final class LayerOverlay {
    let client: WaylandClient
    let surface: OpaquePointer
    let layerSurface: OpaquePointer
    let viewport: OpaquePointer?
    let scale: CGFloat
    private var scene: CairoScene?
    private var buffer: ShmBuffer?
    private var size = (width: 0, height: 0)
    private var clickable: [CGRect] = []
    private var hidden = false
    /// Called once the first frame is on its way to the screen.
    public var onShown: (() -> Void)?
    /// Called when the compositor takes the surface away, e.g. because its output was unplugged.
    public var onClosed: (() -> Void)?
    /// Called when a frame cannot be drawn, so the arrow never stays up invisibly.
    public var onFailed: ((Error) -> Void)?
    /// Called on a left click inside the clickable rectangles, with the display-local point.
    public var onClick: ((CGPoint) -> Void)?

    public static let namespace = "bigarrow"

    public init(client: WaylandClient, outputName: String?, scale: CGFloat) throws {
        guard let compositor = client.compositor, let shell = client.layerShell else {
            throw BigArrowError.unresolvable("the Wayland compositor has no wlr-layer-shell")
        }
        guard let output = client.output(named: outputName) else {
            throw BigArrowError.unresolvable("no Wayland output named \(outputName ?? "?") for the target's display")
        }
        self.client = client
        self.scale = scale
        guard let surface = wl_compositor_create_surface(compositor),
              let layerSurface = zwlr_layer_shell_v1_get_layer_surface(
                  shell, surface, output, ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY.rawValue, Self.namespace
              ) else {
            throw BigArrowError.unresolvable("the Wayland compositor refused the overlay surface")
        }
        (self.surface, self.layerSurface) = (surface, layerSurface)
        viewport = client.viewporter.map { wp_viewporter_get_viewport($0, surface) }
        configureSurface()
        zwlr_layer_surface_v1_add_listener(layerSurface, Self.listener, Unmanaged.passUnretained(self).toOpaque())
        client.onClick = { [weak self] clicked, point in
            guard let self, clicked == self.surface else { return }
            self.onClick?(point)
        }
    }

    /// All four edges anchored and no exclusive zone: the whole output, bars included.
    func configureSurface() {
        let edges: [zwlr_layer_surface_v1_anchor] = [
            ZWLR_LAYER_SURFACE_V1_ANCHOR_TOP, ZWLR_LAYER_SURFACE_V1_ANCHOR_BOTTOM,
            ZWLR_LAYER_SURFACE_V1_ANCHOR_LEFT, ZWLR_LAYER_SURFACE_V1_ANCHOR_RIGHT
        ]
        zwlr_layer_surface_v1_set_anchor(layerSurface, edges.reduce(0) { $0 | $1.rawValue })
        zwlr_layer_surface_v1_set_exclusive_zone(layerSurface, -1)
        zwlr_layer_surface_v1_set_keyboard_interactivity(layerSurface, ZWLR_LAYER_SURFACE_V1_KEYBOARD_INTERACTIVITY_NONE.rawValue)
        applyInputRegion()
    }

    /// Only these rectangles (display-local points) take clicks; the rest of the output lets them through.
    public func setClickable(_ rectangles: [CGRect]) {
        clickable = rectangles
        applyInputRegion()
        if size.width > 0 { wl_surface_commit(surface) }
        client.flush()
    }

    /// Hides without ending: nothing drawn and nothing clickable, until shown again.
    public func setHidden(_ hidden: Bool) {
        guard hidden != self.hidden else { return }
        self.hidden = hidden
        applyInputRegion()
        draw()
    }

    /// Input regions are double-buffered: this one applies with the next commit.
    func applyInputRegion() {
        guard let compositor = client.compositor else { return }
        let region = wl_compositor_create_region(compositor)
        for rect in hidden ? [] : clickable {
            let box = rect.integral
            wl_region_add(region, Int32(box.minX), Int32(box.minY), Int32(box.width), Int32(box.height))
        }
        wl_surface_set_input_region(surface, region)
        wl_region_destroy(region)
    }

    /// Shows `scene`. The compositor answers the first commit with the surface's size, and the
    /// frame is drawn then.
    public func show(_ scene: CairoScene) {
        self.scene = scene
        if size.width > 0 { draw() } else { wl_surface_commit(surface) }
        client.flush()
    }

    public func dismiss() {
        zwlr_layer_surface_v1_destroy(layerSurface)
        viewport.map(wp_viewport_destroy)
        wl_surface_destroy(surface)
        buffer?.destroy()
        client.flush()
    }

    func configured(serial: UInt32, width: UInt32, height: UInt32) {
        zwlr_layer_surface_v1_ack_configure(layerSurface, serial)
        let first = size.width == 0
        size = (Int(width), Int(height))
        draw()
        if first { onShown?() }
    }

    func draw() {
        guard let scene, let shm = client.shm, size.width > 0 else { return }
        let pixelScale = viewport == nil ? 1 : scale
        let (width, height) = (Int((CGFloat(size.width) * pixelScale).rounded()), Int((CGFloat(size.height) * pixelScale).rounded()))
        let next: ShmBuffer
        do {
            next = try ShmBuffer(shm: shm, width: width, height: height)
        } catch {
            onFailed?(error)
            return
        }
        // A fresh shared-memory buffer is all zeros: fully transparent while hidden.
        if !hidden { scene.paint(into: next.pixels, width: width, height: height, scale: pixelScale) }
        wl_surface_attach(surface, next.buffer, 0, 0)
        if let viewport { wp_viewport_set_destination(viewport, Int32(size.width), Int32(size.height)) }
        wl_surface_damage_buffer(surface, 0, 0, Int32(width), Int32(height))
        wl_surface_commit(surface)
        buffer?.destroy()
        buffer = next
        client.flush()
    }

    nonisolated(unsafe) static let listener: UnsafeMutablePointer<zwlr_layer_surface_v1_listener> = {
        let listener = UnsafeMutablePointer<zwlr_layer_surface_v1_listener>.allocate(capacity: 1)
        listener.initialize(to: zwlr_layer_surface_v1_listener(
            configure: { data, _, serial, width, height in
                guard let data else { return }
                let overlay = Unmanaged<LayerOverlay>.fromOpaque(data).takeUnretainedValue()
                MainActor.assumeIsolated { overlay.configured(serial: serial, width: width, height: height) }
            },
            closed: { data, _ in
                guard let data else { return }
                let overlay = Unmanaged<LayerOverlay>.fromOpaque(data).takeUnretainedValue()
                MainActor.assumeIsolated { overlay.onClosed?() }
            }
        ))
        return listener
    }()
}
