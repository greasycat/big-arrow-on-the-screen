#if os(Linux)
import BigArrowCairo
import BigArrowCore
import BigArrowHyprland
import Foundation

/// A planned arrow: the layout plus the laid-out sign for one resolved target.
struct PlannedArrow {
    let resolved: ResolvedTarget
    let layout: OverlayLayout
    let sign: CairoSign

    /// The result for this arrow, with every copy chip in global top-left points.
    func result(pid: Int32) -> PointResult {
        var result = PointResult(pid: pid, resolved: resolved, layout: layout)
        let sign = layout.signRect.offsetBy(dx: layout.display.frame.minX, dy: layout.display.frame.minY)
        let chips: [[Double]] = self.sign.chips.map { chip in
            [Double(sign.minX + chip.rect.minX), Double(sign.minY + chip.rect.minY), Double(chip.rect.width), Double(chip.rect.height)]
        }
        result.copyButtons = chips.isEmpty ? nil : chips
        return result
    }
}

/// Resolves the target on Hyprland's displays, then prints the plan (`--dry-run`), renders it into
/// a PNG (`--png`), detaches, or shows it on a wlr-layer-shell overlay until it ends.
@MainActor
struct PointRunner {
    let config: PointConfig

    func run() throws {
        if let missing = Self.unsupported(config) {
            throw BigArrowError.badInput("\(missing) is not supported on Linux yet")
        }
        // A dry run or a PNG render changes nothing on screen, so it never raises an app.
        if config.raise, !config.dryRun, config.png == nil, let home = config.home {
            try HyprlandWindows.raise(app: home.app, title: home.title)
        }
        let screens = try Hyprland.screens()
        let planned = try plan(config.target.resolve(screens: screens), screens: screens)
        if let png = config.png { try render(planned, to: png) }
        if config.dryRun {
            var result = planned.result(pid: getpid())
            result.dryRun = true
            report(result)
            exit(0)
        }
        if config.detach { try detach(planned) }
        try PointSession(config: config, planner: self, initial: planned).start()
        dispatchMain()
    }

    func render(_ planned: PlannedArrow, to png: String) throws -> Never {
        var result = planned.result(pid: getpid())
        let file = URL(fileURLWithPath: png)
        result.image = try CairoPNG.write(planned.layout, sign: planned.sign, appearance: config.appearance, to: file)
        Output.print(config.json ? JSONOutput.encode(result) : "bigarrow: wrote \(png)")
        exit(0)
    }

    func detach(_ planned: PlannedArrow) throws -> Never {
        let child = try Detacher(config: config).spawn()
        var result = planned.result(pid: child.pid)
        result.detached = true
        result.moveSign(to: child.signFrame)
        result.direction = child.direction
        report(result)
        exit(0)
    }

    /// The options Linux cannot honour yet, so they fail loudly instead of being ignored.
    static func unsupported(_ config: PointConfig) -> String? {
        // The compositor-bind approach crashed Hyprland 0.56.2 (a segfault in its Lua keybind
        // handles), so clicks on the target cannot be watched on Linux for now.
        if config.click != .off { return "--until-click and --until-any-click" }
        if config.follow { return "--follow" }
        return nil
    }

    func plan(_ resolved: ResolvedTarget, screens: ScreenSpace) throws -> PlannedArrow {
        let display = try screens.display(containing: resolved.shape.anchor)
        let sign = CairoSign(text: config.sign, appearance: config.appearance, display: display)
        let request = OverlayLayout.Request(
            target: resolved.shape, display: display, signSize: sign.size,
            style: config.style, size: config.size, forced: config.forced, corners: config.corners, shape: config.shape,
            others: Self.otherSigns(on: display)
        )
        return PlannedArrow(resolved: resolved, layout: OverlayLayout.plan(request), sign: sign)
    }
}
#endif
