import Foundation

/// One Hyprland client (a window) from `hyprctl -j clients`, in global top-left points.
public struct HyprlandClient: Equatable, Sendable {
    /// Hyprland's handle for `dispatch focuswindow address:...`.
    public let address: String
    public let pid: Int32
    /// The app id (Wayland) or WM class (XWayland), e.g. `firefox` or `com.mitchellh.ghostty`.
    public let appClass: String
    public let initialClass: String
    public let title: String
    public let bounds: CGRect
    public let workspace: Int
    /// 0 for the most recently focused window.
    public let focusOrder: Int
    let floating: Bool
    let fullscreen: Bool
}

/// The windows of a Hyprland session as the shared window matcher sees them: every client, and
/// the ones a human can see now (on a monitor's active or special workspace), front to back.
public struct HyprlandDesktop: Sendable {
    public let all: [HyprlandClient]
    public let visible: [HyprlandClient]

    /// One app per process: its class as the name and its initial class as the id, so
    /// `--window firefox` matches the way `--window Safari` does on macOS.
    public var apps: [RunningAppInfo] {
        var seen = Set<Int32>()
        return all.compactMap { client in
            guard seen.insert(client.pid).inserted else { return nil }
            return RunningAppInfo(pid: client.pid, name: client.appClass, bundleID: client.initialClass)
        }
    }

    /// The visible windows, front to back, for `WindowMatcher`.
    public var windows: [WindowInfo] {
        visible.map { WindowInfo(ownerPID: $0.pid, layer: 0, bounds: $0.bounds, alpha: 1, title: $0.title) }
    }

    /// The focused window's process: the "active app" of macOS.
    public var focusedPID: Int32? {
        all.min { $0.focusOrder < $1.focusOrder }?.pid
    }
}

/// A workspace as `hyprctl` nests it: only its id matters here.
struct HyprlandWorkspaceID: Decodable {
    let id: Int
}

extension HyprlandAdapter {
    struct Client: Decodable {
        let address: String
        let mapped: Bool
        let hidden: Bool
        let at: [Double]
        let size: [Double]
        let workspace: HyprlandWorkspaceID
        let floating: Bool
        let fullscreen: Int
        let pid: Int32
        let `class`: String
        let initialClass: String
        let title: String
        let focusHistoryID: Int
    }

    struct WorkspaceMonitor: Decodable {
        let activeWorkspace: HyprlandWorkspaceID
        let specialWorkspace: HyprlandWorkspaceID?
        let disabled: Bool?
    }

    /// `hyprctl -j clients` and `hyprctl -j monitors` together. Front to back means: the special
    /// workspace over the regular one, fullscreen over floating over tiled, then by recent focus.
    public static func desktop(clients: Data, monitors: Data) throws -> HyprlandDesktop {
        let decoder = JSONDecoder()
        guard let raw = try? decoder.decode([Client].self, from: clients),
              let screens = try? decoder.decode([WorkspaceMonitor].self, from: monitors) else {
            throw BigArrowError.unresolvable("cannot read 'hyprctl -j clients' and 'hyprctl -j monitors'")
        }
        let enabled = screens.filter { $0.disabled != true }
        let special = Set(enabled.compactMap { $0.specialWorkspace?.id }.filter { $0 != 0 })
        let shown = Set(enabled.map(\.activeWorkspace.id)).union(special)
        let all = raw.filter { $0.mapped && $0.at.count == 2 && $0.size.count == 2 }.map(client)
        let visible = all.filter { client in
            shown.contains(client.workspace) && raw.first { $0.address == client.address }?.hidden == false
        }
        let rank = { (client: HyprlandClient) in
            [special.contains(client.workspace) ? 0 : 1, client.fullscreen ? 0 : 1, client.floating ? 0 : 1, client.focusOrder]
        }
        return HyprlandDesktop(all: all, visible: visible.sorted { rank($0).lexicographicallyPrecedes(rank($1)) })
    }

    static func client(_ raw: Client) -> HyprlandClient {
        HyprlandClient(
            address: raw.address, pid: raw.pid, appClass: raw.class, initialClass: raw.initialClass, title: raw.title,
            bounds: CGRect(x: raw.at[0], y: raw.at[1], width: raw.size[0], height: raw.size[1]),
            workspace: raw.workspace.id, focusOrder: raw.focusHistoryID, floating: raw.floating, fullscreen: raw.fullscreen > 0
        )
    }
}
