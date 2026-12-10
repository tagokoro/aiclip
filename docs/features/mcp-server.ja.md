[English](mcp-server.md) | 日本語

# MCP サーバー

## 目的

AI ツールが履歴に保存するための入口です。AI ツールは `clipstash mcp` を子プロセスとして起動し、標準入出力で MCP（Model Context Protocol）のやりとりをします。

## 動き

### `initialize`

- 対応するプロトコルの版は `2025-06-18`、`2025-03-26`、`2024-11-05`。AI ツールが求めた版に対応していればそれを、なければ最新を返します。
- `instructions` に [保存の基準](saving-rules.ja.md) の全文（`Guidelines.instructions`）を入れます。

### ツール

| ツール | 内容 |
|---|---|
| `save_to_clipboard` | 1項目を保存する。`copy_now` が true ならシステムのクリップボードにも入れる |
| `list_clipboard` | AI の回答から保存した最近の項目の題と説明を返す（読み取りだけ） |

`save_to_clipboard` の入力:

| 項目 | 必須 | 内容 |
|---|---|---|
| `content` | ✓ | 貼る本文 |
| `title` | ✓ | 一覧に出す短い題 |
| `description` | ✓ | 一文の説明。最初の一文だけ残す |
| `destination` | ✓ | `terminal` / `file` / `browser` / `app` / `chat` / `other` |
| `destination_detail` | | 具体的な貼り付け先（例: 「GitHub → Settings → Secrets」） |
| `risk` | | `safe` / `modifies` / `destructive` |
| `placeholders` | | 置き換えが必要な文字列 |
| `step` | | 手順の何番目か（例: "2/3"） |
| `copy_now` | | 今すぐクリップボードにも入れるか（既定 false） |
| `language` | | コードの言語 |

## しくみ

- 1行に1つの JSON-RPC 2.0 のメッセージを読み、1行で返します。`id` のない通知には返しません。
- 秘密情報らしきもの（`Detect.looksSecret`: API キーの形、秘密鍵、`password=...` など）は保存せず、置き換え用の文字列にするよう AI にエラーで返します。
- `destination` が `terminal` で `language` が空なら、種類を「コマンド」にします。
- 保存は [履歴の保存](history-store.ja.md) の `Store.add` を通します。同じ中身があれば新しく足さずに先頭へ移します。
- 環境変数 `CLIPSTASH_NO_COPY` があると、クリップボードには入れません（評価でユーザーのクリップボードを守るため）。

## 設計判断

- **公式の Swift SDK を使わない**: Swift 6.1 以上が必要なため。使うのは `initialize`、`ping`、`tools/list`、`tools/call` だけなので、自前でも小さく済みます。
- **基準の全文は `instructions` に置く**: MCP に対応したどの AI ツールでも読まれるため。ツールの説明にも、いつ呼ぶかのきっかけを必ず書きます。ツールの一覧は毎回 AI に渡るので、`instructions` を読まない AI ツールにも届きます。
- **`copy_now` は既定で false**: AI が何件も保存するたびにユーザーのクリップボードが上書きされないようにするため。
- **`list_clipboard` は AI の回答から保存したもの（経路が `mcp` か `hook`）だけを返す**: 手でコピーしたものは中身の先頭行が題になり、パスワードや私的なメッセージが入りうるため。ここで返したものは AI の提供元に送られます。試作版から取り込んだものも、手でコピーしたものを含みうるので返しません。

## コード

- `Sources/ClipCore/MCPServer.swift`: プロトコルの処理とツール
- `Sources/ClipCore/Guidelines.swift`: `instructions` とツールの説明の文面
- `Sources/clipstash/main.swift`: `clipstash mcp` の入口とクリップボードへのコピー

## テスト

- `Tests/ClipCoreTests/MCPServerTests.swift`: `initialize` の応答、ツールの一覧、保存、秘密情報の拒否、説明を一文に揃えること、`list_clipboard` が手でコピーしたものを返さないこと
