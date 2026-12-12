import BigArrowCore
import Foundation

/// `--window "App[:title]"` and `--app` on Hyprland, with the matcher macOS uses: the app by its
/// class, then its windows a human can see, front to back. Titles need no permission here.
public enum HyprlandWindows {
    public static func resolve(_ query: WindowQuery, anchor: WindowAnchor, screens: ScreenSpace) throws -> ResolvedTarget {
        let desktop = try Hyprland.desktop()
        let apps = try matchedApps(query.app, in: desktop)
        let found = WindowMatcher.windows(of: apps.map(\.pid), in: desktop.windows, title: query.title, displays: screens.displays)
        let appName = apps[0].name ?? query.app
        guard let window = found.first else {
            let what = query.title.map { "no window titled '*\($0)*'" } ?? "no visible window"
            throw BigArrowError.unresolvable("\(appName) has \(what) on screen")
        }
        var detail = ["app": appName, "anchor": anchor.rawValue, "windowCount": String(found.count)]
        detail["title"] = window.title
        let point = anchor.point(in: WindowMatcher.visiblePart(of: window, on: screens.displays))
        return ResolvedTarget(shape: .point(point), source: "window", detail: detail)
    }

    /// The app's running processes; an unknown app lists the apps that have windows.
    public static func matchedApps(_ name: String, in desktop: HyprlandDesktop) throws -> [RunningAppInfo] {
        let apps = WindowMatcher.apps(matching: name, in: desktop.apps)
        guard !apps.isEmpty else {
            let names = Set(desktop.all.map(\.appClass)).sorted().joined(separator: ", ")
            throw BigArrowError.unresolvable("no running app matches '\(name)'; apps with windows: \(names)")
        }
        return apps
    }

    /// The window of `app` (whose title contains `title`, if given) focused most recently, on any
    /// workspace, focused and given time to come up.
    @discardableResult
    public static func raise(app: String, title: String?) throws -> HyprlandClient {
        let desktop = try Hyprland.desktop()
        let pids = Set(try matchedApps(app, in: desktop).map(\.pid))
        let candidates = desktop.all.filter { client in
            pids.contains(client.pid) && (title.map { client.title.lowercased().contains($0.lowercased()) } ?? true)
        }
        guard let window = candidates.min(by: { $0.focusOrder < $1.focusOrder }) else {
            let what = title.map { "no window titled '*\($0)*'" } ?? "no window"
            throw BigArrowError.unresolvable("\(app) has \(what)")
        }
        try Hyprland.focus(window)
        try waitUntilVisible(window)
        return window
    }

    static let settleTimeout: TimeInterval = 1.5
    static let pollStep: useconds_t = 50_000

    static func waitUntilVisible(_ window: HyprlandClient) throws {
        let deadline = Date().addingTimeInterval(settleTimeout)
        while Date() < deadline {
            if try Hyprland.desktop().visible.contains(where: { $0.address == window.address }) { return }
            usleep(pollStep)
        }
        throw BigArrowError.unresolvable("\(window.appClass) did not come to the front within \(settleTimeout) s")
    }
}
