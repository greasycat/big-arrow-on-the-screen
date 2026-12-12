import Foundation

/// Reads displays out of `hyprctl -j monitors`. Hyprland reports each monitor's position in the
/// global layout in logical points with a top-left origin, which is exactly this tool's input
/// space, and its size in pixels of the current mode, so the logical size is the mode divided by
/// the scale (swapped for a monitor rotated by 90 or 270 degrees).
public enum HyprlandAdapter {
    struct Monitor: Decodable {
        let id: Int
        let width: Double
        let height: Double
        let x: Double
        let y: Double
        let scale: Double
        let transform: Int
        /// Space taken by bars, in logical points: left, top, right, bottom.
        let reserved: [Double]
        let disabled: Bool?
    }

    /// Every enabled monitor, in Hyprland's order, numbered from 0.
    public static func screens(_ json: Data) throws -> ScreenSpace {
        let monitors: [Monitor]
        do {
            monitors = try JSONDecoder().decode([Monitor].self, from: json)
        } catch {
            throw BigArrowError.unresolvable("cannot read 'hyprctl -j monitors': \(error)")
        }
        let displays = monitors.filter { $0.disabled != true }.enumerated().map { index, monitor in
            display(monitor, index: index)
        }
        return ScreenSpace(displays: displays)
    }

    static func display(_ monitor: Monitor, index: Int) -> Display {
        let scale = monitor.scale > 0 ? monitor.scale : 1
        let rotated = monitor.transform % 2 == 1
        let (width, height) = rotated ? (monitor.height, monitor.width) : (monitor.width, monitor.height)
        let frame = CGRect(x: monitor.x, y: monitor.y, width: (width / scale).rounded(), height: (height / scale).rounded())
        let edges = monitor.reserved.count == 4 ? monitor.reserved : [0, 0, 0, 0]
        let visible = CGRect(
            x: frame.minX + edges[0], y: frame.minY + edges[1],
            width: frame.width - edges[0] - edges[2], height: frame.height - edges[1] - edges[3]
        )
        return Display(index: index, id: UInt32(clamping: monitor.id), frame: frame, visibleFrame: visible, scale: CGFloat(scale))
    }
}

extension HyprlandAdapter {
    struct Point: Decodable {
        let x: Double
        let y: Double
    }

    /// The pointer from `hyprctl -j cursorpos`, in global top-left points.
    public static func cursor(_ json: Data) throws -> CGPoint {
        guard let point = try? JSONDecoder().decode(Point.self, from: json) else {
            throw BigArrowError.unresolvable("cannot read 'hyprctl -j cursorpos'")
        }
        return CGPoint(x: point.x, y: point.y)
    }
}

extension HyprlandAdapter {
    struct NamedMonitor: Decodable {
        let id: Int
        let name: String
    }

    /// Each monitor's connector name (e.g. `DP-4`) by its id, the name its Wayland output announces.
    public static func names(_ json: Data) throws -> [UInt32: String] {
        guard let monitors = try? JSONDecoder().decode([NamedMonitor].self, from: json) else {
            throw BigArrowError.unresolvable("cannot read 'hyprctl -j monitors'")
        }
        return Dictionary(monitors.map { (UInt32(clamping: $0.id), $0.name) }) { first, _ in first }
    }
}
