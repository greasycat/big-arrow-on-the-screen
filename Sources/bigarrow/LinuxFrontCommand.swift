#if os(Linux)
import ArgumentParser
import BigArrowCore
import BigArrowHyprland

struct FrontCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "front",
        abstract: "Bring an app (and optionally one of its windows) to the front before pointing.",
        discussion: """
        Examples:
          bigarrow front --app firefox
          bigarrow front --app kitty --window build      (the window whose title contains 'build')
        Hyprland switches to the window's workspace. 'point' does the same by default for --window and --app targets.
        """
    )

    struct Raised: Codable {
        let app: String
        let pid: Int32
        let frontmost: Bool
        let window: String?
    }

    @Option(help: help("App class (as 'hyprctl clients' shows it), or part of it.", "name"))
    var app: String

    @Option(help: help("Also focus the app's window whose title contains this text.", "title"))
    var window: String?

    @Flag(help: "Print JSON.")
    var json = false

    func run() throws {
        let raised = try HyprlandWindows.raise(app: app, title: window)
        if json {
            Output.json(Raised(app: raised.appClass, pid: raised.pid, frontmost: true, window: raised.title))
        } else {
            Output.print("bigarrow: \(raised.appClass) is in front, window '\(raised.title)'")
        }
    }
}
#endif
