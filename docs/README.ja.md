[English](README.md) | 日本語

# ClipStash 開発者向けドキュメント

アプリの入れ方と使い方は [README](../README.ja.md) を見てください。

## 全体像

- [全体の設計](architecture.ja.md): 部品の分け方、データの流れ、大きな設計判断

## 機能

| 文書 | 内容 |
|---|---|
| [保存の基準](features/saving-rules.ja.md) | AI が何を保存し、何を保存しないか（`Guidelines.swift` の正本） |
| [MCP サーバー](features/mcp-server.ja.md) | `clipstash mcp`。`save_to_clipboard` と `list_clipboard` のツール |
| [Claude Code のフック](features/claude-code-hooks.ja.md) | SessionStart（基準を渡す）と Stop（AI が保存し忘れたものを拾う） |
| [履歴の保存](features/history-store.ja.md) | SQLite の保存先、重複、検索、上限、プロセス間での共有 |
| [ポップアップ](features/picker.ja.md) | ⌥V のポップアップ、呼び出すキー、前面のアプリへの貼り付け |
| [クリップボードの監視](features/clipboard-watcher.ja.md) | 手でコピーしたものを記録する |
| [AI ツールへの登録](features/integrations.ja.md) | Claude Code・Claude Desktop・Cursor・VS Code への登録と解除 |
| [アプリの画面](features/app-windows.ja.md) | メニューバー、履歴ウィンドウ、設定、オンボーディング、アップデート |
| [以前の名前からの引き継ぎ](features/migration.ja.md) | 改名後に履歴・設定・登録を引き継ぐ |

## 開発

| 文書 | 内容 |
|---|---|
| [組み立てとテスト](development/building-and-testing.ja.md) | 必要なもの、アプリの組み立て、テスト、手で確かめること |
| [保存の基準の評価](development/evaluation.ja.md) | `eval/run.sh` で AI を測る |
| [翻訳](development/localization.ja.md) | 画面の文字列の日本語と英語 |
| [リリース](development/releasing.ja.md) | 署名、DMG、Sparkle、CI |
| [ドキュメントの決まりごと](development/documentation.ja.md) | 文書の置き場所と書き方 |
