import Foundation
import SQLite3
import notify

public enum StoreError: Error, CustomStringConvertible {
    case sqlite(String)
    public var description: String {
        switch self { case .sqlite(let m): return "SQLite: \(m)" }
    }
}

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// 履歴の保存先。アプリと CLI (MCP・フック) が別プロセスから同時に読み書きするので、SQLite の WAL モードを使う。
public final class Store {
    public static let changedNotification = "com.clipstash.changed"

    public static var defaultDirectory: URL {
        if let home = ProcessInfo.processInfo.environment["CLIPSTASH_HOME"] { return URL(fileURLWithPath: home) }
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClipStash")
        PreviousName.moveDirectory(to: directory)
        return directory
    }

    /// アプリの設定の保存先。CLI (MCP・フック) も同じ上限を使うためにここから読む。
    public static let defaultsDomain = "com.clipstash.app"

    /// アプリと CLI で共有する設定。アプリに同梱された clipstash はアプリと同じバンドル ID になり、
    /// 自分のバンドル ID は suiteName に使えないので、その時は standard を使う。
    public static var sharedDefaults: UserDefaults {
        Bundle.main.bundleIdentifier == defaultsDomain ? .standard : UserDefaults(suiteName: defaultsDomain) ?? .standard
    }

    public let url: URL
    /// 保存する件数の上限。ピン留めは数えない。
    public var maxItems = 500
    /// この日数より古いものを消す。0 なら期限なし。ピン留めは消さない。
    public var retentionDays = 0
    /// 手でコピーしたもの (watch) は、この時間より古ければ消す。0 なら retentionDays に従う。ピン留めは消さない。
    /// 手でコピーしたものはその場で貼るものが多いので、AI が保存したものより短く残す。
    public var watchRetentionHours = 0
    public static let defaultWatchRetentionHours = 24
    private var db: OpaquePointer?
    /// 1つの接続を複数スレッドで使うと、トランザクションが重なって失敗する。接続ごとに直列化する。
    private let lock = NSRecursiveLock()

