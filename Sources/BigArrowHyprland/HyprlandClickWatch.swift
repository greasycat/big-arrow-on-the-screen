import BigArrowCore
import Foundation

/// `--until-click` on Hyprland: a non-consuming left-click bind that reports every click to a
/// file this arrow polls (see `HyprlandClickBind` for the risk controls). Needs a Lua config,
/// whose binds can be removed one by one; a classic config would only unbind by key.
@MainActor
public final class HyprlandClickWatch {
    let bind: HyprlandClickBind
    private let file: URL
    private var offset: UInt64 = 0
    private var timer: DispatchSourceTimer?
    private let onClick: (CGPoint) -> Void

    static let pollInterval: TimeInterval = 0.03

    public init(directory: URL, onClick: @escaping (CGPoint) -> Void) throws {
        guard try Hyprland.reply(["repl", "return type(hl and hl.bind)"]) == "function" else {
            throw BigArrowError.permission(
                "dismissing on a click (--until-click) needs a Hyprland Lua config (hyprland.lua, Hyprland 0.55 or newer)"
            )
        }
        let token = UUID().uuidString.filter { $0.isLetter || $0.isNumber }
        file = directory.appendingPathComponent("\(getpid())-\(token).click")
        bind = try HyprlandClickBind(pid: getpid(), token: token, file: file.path)
        self.onClick = onClick
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        Self.sweep(directory)
        guard FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw BigArrowError.unresolvable("cannot create the click file \(file.path)")
        }
        try Hyprland.eval(bind.install)
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + Self.pollInterval, repeating: Self.pollInterval)
        timer.setEventHandler { MainActor.assumeIsolated { self.poll() } }
        timer.resume()
        self.timer = timer
    }

    /// Click files of arrows whose process is gone (a crash): their binds remove themselves.
    static func sweep(_ directory: URL) {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "click" {
            let pid = file.lastPathComponent.split(separator: "-").first.flatMap { Int32($0) }
            if !(pid.map(PidRegistry.isAlive) ?? false) { try? FileManager.default.removeItem(at: file) }
        }
    }

    func poll() {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return }
        defer { try? handle.close() }
        try? handle.seek(toOffset: offset)
        guard let data = try? handle.readToEnd(), !data.isEmpty else { return }
        offset += UInt64(data.count)
        HyprlandClickBind.clicks(in: String(bytes: data, encoding: .utf8) ?? "").forEach(onClick)
    }

    /// Removes the bind and the file. Safe to call twice.
    public func stop() {
        guard let timer else { return }
        timer.cancel()
        self.timer = nil
        try? Hyprland.eval(bind.remove)
        try? FileManager.default.removeItem(at: file)
    }
}
