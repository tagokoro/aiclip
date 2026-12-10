[English](migration.md) | 日本語

# 以前の名前からの引き継ぎ

## 目的

アプリの名前を変えると、保存先のフォルダ、設定のドメイン（バンドル ID）、AI ツールに登録したサーバー名が変わります。以前の名前で使っていた人が、改名後の初回起動で履歴・設定・登録をそのまま使えるようにします。

## 以前の名前

以前の名前は `Sources/ClipCore/PreviousName.swift` にだけ置き、新しい順に並べます。ほかのコードに以前の名前を書きません。

| 種類 | 値（新しい順） |
|---|---|
| 履歴のフォルダ（`~/Library/Application Support` の下） | `aiclip`、`Paste Proxy`、`AI Clipboard` |
| 設定のドメイン | `com.aiclip.app`、`com.pasteproxy.app`、`com.aiclipboard.app` |
| MCP サーバー名 | `aiclip`、`pasteproxy`、`ai-clipboard` |
| 同梱していた CLI の名前（Claude Code のフックのコマンドに入っている） | `aiclip` |
| 最初の試作（Python 版）の保存先 | `~/.ai-clipboard` |

## 引き継ぐもの

| もの | いつ | どうするか |
|---|---|---|
| 履歴 | 保存先を初めて開く時（`Store.defaultDirectory`） | 新しいフォルダがなければ、以前のフォルダのうち最も新しい名前のものをフォルダごと移す |
| 設定 | アプリの設定を初めて読む時 | 以前のドメインの値を、新しい設定にまだない項目にだけ写す。新しい名前の値を優先する。一度だけ |
| AI ツールへの登録 | アプリの起動時 | 以前の名前で登録されたツールを、新しい名前で登録し直す（以前の登録は消す）。Claude Code のフックは、以前の CLI 名のコマンドも自分のものとして入れ替える |
| 試作版の履歴と呼び出すキー | アプリの初回起動時 | `history.jsonl` を取り込み、`config.json` の呼び出すキーを読む。`CLIPSTASH_HOME` がある時はしない |

バンドル ID が変わると macOS からは別のアプリに見えるので、アクセシビリティの許可は取り直しになります。

## 名前を変える時

1. `PreviousName` の各リストの先頭に、今の名前を足します（CLI の名前が変わる時は `commandNames` にも）。
2. 画面に出る名前、アプリ、CLI、MCP サーバー名、バンドル ID、環境変数、署名の鍵の置き場、リポジトリの名前を揃えます。
3. `docs/` と README の名前を直します。
4. `swift test` で引き継ぎのテストを確かめます。

名前に「Claude」は入れません（商標）。

## コード

- `Sources/ClipCore/PreviousName.swift`
- `Sources/ClipCore/Store.swift`（`defaultDirectory`、`importLegacyJSONL`）
- `Sources/ClipStashApp/Settings.swift`（`migrateLegacy`）、`Sources/ClipStashApp/AppDelegate.swift`（登録し直し）

## テスト

- `Tests/ClipCoreTests/PreviousNameTests.swift`: 最も新しいフォルダを一度だけ移すこと、古いフォルダしかない時、設定を上書きせずに写すこと
- `Tests/ClipCoreTests/IntegrationsTests.swift`: 以前の名前の登録とフックを置き換えること