    /// `readSettings` が false なら、アプリの設定 (上限・保存期間) を読まない。テスト用。
    public init(directory: URL = Store.defaultDirectory, readSettings: Bool = true) throws {
        readsSettings = readSettings
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appendingPathComponent("history.sqlite")
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            throw StoreError.sqlite("open \(url.path)")
        }
        sqlite3_busy_timeout(db, 5000)
        try exec("PRAGMA journal_mode=WAL")
        try migrate()
        loadSettings()
    }

    /// 設定を読むか。テストでは読まない。
    private let readsSettings: Bool

    /// アプリの設定 (上限・保存期間) を読む。MCP サーバーは何時間も動くので、消す前にも読み直す。
    private func loadSettings() {
        guard readsSettings else { return }
        let defaults = Store.sharedDefaults
        if defaults.integer(forKey: "maxItems") > 0 { maxItems = defaults.integer(forKey: "maxItems") }
        retentionDays = defaults.integer(forKey: "retentionDays")
        // CLI はアプリの既定値 (register) を持たないので、未設定ならここで既定値にする
        watchRetentionHours = defaults.object(forKey: "watchRetentionHours") as? Int ?? Store.defaultWatchRetentionHours
    }

    deinit { sqlite3_close(db) }

    // MARK: - スキーマ

    private func migrate() throws {
        try exec("""
        CREATE TABLE IF NOT EXISTS items (
          id TEXT PRIMARY KEY,
          created_at REAL NOT NULL,
          title TEXT NOT NULL,
          description TEXT NOT NULL DEFAULT '',
          content TEXT NOT NULL,
          language TEXT NOT NULL DEFAULT '',
          kind TEXT NOT NULL DEFAULT 'text',
          source TEXT NOT NULL,
          prompt TEXT NOT NULL DEFAULT '',
          destination TEXT,
          destination_detail TEXT NOT NULL DEFAULT '',
          risk TEXT,
          placeholders TEXT NOT NULL DEFAULT '[]',
          step TEXT NOT NULL DEFAULT '',
          pinned INTEGER NOT NULL DEFAULT 0,
          hash TEXT NOT NULL UNIQUE
        );
        CREATE INDEX IF NOT EXISTS items_created ON items(created_at);
        -- 日本語は単語の区切りがないので trigram で索引を作る (3文字未満の検索は LIKE で補う)
        CREATE VIRTUAL TABLE IF NOT EXISTS items_fts USING fts5(
          title, description, content, prompt, content='items', content_rowid='rowid', tokenize='trigram');
        CREATE TRIGGER IF NOT EXISTS items_ai AFTER INSERT ON items BEGIN
          INSERT INTO items_fts(rowid, title, description, content, prompt)
          VALUES (new.rowid, new.title, new.description, new.content, new.prompt);
        END;
        CREATE TRIGGER IF NOT EXISTS items_ad AFTER DELETE ON items BEGIN
          INSERT INTO items_fts(items_fts, rowid, title, description, content, prompt)
          VALUES ('delete', old.rowid, old.title, old.description, old.content, old.prompt);
        END;
        CREATE TRIGGER IF NOT EXISTS items_au AFTER UPDATE ON items BEGIN
          INSERT INTO items_fts(items_fts, rowid, title, description, content, prompt)
          VALUES ('delete', old.rowid, old.title, old.description, old.content, old.prompt);
          INSERT INTO items_fts(rowid, title, description, content, prompt)
          VALUES (new.rowid, new.title, new.description, new.content, new.prompt);
        END;
        """)
    }

    // MARK: - 書き込み

    /// 追加する。同じ内容が既にあれば先頭 (最新) に移し、説明を補う。
    /// AI が MCP で付けた説明は、フックや監視の自動説明で上書きしない。
    @discardableResult
    public func add(_ item: ClipItem) throws -> ClipItem {
        try transaction {
            if var existing = try find(hash: item.hash) {
                let canOverwrite = item.source == .mcp || existing.source != .mcp
                if canOverwrite && !item.description.isEmpty {
                    existing.title = item.title
                    existing.description = item.description
                    if !item.language.isEmpty { existing.language = item.language }
                    existing.kind = item.kind
                    existing.destination = item.destination ?? existing.destination
                    existing.destinationDetail = item.destinationDetail.isEmpty ? existing.destinationDetail : item.destinationDetail
                    existing.risk = item.risk ?? existing.risk
                    existing.placeholders = item.placeholders.isEmpty ? existing.placeholders : item.placeholders
                    existing.step = item.step.isEmpty ? existing.step : item.step
                }
                // AI の回答から保存したら、説明の有無にかかわらず AI 側の経路にする。
                // 手でコピーしたもののままだと、MCP・CLI に出ず、手でコピーしたものの期間で消えてしまう
                if item.source == .mcp || (item.source == .hook && !ClipItem.Source.fromAI.contains(existing.source)) {
                    existing.source = item.source
                }
                if existing.prompt.isEmpty { existing.prompt = item.prompt }
                existing.createdAt = item.createdAt
                try upsert(existing)
                return existing
            }
            try upsert(item)
            try prune()
            return item
        }
    }

    public func delete(id: String) throws {
        try run("DELETE FROM items WHERE id = ?", [id])
        Store.postChanged()
    }

    /// 同じ内容があれば先頭に移す (貼り付けに使ったものを上に出す)。
    public func touch(id: String) throws {
        try run("UPDATE items SET created_at = ? WHERE id = ?", [Date().timeIntervalSince1970, id])
        Store.postChanged()
    }

    public func setPinned(id: String, _ pinned: Bool) throws {
        try run("UPDATE items SET pinned = ? WHERE id = ?", [pinned ? 1 : 0, id])
        Store.postChanged()
    }

    public func updateDescription(id: String, title: String, description: String) throws {
        try run("UPDATE items SET title = ?, description = ? WHERE id = ?", [title, description, id])
        Store.postChanged()
    }

    /// 全部消す。ピン留めも消すかは選べる。
    public func deleteAll(includingPinned: Bool) throws {
        try run(includingPinned ? "DELETE FROM items" : "DELETE FROM items WHERE pinned = 0", [])
        Store.postChanged()
    }

    /// ある経路で保存したものを消す。ピン留めは残す。手でコピーしたものの記録を止めた時に使う。
    public func delete(source: ClipItem.Source) throws {
        try run("DELETE FROM items WHERE pinned = 0 AND source = ?", [source.rawValue])
        Store.postChanged()
    }

    /// 上限を超えたものと、保存期間を過ぎたものを消す。ピン留めは残す。
    public func prune() throws {
        loadSettings()
        if retentionDays > 0 {
            let cutoff = Date().addingTimeInterval(-Double(retentionDays) * 86400).timeIntervalSince1970
            try run("DELETE FROM items WHERE pinned = 0 AND created_at < ?", [cutoff])
        }
        if watchRetentionHours > 0 {
            let cutoff = Date().addingTimeInterval(-Double(watchRetentionHours) * 3600).timeIntervalSince1970
            try run("DELETE FROM items WHERE pinned = 0 AND source = ? AND created_at < ?", [ClipItem.Source.watch.rawValue, cutoff])
        }
        try run("""
        DELETE FROM items WHERE pinned = 0 AND id IN (
          SELECT id FROM items WHERE pinned = 0 ORDER BY created_at DESC LIMIT -1 OFFSET ?)
        """, [max(0, maxItems - pinnedCount())])
    }

    private func pinnedCount() throws -> Int {
        try query("SELECT COUNT(*) FROM items WHERE pinned = 1", []) { sqlite3_column_int64($0, 0) }.first.map(Int.init) ?? 0
    }

    private func upsert(_ it: ClipItem) throws {
        let placeholders = String(data: try JSONEncoder().encode(it.placeholders), encoding: .utf8) ?? "[]"
        try run("""
        INSERT INTO items (id, created_at, title, description, content, language, kind, source, prompt,
                           destination, destination_detail, risk, placeholders, step, pinned, hash)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          created_at = excluded.created_at, title = excluded.title, description = excluded.description,
          language = excluded.language, kind = excluded.kind, source = excluded.source, prompt = excluded.prompt,
          destination = excluded.destination, destination_detail = excluded.destination_detail, risk = excluded.risk,
          placeholders = excluded.placeholders, step = excluded.step, pinned = excluded.pinned
        """, [it.id, it.createdAt.timeIntervalSince1970, it.title, it.description, it.content, it.language, it.kind,
              it.source.rawValue, it.prompt, it.destination?.rawValue, it.destinationDetail, it.risk?.rawValue,
              placeholders, it.step, it.pinned ? 1 : 0, it.hash])
        Store.postChanged()
    }

    // MARK: - 読み出し

    private static let columns = """
    id, created_at, title, description, content, language, kind, source, prompt,
    destination, destination_detail, risk, placeholders, step, pinned, hash
    """

    /// ピン留めを先に、新しい順に返す。`search` を渡すと題・説明・中身・質問から探す。
    /// `sources` を渡すと、その経路で保存したものだけにする（空ならすべて）。
    public func items(search: String = "", limit: Int = 500, sources: [ClipItem.Source] = []) throws -> [ClipItem] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        // 経路は enum の値だけなので、そのまま SQL に書いてよい
        let only = sources.isEmpty ? "" : "AND source IN (" + sources.map { "'\($0.rawValue)'" }.joined(separator: ", ") + ")"
        let order = "ORDER BY pinned DESC, created_at DESC LIMIT ?"
        if q.isEmpty {
            return try query("SELECT \(Store.columns) FROM items WHERE 1 \(only) \(order)", [limit], Store.decode)
        }
        if q.count >= 3 {
            let phrase = "\"" + q.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            return try query("""
            SELECT \(Store.columns) FROM items WHERE rowid IN (SELECT rowid FROM items_fts WHERE items_fts MATCH ?) \(only) \(order)
            """, [phrase, limit], Store.decode)
        }
        let like = "%" + q.replacingOccurrences(of: "%", with: "\\%").replacingOccurrences(of: "_", with: "\\_") + "%"
        return try query("""
        SELECT \(Store.columns) FROM items
        WHERE (title LIKE ?1 ESCAPE '\\' OR description LIKE ?1 ESCAPE '\\' OR content LIKE ?1 ESCAPE '\\' OR prompt LIKE ?1 ESCAPE '\\')
        \(only) \(order.replacingOccurrences(of: "?", with: "?2"))
        """, [like, limit], Store.decode)
    }

    public func item(id: String) throws -> ClipItem? {
        try query("SELECT \(Store.columns) FROM items WHERE id = ?", [id], Store.decode).first
    }

    public func find(hash: String) throws -> ClipItem? {
        try query("SELECT \(Store.columns) FROM items WHERE hash = ?", [hash], Store.decode).first
    }

    /// 指定時刻以降に、指定の経路で保存された件数。フックが「AI が既に保存したか」を見るのに使う。
    public func count(source: ClipItem.Source, since: Date) throws -> Int {
        try query("SELECT COUNT(*) FROM items WHERE source = ? AND created_at >= ?",
                  [source.rawValue, since.timeIntervalSince1970]) { Int(sqlite3_column_int64($0, 0)) }.first ?? 0
    }

    private static func decode(_ s: OpaquePointer) -> ClipItem {
        func text(_ i: Int32) -> String { sqlite3_column_text(s, i).map { String(cString: $0) } ?? "" }
        var it = ClipItem(content: text(4), source: .imported)
        it.id = text(0)
        it.createdAt = Date(timeIntervalSince1970: sqlite3_column_double(s, 1))
        it.title = text(2)
        it.description = text(3)
        it.language = text(5)
        it.kind = text(6)
        it.source = ClipItem.Source(rawValue: text(7)) ?? .imported
        it.prompt = text(8)
        it.destination = ClipItem.Destination(rawValue: text(9))
        it.destinationDetail = text(10)
        it.risk = ClipItem.Risk(rawValue: text(11))
        it.placeholders = (try? JSONDecoder().decode([String].self, from: Data(text(12).utf8))) ?? []
        it.step = text(13)
        it.pinned = sqlite3_column_int(s, 14) != 0
        it.hash = text(15)
        return it
    }

    // MARK: - 試作版 (aiclip.py) の JSONL を取り込む

    /// 試作版の `history.jsonl` (PreviousName.prototypeDirectory の下) を取り込む。取り込んだ件数を返す。
    @discardableResult
    public func importLegacyJSONL(_ file: URL) throws -> Int {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return 0 }
        var count = 0
        for line in text.split(separator: "\n") {
            guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let content = obj["content"] as? String, !content.isEmpty else { continue }
            let source = ClipItem.Source(rawValue: obj["source"] as? String ?? "") ?? .imported
            let item = ClipItem(content: content, title: obj["title"] as? String ?? "",
                                description: obj["description"] as? String ?? "", language: obj["language"] as? String ?? "",
                                kind: obj["kind"] as? String ?? "", source: source, prompt: obj["prompt"] as? String ?? "",
                                pinned: obj["pinned"] as? Bool ?? false,
                                createdAt: Date(timeIntervalSince1970: obj["created_at"] as? Double ?? Date().timeIntervalSince1970))
            try add(item)
            count += 1
        }
        return count
    }

    // MARK: - SQLite の薄いラッパー

    private func exec(_ sql: String) throws {
        var err: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &err) != SQLITE_OK {
            let message = err.map { String(cString: $0) } ?? "unknown"
            sqlite3_free(err)
            throw StoreError.sqlite(message)
        }
    }

    private func transaction<T>(_ body: () throws -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        try exec("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try exec("COMMIT")
            return result
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }

    private func prepare(_ sql: String, _ args: [Any?]) throws -> OpaquePointer {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw StoreError.sqlite(String(cString: sqlite3_errmsg(db)))
        }
        for (i, arg) in args.enumerated() {
            let idx = Int32(i + 1)
            switch arg {
            case nil: sqlite3_bind_null(stmt, idx)
            case let v as Int: sqlite3_bind_int64(stmt, idx, Int64(v))
            case let v as Double: sqlite3_bind_double(stmt, idx, v)
            case let v as String: sqlite3_bind_text(stmt, idx, v, -1, SQLITE_TRANSIENT)
            default: sqlite3_bind_text(stmt, idx, "\(arg!)", -1, SQLITE_TRANSIENT)
            }
        }
        return stmt
    }

    private func run(_ sql: String, _ args: [Any?]) throws {
        lock.lock()
        defer { lock.unlock() }
        let stmt = try prepare(sql, args)
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_DONE else { throw StoreError.sqlite(String(cString: sqlite3_errmsg(db))) }
    }

    private func query<T>(_ sql: String, _ args: [Any?], _ row: (OpaquePointer) -> T) throws -> [T] {
        lock.lock()
        defer { lock.unlock() }
        let stmt = try prepare(sql, args)
        defer { sqlite3_finalize(stmt) }
        var out: [T] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_ROW { out.append(row(stmt)); continue }
            if rc == SQLITE_DONE { return out }
            throw StoreError.sqlite(String(cString: sqlite3_errmsg(db)))
        }
    }

    /// 他のプロセス (アプリ) に変更を知らせる。
    public static func postChanged() {
        notify_post(changedNotification)
    }
}
