import BigArrowCore
import Foundation
import Testing

@Suite("Hyprland click bind")
struct HyprlandClickBindTests {
    static func bind() throws -> HyprlandClickBind {
        try HyprlandClickBind(pid: 4242, token: "AB12cd", file: "/tmp/bigarrow/4242-AB12cd.click")
    }

    @Test("The bind is non-consuming, checks its process before every click, and starts by sweeping leftovers")
    func install() throws {
        let lua = try Self.bind().install
        #expect(lua.contains(#"hl.bind("mouse:272", function() entry.fire() end, { non_consuming = true })"#))
        #expect(lua.contains(#"io.open("/proc/" .. pid .. "/comm", "r")"#))
        #expect(lua.contains(#"return name == "bigarrow""#))
        #expect(lua.contains("if not alive(e.pid) then e.bind:remove(); registry[k] = nil end"))
        #expect(lua.contains("[==[/tmp/bigarrow/4242-AB12cd.click]==]"))
        #expect(!lua.contains("os.execute") && !lua.contains("exec_cmd"))
    }

    @Test("Removal goes through this arrow's own handle, never a key unbind")
    func remove() throws {
        let lua = try Self.bind().remove
        #expect(lua.contains(#"registry["4242-AB12cd"]"#))
        #expect(lua.contains("entry.bind:remove()"))
        #expect(!lua.contains("hl.unbind"))
    }

    @Test("Tokens and paths that could escape their Lua strings are refused", arguments: [
        ("ab\"cd", "/tmp/x.click"), ("", "/tmp/x.click"), ("abc", "/tmp/]==]x.click"), ("abc", "/tmp/a\nb.click")
    ])
    func refused(token: String, file: String) {
        #expect(throws: BigArrowError.self) { try HyprlandClickBind(pid: 1, token: token, file: file) }
    }

    @Test("Clicks are read line by line; a half-written line is skipped")
    func clicks() {
        #expect(HyprlandClickBind.clicks(in: "10.0 20.5\n300.0 -4.0\n7.0") == [CGPoint(x: 10, y: 20.5), CGPoint(x: 300, y: -4)])
    }
}
