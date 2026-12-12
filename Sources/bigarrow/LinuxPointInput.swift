#if os(Linux)
import BigArrowCairo
import BigArrowCore
import BigArrowHyprland
import BigArrowWayland
import Foundation

/// Clicks on the arrow and the target's app, as on macOS: a click on the sign or the shaft ends
/// the arrow, a click on a copy chip copies its value, and while another app's window covers the
/// target the arrow hides.
extension PointSession {
    static let copiedFeedback: TimeInterval = 1.5
    static let homeInterval: TimeInterval = 0.25
    static let clickZone: CGFloat = 80

    /// Without a Lua config: exit 4, unless an explicit --duration lets the timer end it instead.
    func watchClicks() throws {
        guard config.click != .off else { return }
        do {
            clickWatch = try HyprlandClickWatch(directory: registry.directory) { [weak self] point in
                self?.clicked(at: point)
            }
        } catch let error as BigArrowError where config.durationExplicit {
            Output.printError("bigarrow: \(error.message) Falling back to --duration \(Output.number(config.duration)) s.")
        }
    }

    func clicked(at point: CGPoint) {
        guard config.click == .anywhere || clickZone.contains(point) else { return }
        finish(.clicked)
    }

    /// The target rect, or a square around a point target, in global top-left points.
    var clickZone: CGRect {
        let shape = planned.resolved.shape
        if let rect = shape.rect { return rect.insetBy(dx: -8, dy: -8) }
        let half = Self.clickZone / 2
        return CGRect(x: shape.anchor.x - half, y: shape.anchor.y - half, width: Self.clickZone, height: Self.clickZone)
    }

    func acceptClicks(on overlay: LayerOverlay) {
        let area = ClickArea(layout: planned.layout, sign: planned.sign)
        overlay.onClick = { [weak self] point in
            guard let self else { return }
            if let chip = area.chip(at: point) { self.copy(chip) } else { self.finish(.closed) }
        }
        overlay.setClickable(area.rectangles)
    }

    /// Puts the value on the clipboard with `wl-copy`, which keeps serving it after the arrow ends,
    /// and shows the chip's check for a moment.
    func copy(_ chip: Int) {
        let value = planned.sign.chips[chip].value
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["wl-copy"]
        let input = Pipe()
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            input.fileHandleForWriting.write(Data(value.utf8))
            try input.fileHandleForWriting.close()
        } catch {
            Output.printError("bigarrow: copying needs wl-copy (wl-clipboard): \(error.localizedDescription)")
            return
        }
        copies += 1
        scene.copied = chip
        overlay?.show(scene)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.copiedFeedback) {
            MainActor.assumeIsolated {
                guard self.scene.copied == chip else { return }
                self.scene.copied = nil
                self.overlay?.show(self.scene)
            }
        }
    }

    /// Hides the arrow while a window of another app covers the target, and shows it again once
    /// the target is visible. Needs no permission.
    func bindHome(_ app: String) {
        let anchor = planned.resolved.shape.anchor
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + Self.homeInterval, repeating: Self.homeInterval)
        timer.setEventHandler {
            MainActor.assumeIsolated {
                guard let desktop = try? Hyprland.desktop() else { return }
                let pids = Set(WindowMatcher.apps(matching: app, in: desktop.apps).map(\.pid))
                self.overlay?.setHidden(WindowMatcher.isCovered(anchor, owners: pids, windows: desktop.windows))
            }
        }
        timer.resume()
        sources.append(timer)
    }
}
#endif
