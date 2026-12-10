import XCTest
@testable import ClipCore

final class IntegrationsTests: XCTestCase {
    var home: URL!
    var commands: [[String]] = []

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("aiclip-home-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        commands = []
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: home)
    }

    func make(claude: String? = "/fake/claude") -> Integrations {
        Integrations(home: home, aiclipPath: "/Applications/My Apps/aiclip.app/Contents/MacOS/aiclip",
                     run: { [unowned self] path, args in commands.append([path] + args); return (0, "") },
                     claudePath: { claude })
    }

    func json(_ path: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: home.appendingPathComponent(path))) as? [String: Any])
    }

    func write(_ path: String, _ text: String) throws {
        let url = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    func testCursorKeepsOtherServersAndBacksUp() throws {
        try write(".cursor/mcp.json", #"{"mcpServers": {"github": {"command": "gh-mcp"}}}"#)
        let integ = make()
        try integ.install(.cursor)
        let servers = try XCTUnwrap(try json(".cursor/mcp.json")["mcpServers"] as? [String: Any])
        XCTAssertNotNil(servers["github"])
        let ours = try XCTUnwrap(servers["aiclip"] as? [String: Any])
        XCTAssertEqual(ours["command"] as? String, "/Applications/My Apps/aiclip.app/Contents/MacOS/aiclip")
        XCTAssertEqual(ours["args"] as? [String], ["mcp"])
        XCTAssertTrue(integ.isInstalled(.cursor))
        let backups = try FileManager.default.contentsOfDirectory(atPath: home.appendingPathComponent(".cursor").path)
            .filter { $0.contains("bak-aiclip") }
        XCTAssertEqual(backups.count, 1)

        try integ.uninstall(.cursor)
        let after = try XCTUnwrap(try json(".cursor/mcp.json")["mcpServers"] as? [String: Any])
        XCTAssertNil(after["aiclip"])
        XCTAssertNotNil(after["github"])
        XCTAssertFalse(integ.isInstalled(.cursor))
    }

    func testClaudeDesktopCreatesConfigWhenMissing() throws {
        try make().install(.claudeDesktop)
        let servers = try XCTUnwrap(try json("Library/Application Support/Claude/claude_desktop_config.json")["mcpServers"] as? [String: Any])
        XCTAssertNotNil(servers["aiclip"])
    }

    func testVSCodeUsesServersKeyWithType() throws {
        try make().install(.vscode)
        let servers = try XCTUnwrap(try json("Library/Application Support/Code/User/mcp.json")["servers"] as? [String: Any])
        XCTAssertEqual((servers["aiclip"] as? [String: Any])?["type"] as? String, "stdio")
    }

    func testRefusesToRewriteJSONWithComments() throws {
        try write("Library/Application Support/Code/User/mcp.json", "// my servers\n{\"servers\": {}}")
        XCTAssertThrowsError(try make().install(.vscode))
        let text = try String(contentsOf: home.appendingPathComponent("Library/Application Support/Code/User/mcp.json"))
        XCTAssertTrue(text.hasPrefix("// my servers")) // 元のファイルはそのまま
    }

    func testClaudeCodeRegistersMCPAndHookKeepingOtherHooks() throws {
        try write(".claude/settings.json", """
        {"model": "opus", "hooks": {"Stop": [{"hooks": [{"type": "command", "command": "say done"}]}]}}
        """)
        let integ = make()
        try integ.install(.claudeCode)
        XCTAssertEqual(commands.last, ["/fake/claude", "mcp", "add", "--scope", "user", "aiclip", "--",
                                       "/Applications/My Apps/aiclip.app/Contents/MacOS/aiclip", "mcp"])
        var settings = try json(".claude/settings.json")
        XCTAssertEqual(settings["model"] as? String, "opus")
        var stop = try XCTUnwrap((settings["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]])
        let commandsInHooks = stop.flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } }
        XCTAssertEqual(commandsInHooks, ["say done", "'/Applications/My Apps/aiclip.app/Contents/MacOS/aiclip' hook claude-code"])
        let sessionStart = try XCTUnwrap((settings["hooks"] as? [String: Any])?["SessionStart"] as? [[String: Any]])
        XCTAssertEqual(sessionStart.flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } },
                       ["'/Applications/My Apps/aiclip.app/Contents/MacOS/aiclip' hook session-start"])

        try integ.install(.claudeCode) // 2回登録しても重複しない
        stop = try XCTUnwrap((try json(".claude/settings.json")["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]])
        XCTAssertEqual(stop.count, 2)

        try integ.uninstall(.claudeCode)
        settings = try json(".claude/settings.json")
        stop = try XCTUnwrap((settings["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]])
        XCTAssertEqual(stop.count, 1)
        XCTAssertNil((settings["hooks"] as? [String: Any])?["SessionStart"]) // 自分のものだけだったので項目ごと消える
        XCTAssertEqual(Array(commands.suffix(3)), [["/fake/claude", "mcp", "remove", "--scope", "user", "aiclip"],
                                                  ["/fake/claude", "mcp", "remove", "--scope", "user", "pasteproxy"],
                                                  ["/fake/claude", "mcp", "remove", "--scope", "user", "ai-clipboard"]])
    }

    func testClaudeCodeWithoutClaudeCommand() {
        XCTAssertThrowsError(try make(claude: nil).install(.claudeCode)) { error in
            XCTAssertTrue("\(error)".contains("claude コマンドが見つかりません"))
        }
    }

    func testReplacesRegistrationUnderPreviousName() throws {
        try write(".cursor/mcp.json", #"{"mcpServers": {"ai-clipboard": {"command": "/Applications/AI Clipboard.app/Contents/MacOS/aiclip", "args": ["mcp"]}}}"#)
        try write(".claude.json", #"{"mcpServers": {"ai-clipboard": {"command": "x"}}}"#)
        let integ = make()
        XCTAssertTrue(integ.hasPreviousRegistration(.cursor))
        XCTAssertTrue(integ.hasPreviousRegistration(.claudeCode))
        XCTAssertFalse(integ.hasPreviousRegistration(.vscode))

        try integ.install(.cursor)
        let servers = try XCTUnwrap(try json(".cursor/mcp.json")["mcpServers"] as? [String: Any])
        XCTAssertNil(servers["ai-clipboard"])
        XCTAssertNotNil(servers["aiclip"])
        XCTAssertFalse(integ.hasPreviousRegistration(.cursor))

        try integ.install(.claudeCode)
        XCTAssertTrue(commands.contains(["/fake/claude", "mcp", "remove", "--scope", "user", "ai-clipboard"]))
        XCTAssertTrue(commands.contains(["/fake/claude", "mcp", "remove", "--scope", "user", "pasteproxy"]))
    }

    func testReplacesRegistrationUnderPasteProxyName() throws {
        let file = "Library/Application Support/Code/User/mcp.json"
        try write(file, #"{"servers": {"pasteproxy": {"command": "/Applications/Paste Proxy.app/Contents/MacOS/aiclip", "args": ["mcp"], "type": "stdio"}}}"#)
        let integ = make()
        XCTAssertTrue(integ.hasPreviousRegistration(.vscode))
        try integ.install(.vscode)
        XCTAssertFalse(integ.hasPreviousRegistration(.vscode))
        let servers = try XCTUnwrap(try json(file)["servers"] as? [String: Any])
        XCTAssertNil(servers["pasteproxy"])
        XCTAssertNotNil(servers["aiclip"])
    }

    func testClaudeCodeStatusReadsUserState() throws {
        try write(".claude.json", #"{"mcpServers": {"aiclip": {"command": "x"}}}"#)
        XCTAssertTrue(make().isInstalled(.claudeCode))
    }
}
