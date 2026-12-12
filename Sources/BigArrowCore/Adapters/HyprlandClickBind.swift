import Foundation

/// The Lua that `--until-click` hands to `hyprctl eval` on a Hyprland Lua config. Wayland lets no
/// client see clicks on other windows, so a non-consuming left-click bind in the compositor
/// reports them: the click still reaches the app. The risk controls live in this code:
///
/// - The bind runs Lua inside Hyprland that appends the click position to a file only this arrow
///   reads. No process is started and no signal is sent, so a reused pid never hurts anything.
/// - Each click first checks `/proc/<pid>/comm`: when the arrow's process is gone (a crash,
///   `kill -9`) the bind removes itself. Installing a new one also sweeps such leftovers.
/// - Removal goes through the handle `hl.bind` returned, never by key, so the user's own binds
///   are untouched.
/// - The file name carries a random token, so a later arrow with the same pid cannot see it.
/// - Only numbers and a path in a long bracket string go into the code, never user text.
public struct HyprlandClickBind: Equatable, Sendable {
    public let pid: Int32
    public let token: String
    public let file: String

    public init(pid: Int32, token: String, file: String) throws {
        guard token.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }), !token.isEmpty else {
            throw BigArrowError.badInput("the click token must be letters and digits")
        }
        guard !file.contains("]==]"), !file.contains("\n") else {
            throw BigArrowError.badInput("the click file path cannot be passed to Lua: \(file)")
        }
        (self.pid, self.token, self.file) = (pid, token, file)
    }

    var key: String { "\(pid)-\(token)" }

    /// Lua that is true while a pid still runs a `bigarrow` executable.
    static let aliveFunction = """
    local function alive(pid)
      local f = io.open("/proc/" .. pid .. "/comm", "r")
      if not f then return false end
      local name = f:read("*l")
      f:close()
      return name == "\(PidRegistry.processName)"
    end
    """

    /// Sweeps leftovers, then binds. `fire(x, y)` is kept so a test can click without a mouse.
    public var install: String {
        """
        local registry = _G.bigarrow_clicks or {}
        _G.bigarrow_clicks = registry
        \(Self.aliveFunction)
        for k, e in pairs(registry) do
          if not alive(e.pid) then e.bind:remove(); registry[k] = nil end
        end
        local key, pid, path = "\(key)", \(pid), [==[\(file)]==]
        local entry = { pid = pid }
        entry.fire = function(x, y)
          if not alive(pid) then
            if registry[key] then registry[key].bind:remove(); registry[key] = nil end
            return
          end
          local p = (type(x) == "number" and type(y) == "number") and { x = x, y = y } or hl.get_cursor_pos()
          if not p then return end
          local f = io.open(path, "a")
          if f then f:write(string.format("%.1f %.1f\\n", p.x, p.y)); f:close() end
        end
        entry.bind = hl.bind("mouse:272", function() entry.fire() end, { non_consuming = true })
        registry[key] = entry
        """
    }

    public var remove: String {
        """
        local registry = _G.bigarrow_clicks
        local entry = registry and registry["\(key)"]
        if entry then entry.bind:remove(); registry["\(key)"] = nil end
        """
    }

    /// A click at a point, as the bind would report it, for tests.
    public func fire(at point: CGPoint) -> String {
        """
        local entry = _G.bigarrow_clicks and _G.bigarrow_clicks["\(key)"]
        if entry then entry.fire(\(Double(point.x)), \(Double(point.y))) end
        """
    }

    /// The clicks in the file's new lines, in global top-left points.
    public static func clicks(in text: String) -> [CGPoint] {
        text.split(separator: "\n").compactMap { line in
            let numbers = line.split(separator: " ").compactMap { Double($0) }
            return numbers.count == 2 ? CGPoint(x: numbers[0], y: numbers[1]) : nil
        }
    }
}
