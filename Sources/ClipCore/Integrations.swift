import Foundation

/// 各 AI ツールに MCP サーバー (と Claude Code のフック) を登録・解除する。
/// 既存の設定は JSON として読んで自分の項目だけを足し、書き換える前にバックアップを取る。
public struct Integrations {
    public enum Client: String, CaseIterable, Identifiable {
        case claudeCode = "claude-code", claudeDesktop = "claude-desktop", cursor, vscode
        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .claudeCode: return "Claude Code"
            case .claudeDesktop: return "Claude Desktop"
            case .cursor: return "Cursor"
            case .vscode: return "VS Code"
            }
        }

        /// MCP に加えて、フック (セッションの最初に基準を渡す SessionStart、保存し忘れを拾う Stop) も入るか
        public var hasHook: Bool { self == .claudeCode }
    }

    public enum Failure: Error, CustomStringConvertible {
        case unparseable(String)
        case commandFailed(String)
        case claudeNotFound

        public var description: String {
            switch self {
            case .unparseable(let path):
                return String(localized: "\(path) を JSON として読めませんでした（コメントが含まれている可能性があります）。手で追加してください。")
            case .commandFailed(let output): return String(localized: "claude コマンドが失敗しました: \(output)")
            case .claudeNotFound: return String(localized: "claude コマンドが見つかりません。Claude Code をインストールしてから試してください。")
            }
        }
    }

    public static let serverName = "clipstash"
    /// 改名前の登録名。登録・解除の時に一緒に消す。
    static let previousServerNames = PreviousName.serverNames

    let home: URL
    let clipstashPath: String
    /// 外部コマンドを実行して (終了コード, 出力) を返す。テストでは差し替える。
    let run: (String, [String]) -> (Int32, String)
    /// claude コマンドのパス。見つからなければ nil。
    let claudePath: () -> String?

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser, clipstashPath: String,
                run: @escaping (String, [String]) -> (Int32, String) = Integrations.runProcess,
                claudePath: @escaping () -> String? = Integrations.findClaude) {
        self.home = home
        self.clipstashPath = clipstashPath
        self.run = run
        self.claudePath = claudePath
    }

    // MARK: - 設定ファイルの場所

    var claudeDesktopConfig: URL { home.appendingPathComponent("Library/Application Support/Claude/claude_desktop_config.json") }
    var cursorConfig: URL { home.appendingPathComponent(".cursor/mcp.json") }
    var vscodeConfig: URL { home.appendingPathComponent("Library/Application Support/Code/User/mcp.json") }
    var claudeCodeSettings: URL { home.appendingPathComponent(".claude/settings.json") }
    var claudeCodeState: URL { home.appendingPathComponent(".claude.json") }

    /// Claude Code に登録するフック。イベント名とコマンド
    var hookCommands: [(event: String, command: String)] {
        [("SessionStart", "\(shellQuote(clipstashPath)) hook session-start"),
         ("Stop", "\(shellQuote(clipstashPath)) hook claude-code")]
    }

    // MARK: - 状態

    public func isInstalled(_ client: Client) -> Bool {
        switch client {
        case .claudeCode:
            let servers = (try? readJSON(claudeCodeState))?["mcpServers"] as? [String: Any]
            return servers?[Integrations.serverName] != nil
        case .claudeDesktop, .cursor:
            let file = client == .cursor ? cursorConfig : claudeDesktopConfig
            return ((try? readJSON(file))?["mcpServers"] as? [String: Any])?[Integrations.serverName] != nil
        case .vscode:
            return ((try? readJSON(vscodeConfig))?["servers"] as? [String: Any])?[Integrations.serverName] != nil
        }
    }

    /// 改名前の名前で登録したままか。アプリは起動時に、新しい名前で登録し直す。
    public func hasPreviousRegistration(_ client: Client) -> Bool {
        let servers: [String: Any]?
        switch client {
        case .claudeCode: servers = (try? readJSON(claudeCodeState))?["mcpServers"] as? [String: Any]
        case .claudeDesktop, .cursor: servers = (try? readJSON(client == .cursor ? cursorConfig : claudeDesktopConfig))?["mcpServers"] as? [String: Any]
        case .vscode: servers = (try? readJSON(vscodeConfig))?["servers"] as? [String: Any]
        }
        return Integrations.previousServerNames.contains { servers?[$0] != nil }
    }

    /// そのツールが入っていそうか (設定フォルダがあるか)。オンボーディングで既定のチェックに使う。
    public func looksAvailable(_ client: Client) -> Bool {
        let fm = FileManager.default
        switch client {
        case .claudeCode: return claudePath() != nil || fm.fileExists(atPath: home.appendingPathComponent(".claude").path)
        case .claudeDesktop: return fm.fileExists(atPath: claudeDesktopConfig.deletingLastPathComponent().path)
        case .cursor: return fm.fileExists(atPath: home.appendingPathComponent(".cursor").path)
        case .vscode: return fm.fileExists(atPath: vscodeConfig.deletingLastPathComponent().path)
        }
    }

    // MARK: - 登録・解除

    public func install(_ client: Client) throws {
        let server: [String: Any] = ["command": clipstashPath, "args": ["mcp"]]
        switch client {
        case .claudeCode:
            guard let claude = claudePath() else { throw Failure.claudeNotFound }
            for name in [Integrations.serverName] + Integrations.previousServerNames { // 古い登録が残っていれば消す
                _ = run(claude, ["mcp", "remove", "--scope", "user", name])
            }
            let (code, out) = run(claude, ["mcp", "add", "--scope", "user", Integrations.serverName, "--", clipstashPath, "mcp"])
            guard code == 0 else { throw Failure.commandFailed(out) }
            try editJSON(claudeCodeSettings) { settings in
                var hooks = settings["hooks"] as? [String: Any] ?? [:]
                for (event, command) in hookCommands {
                    var groups = removingOurHooks(hooks[event] as? [[String: Any]] ?? [])
                    groups.append(["hooks": [["type": "command", "command": command]]])
                    hooks[event] = groups
                }
                settings["hooks"] = hooks
            }
        case .claudeDesktop, .cursor:
            try editJSON(client == .cursor ? cursorConfig : claudeDesktopConfig) { config in
                var servers = config["mcpServers"] as? [String: Any] ?? [:]
                Integrations.previousServerNames.forEach { servers[$0] = nil }
                servers[Integrations.serverName] = server
                config["mcpServers"] = servers
            }
        case .vscode:
            try editJSON(vscodeConfig) { config in
                var servers = config["servers"] as? [String: Any] ?? [:]
                Integrations.previousServerNames.forEach { servers[$0] = nil }
                servers[Integrations.serverName] = server.merging(["type": "stdio"]) { a, _ in a }
                config["servers"] = servers
            }
        }
    }

    public func uninstall(_ client: Client) throws {
        switch client {
        case .claudeCode:
            if let claude = claudePath() {
                for name in [Integrations.serverName] + Integrations.previousServerNames {
                    _ = run(claude, ["mcp", "remove", "--scope", "user", name])
                }
            }
            guard FileManager.default.fileExists(atPath: claudeCodeSettings.path) else { return }
            try editJSON(claudeCodeSettings) { settings in
                guard var hooks = settings["hooks"] as? [String: Any] else { return }
                for (event, _) in hookCommands {
                    let groups = removingOurHooks(hooks[event] as? [[String: Any]] ?? [])
                    hooks[event] = groups.isEmpty ? nil : groups
                }
                settings["hooks"] = hooks.isEmpty ? nil : hooks
            }
        case .claudeDesktop, .cursor, .vscode:
            let file = client == .cursor ? cursorConfig : client == .vscode ? vscodeConfig : claudeDesktopConfig
            let key = client == .vscode ? "servers" : "mcpServers"
            guard FileManager.default.fileExists(atPath: file.path) else { return }
            try editJSON(file) { config in
                var servers = config[key] as? [String: Any] ?? [:]
                ([Integrations.serverName] + Integrations.previousServerNames).forEach { servers[$0] = nil }
                config[key] = servers
            }
        }
    }

    /// フックの一覧から、clipstash (と改名前の CLI) のフックだけを取り除く。他のフックはそのまま残す。
    func removingOurHooks(_ groups: [[String: Any]]) -> [[String: Any]] {
        groups.compactMap { group in
            var group = group
            let hooks = (group["hooks"] as? [[String: Any]] ?? []).filter {
                let command = $0["command"] as? String ?? ""
                let ours = (["clipstash"] + PreviousName.commandNames).contains { command.contains($0) }
                return !(ours && command.contains(" hook "))
            }
            if hooks.isEmpty { return nil }
            group["hooks"] = hooks
            return group
        }
    }

    // MARK: - JSON の読み書き

    func readJSON(_ url: URL) throws -> [String: Any] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        if data.allSatisfy({ $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }) { return [:] }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure.unparseable(url.path)
        }
        return obj
    }

    func editJSON(_ url: URL, _ edit: (inout [String: Any]) -> Void) throws {
        var obj = try readJSON(url)
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            let stamp = Int(Date().timeIntervalSince1970)
            try? fm.copyItem(at: url, to: url.appendingPathExtension("bak-clipstash-\(stamp)"))
        } else {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        edit(&obj)
        let data = try JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys])
        try (data + Data("\n".utf8)).write(to: url, options: .atomic)
    }

    func shellQuote(_ s: String) -> String {
        s.contains(where: { " '\"$\\".contains($0) }) ? "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" : s
    }

    // MARK: - 既定の実装

    public static func runProcess(_ path: String, _ args: [String]) -> (Int32, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (-1, "\(error)") }
        let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        p.waitUntilExit()
        return (p.terminationStatus, out.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// GUI アプリには Homebrew などの PATH が通っていないので、よくある場所とログインシェルで探す。
    public static func findClaude() -> String? {
        let home = NSHomeDirectory()
        let candidates = ["\(home)/.local/bin/claude", "\(home)/.claude/local/claude", "/opt/homebrew/bin/claude",
                          "/usr/local/bin/claude", "\(home)/.npm-global/bin/claude"]
        if let found = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) { return found }
        let (code, out) = runProcess("/bin/zsh", ["-lc", "command -v claude"])
        let path = out.split(separator: "\n").last.map(String.init) ?? ""
        return code == 0 && FileManager.default.isExecutableFile(atPath: path) ? path : nil
    }
}
