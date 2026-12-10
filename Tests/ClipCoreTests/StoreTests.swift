import XCTest
@testable import ClipCore

final class StoreTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("clipstash-test-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testAddAndList() throws {
        let store = try Store(directory: dir, readSettings: false)
        try store.add(ClipItem(content: "brew install jq", title: "jq を入れる", source: .mcp, createdAt: Date(timeIntervalSince1970: 1)))
        try store.add(ClipItem(content: "SELECT 1;", language: "sql", source: .hook, createdAt: Date(timeIntervalSince1970: 2)))
        let items = try store.items()
        XCTAssertEqual(items.map(\.content), ["SELECT 1;", "brew install jq"])
        XCTAssertEqual(items[0].kind, "code")
    }

    func testDuplicateMovesToTopAndKeepsAIDescription() throws {
        let store = try Store(directory: dir, readSettings: false)
        try store.add(ClipItem(content: "make deploy", title: "デプロイ", description: "AI の説明", source: .mcp,
                               risk: .modifies, createdAt: Date(timeIntervalSince1970: 1)))
        try store.add(ClipItem(content: "other", source: .watch, createdAt: Date(timeIntervalSince1970: 2)))
        try store.add(ClipItem(content: "make deploy\n", description: "自動の説明", source: .hook, createdAt: Date(timeIntervalSince1970: 3)))
        let items = try store.items()
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].description, "AI の説明")
        XCTAssertEqual(items[0].risk, .modifies)
        XCTAssertEqual(items[0].createdAt, Date(timeIntervalSince1970: 3))
    }

    func testAIDescriptionReplacesAutomaticOne() throws {
        let store = try Store(directory: dir, readSettings: false)
        try store.add(ClipItem(content: "make deploy", description: "Orca でコピーしたコマンド", source: .watch))
        try store.add(ClipItem(content: "make deploy", title: "本番デプロイ", description: "本番に反映する", source: .mcp,
                               destination: .terminal))
        let item = try XCTUnwrap(try store.items().first)
        XCTAssertEqual(item.title, "本番デプロイ")
        XCTAssertEqual(item.source, .mcp)
        XCTAssertEqual(item.destination, .terminal)
    }

    func testSavingFromAIMovesAHandCopyToTheAI() throws {
        let store = try Store(directory: dir, readSettings: false)
        try store.add(ClipItem(content: "npm login", description: "Terminal でコピーしたコマンド", source: .watch))
        try store.add(ClipItem(content: "npm login", description: "ログインする", source: .hook))
        XCTAssertEqual(try store.items().first?.source, .hook)
        // 説明のない MCP の保存でも AI 側にする
        try store.add(ClipItem(content: "kubectl get pods", source: .watch))
        try store.add(ClipItem(content: "kubectl get pods", source: .mcp))
        XCTAssertEqual(try store.find(hash: ClipItem.hash(of: "kubectl get pods"))?.source, .mcp)
        // MCP の保存をフックや手のコピーで下げない
        try store.add(ClipItem(content: "kubectl get pods", source: .hook))
        try store.add(ClipItem(content: "kubectl get pods", source: .watch))
        XCTAssertEqual(try store.find(hash: ClipItem.hash(of: "kubectl get pods"))?.source, .mcp)
        try store.add(ClipItem(content: "npm login", source: .watch))
        XCTAssertEqual(try store.find(hash: ClipItem.hash(of: "npm login"))?.source, .hook)
    }

    func testPruneKeepsPinned() throws {
        let store = try Store(directory: dir, readSettings: false)
        store.maxItems = 3
        let pinned = try store.add(ClipItem(content: "pinned", source: .mcp, createdAt: Date(timeIntervalSince1970: 0)))
        try store.setPinned(id: pinned.id, true)
        for i in 1...5 {
            try store.add(ClipItem(content: "item \(i)", source: .watch, createdAt: Date(timeIntervalSince1970: Double(i))))
        }
        XCTAssertEqual(try store.items().map(\.content), ["pinned", "item 5", "item 4"])
    }

    func testSearchJapaneseAndShortQueries() throws {
        let store = try Store(directory: dir, readSettings: false)
        try store.add(ClipItem(content: "docker image prune -a", description: "使っていないイメージを削除する", source: .mcp))
        try store.add(ClipItem(content: "SELECT 1;", description: "接続確認", source: .mcp))
        XCTAssertEqual(try store.items(search: "イメージ").map(\.content), ["docker image prune -a"])
        XCTAssertEqual(try store.items(search: "確認").map(\.content), ["SELECT 1;"]) // 2文字は LIKE
        XCTAssertEqual(try store.items(search: "prune").count, 1)
        XCTAssertEqual(try store.items(search: "50%").count, 0)
    }

    func testFilterBySource() throws {
        let store = try Store(directory: dir, readSettings: false)
        try store.add(ClipItem(content: "aws sso login", description: "AWS にログインし直す", source: .mcp))
        try store.add(ClipItem(content: "npm run dev", description: "開発サーバーを起動する", source: .hook))
        try store.add(ClipItem(content: "aws の資料", description: "手でコピーしたテキスト", source: .watch))
        let ai: [ClipItem.Source] = [.mcp, .hook]
        XCTAssertEqual(try store.items(sources: ai).map(\.content), ["npm run dev", "aws sso login"])
        XCTAssertEqual(try store.items(search: "aws sso", sources: ai).map(\.content), ["aws sso login"]) // 全文検索
        XCTAssertEqual(try store.items(search: "aw", sources: ai).map(\.content), ["aws sso login"]) // LIKE
        XCTAssertEqual(try store.items().count, 3)
    }

    func testDeleteAndUpdateKeepSearchIndexInSync() throws {
        let store = try Store(directory: dir, readSettings: false)
        let item = try store.add(ClipItem(content: "kubectl get pods", description: "古い説明", source: .watch))
        try store.updateDescription(id: item.id, title: "Pod 一覧", description: "新しい説明文")
        XCTAssertEqual(try store.items(search: "新しい説明").count, 1)
        XCTAssertEqual(try store.items(search: "古い説明").count, 0)
        try store.delete(id: item.id)
        XCTAssertEqual(try store.items(search: "kubectl").count, 0)
    }

    func testTwoConnectionsWriteConcurrently() throws {
        let a = try Store(directory: dir, readSettings: false), b = try Store(directory: dir, readSettings: false)
        DispatchQueue.concurrentPerform(iterations: 40) { i in
            _ = try? (i.isMultiple(of: 2) ? a : b).add(ClipItem(content: "item \(i)", source: .watch))
        }
        XCTAssertEqual(try a.items().count, 40)
    }

    func testCountSince() throws {
        let store = try Store(directory: dir, readSettings: false)
        try store.add(ClipItem(content: "a", source: .mcp, createdAt: Date(timeIntervalSince1970: 100)))
        try store.add(ClipItem(content: "b", source: .hook, createdAt: Date(timeIntervalSince1970: 200)))
        XCTAssertEqual(try store.count(source: .mcp, since: Date(timeIntervalSince1970: 50)), 1)
        XCTAssertEqual(try store.count(source: .mcp, since: Date(timeIntervalSince1970: 150)), 0)
    }

    func testImportLegacyJSONL() throws {
        let file = dir.appendingPathComponent("history.jsonl")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try """
        {"id": "1", "created_at": 1700000000, "title": "jq", "description": "jq を入れる", "language": "bash", "kind": "command", "source": "mcp", "prompt": "", "content": "brew install jq", "hash": "x", "pinned": true}
        broken line
        {"content": "SELECT 1;", "source": "watch"}
        """.write(to: file, atomically: true, encoding: .utf8)
        let store = try Store(directory: dir, readSettings: false)
        XCTAssertEqual(try store.importLegacyJSONL(file), 2)
        let jq = try XCTUnwrap(try store.items().first { $0.content == "brew install jq" })
        XCTAssertTrue(jq.pinned)
        XCTAssertEqual(jq.source, .mcp)
    }
}

