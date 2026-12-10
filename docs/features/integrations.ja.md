[English](integrations.md) | 日本語

# AI ツールへの登録

## 目的

利用者が設定ファイルを手で書かなくても、AI ツールが ClipStash の MCP サーバー（と Claude Code のフック）を使えるようにします。オンボーディング、設定の「連携」、`clipstash install` / `uninstall` のどれからでも同じ処理を呼びます。

## 登録する場所

| 連携先 | 書き込む場所 | 内容 |
|---|---|---|
| Claude Code | `claude mcp add --scope user` と `~/.claude/settings.json` の `hooks` | MCP、SessionStart と Stop のフック |
| Claude Desktop | `~/Library/Application Support/Claude/claude_desktop_config.json` の `mcpServers` | MCP |
| Cursor | `~/.cursor/mcp.json` の `mcpServers` | MCP |
| VS Code | `~/Library/Application Support/Code/User/mcp.json` の `servers`（`type: stdio`） | MCP |

MCP のコマンドには、アプリに同梱した `clipstash` の絶対パスと引数 `mcp` を書きます。

## しくみ

- 既存の設定ファイルは JSON として読み、ClipStash の項目だけを足したり消したりします。ほかのサーバーやフックはそのまま残します。
- 書き換える前に、同じフォルダへ `<ファイル名>.bak-ClipStash-<時刻>` としてバックアップを取ります。
- JSON として読めないファイル（コメント入りなど）は書き換えず、手で追加するよう伝えます。
- Claude Code は `claude` コマンドで MCP を登録します。GUI のアプリには Homebrew などの PATH が通っていないので、よくある場所とログインシェルで `claude` を探します。
- フックは、コマンドに `clipstash` か以前の CLI 名（`PreviousName.commandNames`）と ` hook ` を含むものだけを入れ替えます。
- 登録状況は、Claude Code は `~/.claude.json`、ほかは各設定ファイルの中を見て判断します。
- オンボーディングでは、設定フォルダがあるツールに最初からチェックを入れます。

## 設計判断

- **バックアップを取ってから書く**: 利用者の設定ファイルを壊すと、AI ツール自体が動かなくなるため。
- **登録の解除で元に戻せる**: アプリを消す時に、AI ツールに壊れた登録を残さないため。
- **ユーザーのルールファイル（CLAUDE.md など）には書かない**: [保存の基準](saving-rules.ja.md#基準を-ai-に渡す経路) を参照。
- AI ツールの設定を書き換えるので、開発中に実際の HOME で試すのは避け、テストでは一時フォルダを HOME にします。

## コード

- `Sources/ClipCore/Integrations.swift`: 登録・解除・状態
- `Sources/clipstash/main.swift`: `install` / `uninstall` / `status`
- `Sources/ClipStashApp/SettingsView.swift`（連携）、`Sources/ClipStashApp/OnboardingView.swift`

## テスト

- `Tests/ClipCoreTests/IntegrationsTests.swift`: ほかの設定を残すこととバックアップ、ファイルがない時に作ること、VS Code の形、コメント入りの JSON を書き換えないこと、Claude Code の MCP とフック（ほかのフックを残す）、`claude` がない時、以前の名前の登録を置き換えること、状態の読み取り
