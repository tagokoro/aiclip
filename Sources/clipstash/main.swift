import AppKit
import ClipCore

let usage = """
clipstash — AI の回答から持ち出すものを履歴に溜めるアプリ ClipStash のコマンドラインツール

  clipstash mcp                  MCP サーバー (stdio) として動く
  clipstash hook claude-code     Claude Code の Stop フックとして動く (標準入力にフックの JSON)
  clipstash hook session-start   Claude Code の SessionStart フックとして、保存の基準の要約を出す
  clipstash list [検索語]         AI が保存した履歴を一覧表示 (手でコピーしたものは出さない)
  clipstash show <番号>           説明と中身を表示 (1 が最新)
  clipstash copy <番号>           クリップボードにコピー
  clipstash import-legacy [path] 試作版の history.jsonl を取り込む (既定は試作版の保存先)
  clipstash install <連携先|all>  AI ツールに登録する (claude-code / claude-desktop / cursor / vscode)
  clipstash uninstall <連携先|all> 登録を解除する
  clipstash status               各 AI ツールへの登録状況を表示
  clipstash guidelines           AI 向けの保存基準を表示
"""

func copyToClipboard(_ text: String) -> Bool {
    // 評価 (eval/run.sh) の時は、ユーザーのクリップボードを上書きしない
    if ProcessInfo.processInfo.environment["CLIPSTASH_NO_COPY"] != nil { return true }
    let pb = NSPasteboard.general
    pb.clearContents()
    return pb.setString(text, forType: .string)
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func openStore() -> Store {
    do { return try Store() } catch { fail("履歴を開けませんでした: \(error)") }
}

/// AI が保存したものだけを出す。この CLI は AI ツールからも実行できるので、手でコピーしたものは見せない。
func pick(_ store: Store, _ arg: String?) -> ClipItem {
    let items = (try? store.items(sources: ClipItem.Source.fromAI)) ?? []
    guard let n = arg.flatMap(Int.init), (1...items.count).contains(n) else {
        fail("番号は 1〜\(items.count) で指定してください")
    }
    return items[n - 1]
}

func runHook() {
    let input = FileHandle.standardInput.readDataToEndOfFile()
    guard let obj = try? JSONSerialization.jsonObject(with: input) as? [String: Any],
          obj["stop_hook_active"] as? Bool != true,
          let path = obj["transcript_path"] as? String,
          let transcript = try? String(contentsOfFile: path, encoding: .utf8) else { return }
    let turn = HookExtractor.lastTurn(transcript: transcript)
    let store = openStore()
    // AI がこのターンで自分で保存していれば、AI の判断を優先して何もしない
    if let since = turn.promptTime, (try? store.count(source: .mcp, since: since)) ?? 0 > 0 { return }
    let prompt = Text.truncate(Text.plain(turn.prompt), 200)
    for c in HookExtractor.candidates(in: turn) {
        _ = try? store.add(ClipItem(content: c.content, title: c.title, description: c.description, language: c.language,
                                    source: .hook, prompt: prompt, destination: c.destination))
    }
}

func integrations() -> Integrations {
    // MCP の設定には、このコマンド自身の絶対パスを書く (アプリに同梱された clipstash を指す)
    let path = Bundle.main.executableURL?.resolvingSymlinksInPath().path ?? CommandLine.arguments[0]
    return Integrations(clipstashPath: path)
}

func clients(_ arg: String?) -> [Integrations.Client] {
    if arg == "all" { return Integrations.Client.allCases }
    guard let arg, let client = Integrations.Client(rawValue: arg) else {
        fail("連携先を指定してください: " + (Integrations.Client.allCases.map(\.rawValue) + ["all"]).joined(separator: " / "))
    }
    return [client]
}

let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "mcp":
    MCPServer(store: openStore(), copy: copyToClipboard).run()
case "hook":
    if args.dropFirst().first == "session-start" {
        print(Guidelines.sessionReminder)
    } else {
        runHook()
    }
case "list", nil:
    let items = (try? openStore().items(search: args.dropFirst().joined(separator: " "), limit: 30,
                                        sources: ClipItem.Source.fromAI)) ?? []
    for (i, it) in items.enumerated() {
        print(String(format: "%3d %@ [%@] %@", i + 1, it.pinned ? "★" : " ", it.language.isEmpty ? it.kind : it.language, it.title))
        if !it.description.isEmpty { print("       " + Text.truncate(it.description, 100)) }
    }
case "show":
    let it = pick(openStore(), args.dropFirst().first)
    print("# \(it.title)\n\(it.description)\n" + String(repeating: "-", count: 60) + "\n\(it.content)")
case "copy":
    let it = pick(openStore(), args.dropFirst().first)
    print(copyToClipboard(it.content) ? "コピーしました: \(it.title)" : "コピーに失敗しました")
case "import-legacy":
    let path = args.dropFirst().first ?? (NSHomeDirectory() + "/\(PreviousName.prototypeDirectory)/history.jsonl")
    do { print("\(try openStore().importLegacyJSONL(URL(fileURLWithPath: path))) 件を取り込みました") }
    catch { fail("取り込みに失敗しました: \(error)") }
case "install", "uninstall":
    let integ = integrations()
    var failed = false
    for client in clients(args.dropFirst().first) {
        do {
            try args[0] == "install" ? integ.install(client) : integ.uninstall(client)
            print("\(client.displayName): \(args[0] == "install" ? "登録しました" : "解除しました")")
        } catch {
            failed = true
            print("\(client.displayName): \(error)")
        }
    }
    if failed { exit(1) }
case "status":
    let integ = integrations()
    for client in Integrations.Client.allCases {
        print("\(client.displayName): \(integ.isInstalled(client) ? "登録済み" : "未登録")")
    }
case "guidelines":
    print(Guidelines.instructions)
case "-h", "--help", "help":
    print(usage)
default:
    fail(usage)
}
