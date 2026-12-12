#if os(Linux)
import BigArrowCairo
import BigArrowCore
import BigArrowHyprland
import BigArrowWayland
import Foundation

/// One arrow on screen, from show to dismissal, on a wlr-layer-shell overlay. It ends by itself
/// like on macOS: time limit, `stop` (a signal), the owner's exit, or its output going away. The
/// process exits when it ends.
@MainActor
final class PointSession {
    let config: PointConfig
    let planner: PointRunner
    let planned: PlannedArrow
    let registry = PidRegistry()
    let startedAt = Date()
    let owner = ArrowOwner.current
    var client: WaylandClient?
    var overlay: LayerOverlay?
    var speech: Process?
    var clickWatch: HyprlandClickWatch?
    var sources: [DispatchSourceProtocol] = []
    var finished = false
    lazy var scene = CairoScene(layout: planned.layout, sign: planned.sign, appearance: config.appearance)
    /// Clicks on copy chips, reported when the arrow ends.
    var copies = 0

    static let signals = [SIGTERM, SIGINT, SIGHUP]
    /// libdispatch has no process-exit source on Linux, so the owner is checked this often.
    static let ownerPoll: TimeInterval = 0.25

    init(config: PointConfig, planner: PointRunner, initial: PlannedArrow) {
        self.config = config
        self.planner = planner
        self.planned = initial
    }

    func start() throws {
        try watchClicks()
        let display = planned.layout.display
        let client = try WaylandClient()
        let overlay = try LayerOverlay(client: client, outputName: try Hyprland.outputName(of: display), scale: display.scale)
        client.onLost = { [weak self] in self?.finish(.displayGone) }
        overlay.onClosed = { [weak self] in self?.finish(.displayGone) }
        overlay.onShown = { [weak self] in self?.announce() }
        overlay.onFailed = { [config] error in Output.fail(.unresolvable("cannot draw the arrow: \(error)"), json: config.json) }
        (self.client, self.overlay) = (client, overlay)
        overlay.show(scene)
        acceptClicks(on: overlay)
        client.pump()
        installSignalHandlers()
        if config.duration > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + config.duration) {
                MainActor.assumeIsolated { self.finish(.timeout) }
            }
        }
        watchOwner()
        if let home = config.home { bindHome(home.app) }
        if config.say { speak() }
    }

    /// The pid file is the "arrow is on screen" signal for `--detach`, written once the first frame is committed.
    func announce() {
        let display = planned.layout.display
        var record = ArrowRecord(
            pid: getpid(), text: config.text, target: planned.resolved.shape.anchor, display: display.index + 1,
            sign: (planned.layout.signRect.offsetBy(dx: display.frame.minX, dy: display.frame.minY), planned.layout.direction.rawValue),
            startedAt: startedAt
        )
        record.owner = owner.pid == nil && owner.session == nil ? nil : owner
        do {
            try registry.write(record)
        } catch {
            Output.fail(.badInput("cannot write the pid file: \(error.localizedDescription)"), json: config.json)
        }
    }

    /// An owner that is already gone ends the arrow at the first check.
    func watchOwner() {
        guard let pid = owner.pid else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: Self.ownerPoll)
        timer.setEventHandler {
            MainActor.assumeIsolated {
                if !PidRegistry.isProcessAlive(pid) { self.finish(.ownerGone) }
            }
        }
        timer.resume()
        sources.append(timer)
    }

    func installSignalHandlers() {
        for number in Self.signals {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { self.finish(.signal) } }
            source.resume()
            sources.append(source)
        }
    }

    /// Speech Dispatcher's `spd-say`, waiting so the speech stops when the arrow ends.
    func speak() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["spd-say", "--wait"] + (config.voice.map { ["--synthesis-voice", $0] } ?? []) + [config.text]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { finished in
            guard finished.terminationStatus == 127 else { return }
            Output.printError("bigarrow: --say needs spd-say (Speech Dispatcher), which is not installed")
        }
        do {
            try process.run()
            speech = process
        } catch {
            Output.printError("bigarrow: could not run spd-say: \(error.localizedDescription)")
        }
    }

    func finish(_ reason: DismissReason) {
        guard !finished else { return }
        finished = true
        if speech?.isRunning == true { speech?.terminate() }
        clickWatch?.stop()
        sources.forEach { $0.cancel() }
        overlay?.dismiss()
        registry.remove(pid: getpid())
        var result = planned.result(pid: getpid())
        result.dismissedAfter = (Date().timeIntervalSince(startedAt) * 100).rounded() / 100
        result.dismissedReason = reason
        result.copied = copies > 0 ? copies : nil
        planner.report(result)
        exit(0)
    }
}
#endif
