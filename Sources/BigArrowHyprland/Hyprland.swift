import BigArrowCore
import Foundation

/// Reads the live displays, windows and pointer from Hyprland, and focuses windows, through
/// `hyprctl`, which talks to the compositor over its IPC socket. Needs no permission.
public enum Hyprland {
    public static func screens() throws -> ScreenSpace {
        try HyprlandAdapter.screens(json("monitors"))
    }

    /// The Wayland output name of a display from `screens()`.
    public static func outputName(of display: Display) throws -> String? {
        try HyprlandAdapter.names(json("monitors"))[display.id]
    }

    public static func cursor() throws -> CGPoint {
        try HyprlandAdapter.cursor(json("cursorpos"))
    }

    public static func desktop() throws -> HyprlandDesktop {
        try HyprlandAdapter.desktop(clients: json("clients"), monitors: json("monitors"))
    }

    /// Focuses a window: Hyprland switches to its workspace and raises it if it floats. A
    /// hyprlang config takes the classic dispatcher, a Lua config (Hyprland 0.55 and newer) a Lua
    /// call; only the reply "ok" counts, since a window that is gone still exits 0.
    public static func focus(_ client: HyprlandClient) throws {
        let forms = [
            ["dispatch", "focuswindow", "address:\(client.address)"],
            ["dispatch", "hl.dsp.focus({ window = \"address:\(client.address)\" })"]
        ]
        var replies: [String] = []
        for form in forms {
            let reply = try reply(form)
            if reply == "ok" { return }
            replies.append(reply)
        }
        throw BigArrowError.unresolvable("Hyprland did not focus the window: \(replies.joined(separator: " / "))")
    }

    /// Runs Lua in the compositor (Lua configs only); anything but the reply "ok" is an error.
    public static func eval(_ code: String) throws {
        let reply = try reply(["eval", code])
        guard reply == "ok" else { throw BigArrowError.unresolvable("Hyprland refused the Lua: \(reply)") }
    }

    static func json(_ request: String) throws -> Data {
        try run(["-j", request])
    }

    /// The first line hyprctl prints, whatever its exit status.
    static func reply(_ arguments: [String]) throws -> String {
        let text = String(bytes: try execute(arguments).output, encoding: .utf8) ?? ""
        return text.split(separator: "\n").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
    }

    static func run(_ arguments: [String]) throws -> Data {
        let (status, output) = try execute(arguments)
        guard status == 0 else {
            throw BigArrowError.unresolvable("'hyprctl \(arguments.joined(separator: " "))' failed with exit \(status)")
        }
        return output
    }

    static func execute(_ arguments: [String]) throws -> (status: Int32, output: Data) {
        guard ProcessInfo.processInfo.environment["HYPRLAND_INSTANCE_SIGNATURE"] != nil else {
            throw BigArrowError.unresolvable("bigarrow on Linux needs Hyprland, and HYPRLAND_INSTANCE_SIGNATURE is not set")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["hyprctl"] + arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw BigArrowError.unresolvable("cannot run hyprctl: \(error.localizedDescription)")
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, data)
    }
}