final class StoreRetentionTests: XCTestCase {
    func testRetentionDeletesOldUnpinned() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("clipstash-ret-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(directory: dir, readSettings: false)
        store.retentionDays = 7
        let old = Date().addingTimeInterval(-10 * 86400)
        try store.add(ClipItem(content: "old pinned", source: .mcp, pinned: true, createdAt: old))
        try store.add(ClipItem(content: "old", source: .watch, createdAt: old))
        try store.add(ClipItem(content: "new", source: .watch))
        XCTAssertEqual(Set(try store.items().map(\.content)), ["old pinned", "new"])
    }

    func testWatchRetentionDeletesOnlyOldHandCopies() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("clipstash-ret-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(directory: dir, readSettings: false)
        store.watchRetentionHours = 24
        let old = Date().addingTimeInterval(-25 * 3600)
        try store.add(ClipItem(content: "old copy", source: .watch, createdAt: old))
        try store.add(ClipItem(content: "old pinned copy", source: .watch, pinned: true, createdAt: old))
        try store.add(ClipItem(content: "old from AI", source: .mcp, createdAt: old))
        try store.add(ClipItem(content: "old from hook", source: .hook, createdAt: old))
        try store.add(ClipItem(content: "new copy", source: .watch))
        XCTAssertEqual(Set(try store.items().map(\.content)), ["old pinned copy", "old from AI", "old from hook", "new copy"])
    }

    func testDeleteBySourceKeepsPinnedAndOtherSources() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("clipstash-del-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(directory: dir, readSettings: false)
        try store.add(ClipItem(content: "copy", source: .watch))
        try store.add(ClipItem(content: "pinned copy", source: .watch, pinned: true))
        try store.add(ClipItem(content: "from AI", source: .mcp))
        try store.delete(source: .watch)
        XCTAssertEqual(Set(try store.items().map(\.content)), ["pinned copy", "from AI"])
    }

    func testDescribeCopied() {
        XCTAssertEqual(Describe.copied("https://example.com/a", app: "Safari"), "Safari でコピーした URL")
        XCTAssertEqual(Describe.copied("git status", app: "Terminal"), "Terminal でコピーしたコマンド（1行）")
        XCTAssertEqual(Describe.copied("def f():\n    pass", app: ""), "手動 でコピーしたpython のコード（2行）")
    }
}
