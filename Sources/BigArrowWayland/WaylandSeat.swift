import BigArrowCore
import CWayland
import Foundation

/// One seat: its pointer, once the seat says it has one.
@MainActor
final class WaylandSeat {
    let proxy: OpaquePointer
    private weak var client: WaylandClient?
    private var pointer: WaylandPointer?

    init(proxy: OpaquePointer, client: WaylandClient) {
        self.proxy = proxy
        self.client = client
        wl_seat_add_listener(proxy, Self.listener, Unmanaged.passUnretained(self).toOpaque())
    }

    func capabilities(_ capabilities: UInt32) {
        guard pointer == nil, capabilities & WL_SEAT_CAPABILITY_POINTER.rawValue != 0,
              let client, let proxy = wl_seat_get_pointer(proxy) else { return }
        pointer = WaylandPointer(proxy: proxy, client: client)
    }

    nonisolated(unsafe) static let listener: UnsafeMutablePointer<wl_seat_listener> = {
        let listener = UnsafeMutablePointer<wl_seat_listener>.allocate(capacity: 1)
        listener.initialize(to: wl_seat_listener(
            capabilities: { data, _, capabilities in
                guard let data else { return }
                let seat = Unmanaged<WaylandSeat>.fromOpaque(data).takeUnretainedValue()
                MainActor.assumeIsolated { seat.capabilities(capabilities) }
            },
            name: { _, _, _ in }
        ))
        return listener
    }()
}

/// The pointer, tracked only over this client's surfaces: where it is, and its left clicks.
@MainActor
final class WaylandPointer {
    let proxy: OpaquePointer
    private weak var client: WaylandClient?
    private var surface: OpaquePointer?
    private var position = CGPoint.zero

    /// BTN_LEFT from linux/input-event-codes.h.
    static let leftButton: UInt32 = 0x110

    init(proxy: OpaquePointer, client: WaylandClient) {
        self.proxy = proxy
        self.client = client
        wl_pointer_add_listener(proxy, Self.listener, Unmanaged.passUnretained(self).toOpaque())
    }

    func moved(to surface: OpaquePointer?, x: wl_fixed_t, y: wl_fixed_t) {
        if let surface { self.surface = surface }
        position = CGPoint(x: wl_fixed_to_double(x), y: wl_fixed_to_double(y))
    }

    func left() {
        surface = nil
    }

    func pressed(_ button: UInt32, state: UInt32) {
        guard button == Self.leftButton, state == WL_POINTER_BUTTON_STATE_PRESSED.rawValue, let surface else { return }
        client?.onClick?(surface, position)
    }

    nonisolated static func pointer(_ data: UnsafeMutableRawPointer?) -> WaylandPointer? {
        data.map { Unmanaged<WaylandPointer>.fromOpaque($0).takeUnretainedValue() }
    }

    /// libwayland calls every member, so the events bigarrow ignores get empty handlers.
    nonisolated(unsafe) static let listener: UnsafeMutablePointer<wl_pointer_listener> = {
        let listener = UnsafeMutablePointer<wl_pointer_listener>.allocate(capacity: 1)
        listener.initialize(to: wl_pointer_listener(
            enter: { data, _, _, surface, x, y in
                // The surface crosses into the main actor as its address: OpaquePointer is not Sendable.
                guard let pointer = WaylandPointer.pointer(data) else { return }
                let address = UInt(bitPattern: surface)
                MainActor.assumeIsolated { pointer.moved(to: OpaquePointer(bitPattern: address), x: x, y: y) }
            },
            leave: { data, _, _, _ in
                guard let pointer = WaylandPointer.pointer(data) else { return }
                MainActor.assumeIsolated { pointer.left() }
            },
            motion: { data, _, _, x, y in
                guard let pointer = WaylandPointer.pointer(data) else { return }
                MainActor.assumeIsolated { pointer.moved(to: nil, x: x, y: y) }
            },
            button: { data, _, _, _, button, state in
                guard let pointer = WaylandPointer.pointer(data) else { return }
                MainActor.assumeIsolated { pointer.pressed(button, state: state) }
            },
            axis: { _, _, _, _, _ in },
            frame: { _, _ in },
            axis_source: { _, _, _ in },
            axis_stop: { _, _, _, _ in },
            axis_discrete: { _, _, _, _ in },
            axis_value120: { _, _, _, _ in },
            axis_relative_direction: { _, _, _, _ in },
            warp: { _, _, _, _ in }
        ))
        return listener
    }()
}
