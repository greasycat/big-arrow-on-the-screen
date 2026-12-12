import BigArrowCore
import Foundation
import Testing

/// `hyprland-desktop-*.json` follow the fields Hyprland 0.56.2 prints, with made-up windows (no
/// real titles): Firefox on DP-4's workspace 6; on DP-5 a tiled kitty and a floating Calculator
/// on workspace 2, a second kitty on the shown special workspace, VS Code on the hidden
/// workspace 3, and a hidden pavucontrol.
@Suite("Hyprland desktop")
struct HyprlandDesktopTests {
    static func desktop() throws -> HyprlandDesktop {
        try HyprlandAdapter.desktop(
            clients: Fixture.data("hyprland-desktop-clients.json"), monitors: Fixture.data("hyprland-desktop-monitors.json")
        )
    }

    @Test("Only windows on a shown workspace count, special over floating over tiled, then by focus")
    func visibleOrder() throws {
        #expect(try Self.desktop().visible.map(\.address) == ["0x5e", "0x3c", "0x1a", "0x2b"])
    }

    @Test("Windows on hidden workspaces stay known, for raising")
    func everyClient() throws {
        #expect(try Self.desktop().all.contains { $0.appClass == "com.microsoft.VSCode" })
    }

    @Test("Apps match by class like macOS apps by name, one per process")
    func apps() throws {
        let desktop = try Self.desktop()
        #expect(WindowMatcher.apps(matching: "Kitty", in: desktop.apps).map(\.pid) == [200, 201])
        #expect(WindowMatcher.apps(matching: "calc", in: desktop.apps).map(\.name) == ["org.gnome.Calculator"])
        #expect(desktop.focusedPID == 100)
    }

    @Test("A floating window over the target covers it; the target's own window does not")
    func covered() throws {
        let windows = try Self.desktop().windows
        // Inside the Calculator, below the special workspace's kitty, which covers everything it overlaps.
        let onCalculator = CGPoint(x: 1000, y: 2250)
        #expect(WindowMatcher.isCovered(onCalculator, owners: [200], windows: windows))
        #expect(!WindowMatcher.isCovered(onCalculator, owners: [300], windows: windows))
    }

    @Test("Titles match without any permission")
    func titles() throws {
        let desktop = try Self.desktop()
        let screens = try HyprlandAdapter.screens(Fixture.data("hyprland-desktop-monitors.json"))
        let found = WindowMatcher.windows(of: [100], in: desktop.windows, title: "example", displays: screens.displays)
        #expect(found.map(\.title) == ["Example Domain — Mozilla Firefox"])
    }
}
