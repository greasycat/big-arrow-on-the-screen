import BigArrowCore
import Foundation
import Testing

/// `hyprland-monitors-0.56.2.json` was recorded with Hyprland 0.56.2 on two stacked 2560x1440
/// monitors under a 28-point bar, trimmed to the fields that matter (no make, model or serial).
@Suite("Hyprland adapter")
struct HyprlandAdapterTests {
    @Test("Stacked monitors keep their layout position; the bar is outside the visible frame")
    func recorded() throws {
        let screens = try HyprlandAdapter.screens(Fixture.data("hyprland-monitors-0.56.2.json"))
        #expect(screens.displays.map(\.frame) == [
            CGRect(x: 0, y: 0, width: 2560, height: 1440), CGRect(x: 0, y: 1440, width: 2560, height: 1440)
        ])
        #expect(screens.displays[1].visibleFrame == CGRect(x: 0, y: 1468, width: 2560, height: 1412))
        #expect(try screens.display(containing: CGPoint(x: 100, y: 2000)).index == 1)
    }

    @Test("Monitor ids map to the connector names their Wayland outputs announce")
    func names() throws {
        #expect(try HyprlandAdapter.names(Fixture.data("hyprland-monitors-0.56.2.json")) == [1: "DP-4", 2: "DP-5"])
    }

    @Test("The logical size is the mode over the scale, swapped when rotated a quarter turn")
    func scaledAndRotated() throws {
        let json = """
        [{"id": 0, "width": 3840, "height": 2160, "x": -1440, "y": 0, "scale": 1.5, "transform": 1,
          "reserved": [0, 0, 0, 0], "disabled": false},
         {"id": 3, "width": 1920, "height": 1080, "x": 0, "y": 0, "scale": 1, "transform": 0,
          "reserved": [0, 0, 0, 0], "disabled": true}]
        """
        let screens = try HyprlandAdapter.screens(Data(json.utf8))
        #expect(screens.displays.count == 1)
        #expect(screens.displays[0].frame == CGRect(x: -1440, y: 0, width: 1440, height: 2560))
        #expect(screens.displays[0].scale == 1.5)
    }

    @Test("Output that is not a monitor list is unresolvable (exit 3)")
    func garbage() {
        #expect {
            try HyprlandAdapter.screens(Data("ok".utf8))
        } throws: { error in
            (error as? BigArrowError)?.code == .targetUnresolvable
        }
    }
}
