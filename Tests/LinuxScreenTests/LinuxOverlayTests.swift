import Foundation
import Testing

/// Runs the real `bigarrow` binary SwiftPM built next to the test runner. No mocks.
enum BigArrowBinary {
    static var url: URL {
        get throws {
            let runner = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
            let url = runner.deletingLastPathComponent().appendingPathComponent("bigarrow")
            try #require(FileManager.default.isExecutableFile(atPath: url.path), "bigarrow not built at \(url.path)")
            return url
        }
    }

    /// Runs to completion and returns the exit code and stdout.
    @discardableResult
    static func run(_ arguments: [String], environment: [String: String] = [:]) throws -> (code: Int32, stdout: String) {
        try launch(try url, arguments, environment: environment)
    }

    static func launch(
        _ executable: URL, _ arguments: [String], environment: [String: String] = [:]
    ) throws -> (code: Int32, stdout: String) {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(bytes: data, encoding: .utf8) ?? "")
    }

    /// Pids of every bigarrow layer surface Hyprland shows on the overlay layer.
    static func overlayPids() throws -> [Int] {
        let output = try launch(URL(fileURLWithPath: "/usr/bin/env"), ["hyprctl", "-j", "layers"])
        let monitors = try #require(try JSONSerialization.jsonObject(with: Data(output.stdout.utf8)) as? [String: [String: Any]])
        return monitors.values.flatMap { monitor -> [Int] in
            let levels = monitor["levels"] as? [String: [[String: Any]]] ?? [:]
            return (levels["3"] ?? []).filter { $0["namespace"] as? String == "bigarrow" }.compactMap { $0["pid"] as? Int }
        }
    }
}

let onHyprland = ProcessInfo.processInfo.environment["HYPRLAND_INSTANCE_SIGNATURE"] != nil

@Suite("Linux CLI", .enabled(if: onHyprland, "needs a Hyprland session"))
struct LinuxCLITests {
    @Test("A dry run plans on Hyprland's displays and draws nothing")
    func dryRun() throws {
        let result = try BigArrowBinary.run(["point", "--at", "200,200", "--text", "Here", "--dry-run", "--json"])
        #expect(result.code == 0)
        #expect(result.stdout.contains(#""dryRun":true"#))
    }

    @Test("Targets Linux cannot find yet fail as bad input (exit 2) instead of being ignored")
    func unsupported() throws {
        #expect(try BigArrowBinary.run(["point", "--element", "Reload", "--text", "x", "--dry-run"]).code == 2)
        #expect(try BigArrowBinary.run(["point", "--at", "200,200", "--text", "x", "--until-click"]).code == 2)
    }
}

/// Opt-in with `BIGARROW_SCREEN_TESTS=1`: these draw on the screen for a moment.
@Suite(
    "Linux overlay", .serialized,
    .enabled(if: onHyprland && ProcessInfo.processInfo.environment["BIGARROW_SCREEN_TESTS"] == "1",
             "set BIGARROW_SCREEN_TESTS=1 in a Hyprland session to draw on screen")
)
struct LinuxOverlayTests {
    @Test("start returns at once with stdout piped, its surface is on the overlay layer, and stop takes it away")
    func startAndStop() throws {
        let begin = Date()
        let started = try BigArrowBinary.run(["start", "--at", "300,300", "--text", "Screen test", "--duration", "20", "--json"])
        // A detached arrow that kept the caller's pipe would only return when its 20 s are up.
        #expect(Date().timeIntervalSince(begin) < 5)
        #expect(started.code == 0)
        let pid = try #require(try JSONSerialization.jsonObject(with: Data(started.stdout.utf8)) as? [String: Any])["pid"] as? Int
        #expect(try BigArrowBinary.overlayPids().contains(try #require(pid)))
        #expect(try BigArrowBinary.run(["stop", "--pid", String(try #require(pid))]).code == 0)
        #expect(try !BigArrowBinary.overlayPids().contains(try #require(pid)))
    }

    @Test("The arrow ends by itself when its time is up")
    func timeout() throws {
        let result = try BigArrowBinary.run(["point", "--at", "300,300", "--text", "One second", "--duration", "1", "--json"])
        #expect(result.code == 0)
        #expect(result.stdout.contains(#""dismissedReason":"timeout""#))
    }

    @Test("The arrow ends when its owner process is already gone")
    func ownerGone() throws {
        let result = try BigArrowBinary.run(
            ["point", "--at", "300,300", "--text", "No owner", "--duration", "20", "--json"],
            environment: ["BIGARROW_OWNER_PID": "999999"]
        )
        #expect(result.stdout.contains(#""dismissedReason":"ownerGone""#))
    }
}
