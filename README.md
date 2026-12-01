# AI Clipboard

AI の回答から「あなたが手で持ち出すもの」（自分で実行するコマンド、他のアプリに貼る設定、送る文面）を、**一文の説明付き**で履歴に溜めておき、貼り付けたい場所で ⌥V を押して選んで貼れる macOS アプリです。

- AI（Claude Code / Claude Desktop / Cursor / VS Code）が MCP で、説明・貼り付け先・危険度を付けて保存します
- 手で ⌘C したものも、コピー元のアプリ名付きで履歴に入ります（パスワード管理アプリと秘密情報は除外）
- ⌥V で文字入力位置のそばに一覧が出て、選んだ行だけ中身が広がります。Enter で元のアプリに貼り付けます

データは手元の `~/Library/Application Support/AI Clipboard/history.sqlite` にだけ保存し、外部には送りません。

## 組み立てと起動（開発中）

```bash
./scripts/bundle.sh            # build/AI Clipboard.app を作る
./scripts/bundle.sh --install  # ~/Applications に置く
open ~/Applications/"AI Clipboard.app"
```

初回はオンボーディングが開き、アクセシビリティの許可、呼び出すキー、AI ツールとの接続を順に設定します。あとからメニューバーのアイコン →「設定…」で変えられます。

## コマンドラインの aiclip

アプリに同梱されています（`AI Clipboard.app/Contents/MacOS/aiclip`）。

| コマンド | 内容 |
|---|---|
| `aiclip install <claude-code\|claude-desktop\|cursor\|vscode\|all>` | AI ツールに登録する。設定ファイルは書き換える前にバックアップを取る |
| `aiclip uninstall <…>` | 登録を解除する |
| `aiclip status` | 登録状況 |
| `aiclip list [検索語]` / `show N` / `copy N` | 履歴を見る・コピーする |
| `aiclip guidelines` | AI に渡している「いつ保存するか」の基準 |
| `aiclip mcp` / `aiclip hook claude-code` | AI ツールから呼ばれる（直接使うことはない） |

## AI がいつ保存するか

「会話の外へ、あなたが手で持ち出して使うもの」だけを保存します。AI が自分でファイルに書いたコードや実行済みのコマンド、例示、ログ、秘密情報は保存しません。全文は `aiclip guidelines` で見られます（`Sources/ClipCore/Guidelines.swift`）。

## 開発

```bash
swift build
swift test   # ストア、MCP、フックの判定 (Tests/ClipCoreTests/Scenarios/hook.json)、連携設定
```

`legacy/` は最初の試作（Python 版）です。
