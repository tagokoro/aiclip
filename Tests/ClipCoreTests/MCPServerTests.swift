import XCTest
@testable import ClipCore

final class MCPServerTests: XCTestCase {
    var dir: URL!
    var copied: [String] = []
    var server: MCPServer!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("clipstash-mcp-\(UUID().uuidString)")
        copied = []
        server = MCPServer(store: try Store(directory: dir, readSettings: false)) { [unowned self] in copied.append($0); return true }
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func call(_ method: String, _ params: [String: Any] = [:], id: Int = 1) throws -> [String: Any] {
        let line = String(data: try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": id, "method": method, "params": params]),
                          encoding: .utf8)!
        let out = try XCTUnwrap(server.handle(line: line))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any])
    }

    func save(_ args: [String: Any]) throws -> (text: String, isError: Bool) {
        let result = try XCTUnwrap(try call("tools/call", ["name": "save_to_clipboard", "arguments": args])["result"] as? [String: Any])
        let text = ((result["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
        return (text, result["isError"] as? Bool ?? false)
    }

    func testInitializeReturnsInstructionsAndNegotiatesVersion() throws {
        let result = try XCTUnwrap(try call("initialize", ["protocolVersion": "2025-03-26"])["result"] as? [String: Any])
        XCTAssertEqual(result["protocolVersion"] as? String, "2025-03-26")
        XCTAssertTrue((result["instructions"] as? String ?? "").contains("Do NOT save"))
        let unknown = try XCTUnwrap(try call("initialize", ["protocolVersion": "1999-01-01"])["result"] as? [String: Any])
        XCTAssertEqual(unknown["protocolVersion"] as? String, "2025-06-18")
    }

    func testNotificationsGetNoResponse() {
        XCTAssertNil(server.handle(line: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#))
    }

    func testToolsListHasNewFields() throws {
        let tools = try XCTUnwrap((try call("tools/list")["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        let save = try XCTUnwrap(tools.first { $0["name"] as? String == "save_to_clipboard" })
        let schema = try XCTUnwrap(save["inputSchema"] as? [String: Any])
        let props = try XCTUnwrap(schema["properties"] as? [String: Any])
        for key in ["destination", "risk", "placeholders", "step", "copy_now"] { XCTAssertNotNil(props[key], key) }
        XCTAssertEqual(schema["required"] as? [String], ["content", "title", "description", "destination"])
    }

    func testSaveStoresMetadataAndCopiesOnlyWhenAsked() throws {
        let r = try save(["content": "gcloud auth login", "title": "gcloud にログイン", "description": "ブラウザで認証する",
                          "destination": "terminal", "risk": "safe", "step": "1/2"])
        XCTAssertFalse(r.isError)
        XCTAssertEqual(copied, [])
        _ = try save(["content": "gcloud config set project <PROJECT_ID>", "title": "プロジェクトを選ぶ", "description": "…",
                      "destination": "terminal", "placeholders": ["<PROJECT_ID>"], "step": "2/2", "copy_now": true])
        XCTAssertEqual(copied, ["gcloud config set project <PROJECT_ID>"])
        let items = try Store(directory: dir, readSettings: false).items()
        XCTAssertEqual(items[0].placeholders, ["<PROJECT_ID>"])
        XCTAssertEqual(items[0].kind, "command")
        XCTAssertEqual(items[1].step, "1/2")
        XCTAssertEqual(items[1].source, .mcp)
    }

    func testDescriptionIsCutToOneSentence() throws {
        _ = try save(["content": "docker image prune -a", "title": "未使用イメージを削除",
                      "description": "使っていない Docker イメージを全部消します。ターミナルで実行してください。消したものは再取得が必要です。",
                      "destination": "terminal"])
        XCTAssertEqual(try Store(directory: dir, readSettings: false).items().first?.description, "使っていない Docker イメージを全部消します。")
    }

    func testRejectsSecrets() throws {
        let r = try save(["content": "export ANTHROPIC_API_KEY=sk-ant-api03-abcdefghijklmnopqrstuvwxyz", "title": "t",
                          "description": "d", "destination": "terminal"])
        XCTAssertTrue(r.isError)
        XCTAssertEqual(try Store(directory: dir, readSettings: false).items().count, 0)
    }

    func testListReturnsOnlyItemsFromAIReplies() throws {
        let store = try Store(directory: dir, readSettings: false)
        try store.add(Describe.copiedItem("Tr0ub4dor&3 は手でコピーしたパスワード", app: "Chrome"))
        try store.add(ClipItem(content: "手で写した古いメモ", source: .imported))
        try store.add(ClipItem(content: "npm login", title: "npm にログイン", source: .hook))
        _ = try save(["content": "gcloud auth login", "title": "gcloud にログイン", "description": "ブラウザで認証する",
                      "destination": "terminal"])
        let result = try XCTUnwrap(try call("tools/call", ["name": "list_clipboard", "arguments": [:]])["result"] as? [String: Any])
        let text = try XCTUnwrap((result["content"] as? [[String: Any]])?.first?["text"] as? String)
        XCTAssertTrue(text.contains("gcloud にログイン"))
        XCTAssertTrue(text.contains("npm にログイン"))
        XCTAssertFalse(text.contains("Tr0ub4dor"))
        XCTAssertFalse(text.contains("古いメモ"))
    }

    func testUnknownMethodAndBadJSON() throws {
        XCTAssertEqual((try call("nope")["error"] as? [String: Any])?["code"] as? Int, -32601)
        XCTAssertTrue(server.handle(line: "{not json")?.contains("-32700") ?? false)
    }
}
