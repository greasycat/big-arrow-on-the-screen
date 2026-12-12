#if os(macOS)
import AppKit
import BigArrowCore
import BigArrowOverlay
import BigArrowTargeting
import Foundation

/// A planned arrow: the layout plus the rendered sign for one resolved target.
struct PlannedArrow {
    let resolved: ResolvedTarget
    let layout: OverlayLayout
    let sign: SignImage

    /// The result for this arrow, with every copy chip in global top-left points.
    func result(pid: Int32) -> PointResult {
        var result = PointResult(pid: pid, resolved: resolved, layout: layout)
        let sign = layout.signRect.offsetBy(dx: layout.display.frame.minX, dy: layout.display.frame.minY)
        let chips: [[Double]] = self.sign.copyButtons.map { button in
            let chip = button.rect
            return [Double(sign.minX + chip.minX), Double(sign.maxY - chip.maxY), Double(chip.width), Double(chip.height)]
        }
        result.copyButtons = chips.isEmpty ? nil : chips
        return result
    }
}

/// Resolves the target, then either prints the plan, detaches, or runs the overlay.
@MainActor
struct PointRunner {
    let config: PointConfig

    func run() throws {
        OverlayApplication.prepare()
        // A dry run or a PNG render changes nothing on screen, so it never raises an app.
        if config.raise, !config.dryRun, config.png == nil, let home = config.home {
            _ = try AppRaiser.raise(app: home.app, windowTitle: home.title, screens: ScreenReader.current())
        }
        let screens = ScreenReader.current()
        let planned = try plan(config.target.resolve(screens: screens), screens: screens)
        if let png = config.png {
            var result = planned.result(pid: getpid())
            let file = URL(fileURLWithPath: png)
            result.image = try PNGExporter.write(planned.layout, sign: planned.sign, appearance: config.appearance, to: file)
            Output.print(config.json ? JSONOutput.encode(result) : "bigarrow: wrote \(png)")
            exit(0)
        }
        if config.dryRun {
            var result = planned.result(pid: getpid())
            result.dryRun = true
            report(result)
            exit(0)
        }
        if config.detach {
            let child = try Detacher(config: config).spawn()
            var result = planned.result(pid: child.pid)
            result.detached = true
            result.moveSign(to: child.signFrame)
            result.direction = child.direction
            report(result)
            exit(0)
        }
        try PointSession(config: config, planner: self, initial: planned).start()
        OverlayApplication.runWithoutActivating()
    }

    func plan(_ resolved: ResolvedTarget, screens: ScreenSpace) throws -> PlannedArrow {
        let display = try screens.display(containing: resolved.shape.anchor)
        let sign = SignRenderer.render(text: config.sign, appearance: config.appearance, display: display)
        let request = OverlayLayout.Request(
            target: resolved.shape, display: display, signSize: sign.size,
            style: config.style, size: config.size, forced: config.forced, corners: config.corners, shape: config.shape,
            others: Self.otherSigns(on: display)
        )
        return PlannedArrow(resolved: resolved, layout: OverlayLayout.plan(request), sign: sign)
    }
}
#endif
