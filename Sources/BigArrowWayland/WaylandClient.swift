import BigArrowCore
import CWayland
import Foundation

/// One connection to the Wayland compositor with the globals an overlay needs, and every output
/// with the connector name it announces (`DP-4`), which is how Hyprland names its monitors.
/// Events are read on the main queue, so every listener runs on the main actor.
@MainActor
public final class WaylandClient {
    let display: OpaquePointer
    private let registry: OpaquePointer
    private(set) var compositor: OpaquePointer?
    private(set) var shm: OpaquePointer?
    private(set) var layerShell: OpaquePointer?
    private(set) var viewporter: OpaquePointer?
    private(set) var outputs: [WaylandOutput] = []
    private(set) var seats: [WaylandSeat] = []
    private var readSource: DispatchSourceRead?
    /// Called when the connection to the compositor breaks.
    public var onLost: (() -> Void)?
    /// Called on a left-button press on one of this client's surfaces, with the surface-local point.
    var onClick: ((OpaquePointer, CGPoint) -> Void)?

    public init() throws {
        guard let display = wl_display_connect(nil) else {
            throw BigArrowError.unresolvable("cannot connect to the Wayland compositor, is WAYLAND_DISPLAY set?")
        }
        self.display = display
        registry = wl_display_get_registry(display)
        wl_registry_add_listener(registry, Self.registryListener, Unmanaged.passUnretained(self).toOpaque())
        // The first round trip announces the globals, the second the outputs' names.
        wl_display_roundtrip(display)
        wl_display_roundtrip(display)
        guard compositor != nil, shm != nil else {
            throw BigArrowError.unresolvable("the Wayland compositor offers no wl_compositor or wl_shm")
        }
        guard layerShell != nil else {
            throw BigArrowError.unresolvable(
                "the Wayland compositor has no wlr-layer-shell (Hyprland, Sway and KDE have it, GNOME does not)"
            )
        }
    }

    public func output(named name: String?) -> OpaquePointer? {
        outputs.first { $0.name == name }?.proxy
    }

    /// Reads and dispatches events whenever the compositor sends some, for the life of the process.
    public func pump() {
        let source = DispatchSource.makeReadSource(fileDescriptor: wl_display_get_fd(display), queue: .main)
        source.setEventHandler {
            MainActor.assumeIsolated {
                if wl_display_dispatch(self.display) < 0 { self.onLost?() }
            }
        }
        source.resume()
        readSource = source
        wl_display_dispatch_pending(display)
        flush()
    }

    func flush() {
        wl_display_flush(display)
    }

    func announce(_ name: UInt32, interface: String, version: UInt32) {
        switch interface {
        case "wl_compositor": compositor = bind(name, CWAYLAND_COMPOSITOR, version: min(version, 4))
        case "wl_shm": shm = bind(name, CWAYLAND_SHM, version: 1)
        case "zwlr_layer_shell_v1": layerShell = bind(name, CWAYLAND_LAYER_SHELL, version: min(version, 4))
        case "wp_viewporter": viewporter = bind(name, CWAYLAND_VIEWPORTER, version: 1)
        case "wl_seat":
            guard let proxy = bind(name, CWAYLAND_SEAT, version: min(version, 5)) else { return }
            seats.append(WaylandSeat(proxy: proxy, client: self))
        case "wl_output":
            // Version 4 adds the connector name.
            guard version >= 4, let proxy = bind(name, CWAYLAND_OUTPUT, version: 4) else { return }
            outputs.append(WaylandOutput(proxy: proxy))
        default: break
        }
    }

    func bind(_ name: UInt32, _ global: cwayland_global, version: UInt32) -> OpaquePointer? {
        wl_registry_bind(registry, name, cwayland_interface(global), version).map(OpaquePointer.init)
    }

    nonisolated(unsafe) static let registryListener: UnsafeMutablePointer<wl_registry_listener> = {
        let listener = UnsafeMutablePointer<wl_registry_listener>.allocate(capacity: 1)
        listener.initialize(to: wl_registry_listener(
            global: { data, _, name, interface, version in
                guard let data, let interface else { return }
                let client = Unmanaged<WaylandClient>.fromOpaque(data).takeUnretainedValue()
                let text = String(cString: interface)
                MainActor.assumeIsolated { client.announce(name, interface: text, version: version) }
            },
            global_remove: { _, _, _ in }
        ))
        return listener
    }()
}

/// One wl_output and the connector name it announced.
@MainActor
public final class WaylandOutput {
    let proxy: OpaquePointer
    private(set) var name: String?

    init(proxy: OpaquePointer) {
        self.proxy = proxy
        wl_output_add_listener(proxy, Self.listener, Unmanaged.passUnretained(self).toOpaque())
    }

    func named(_ name: String) {
        self.name = name
    }

    /// libwayland calls every member, so the events bigarrow ignores get empty handlers.
    nonisolated(unsafe) static let listener: UnsafeMutablePointer<wl_output_listener> = {
        let listener = UnsafeMutablePointer<wl_output_listener>.allocate(capacity: 1)
        listener.initialize(to: wl_output_listener(
            geometry: { _, _, _, _, _, _, _, _, _, _ in },
            mode: { _, _, _, _, _, _ in },
            done: { _, _ in },
            scale: { _, _, _ in },
            name: { data, _, name in
                guard let data, let name else { return }
                let output = Unmanaged<WaylandOutput>.fromOpaque(data).takeUnretainedValue()
                let text = String(cString: name)
                MainActor.assumeIsolated { output.named(text) }
            },
            description: { _, _, _ in }
        ))
        return listener
    }()
}
