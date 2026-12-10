[English](history-store.md) | 日本語

# 履歴の保存

## 目的

MCP・フック・クリップボードの監視から来た項目を1か所に保存し、ポップアップ・履歴ウィンドウ・CLI から読めるようにします。

## 保存先

- `~/Library/Application Support/ClipStash/history.sqlite`
- 環境変数 `CLIPSTASH_HOME` があれば、そのフォルダを使います（テストと評価で、利用者の本物の履歴に触れないため）。

## 1項目の形（`ClipItem`）

| 項目 | 内容 |
|---|---|
| `id` | 作った時刻（ミリ秒）＋ハッシュの先頭6文字 |
| `title` / `description` | 一覧に出す題と一文の説明 |
| `content` | 貼る本文 |
| `language` / `kind` | コードの言語と種類（`command` / `code` / `text`） |
| `source` | 来た経路: `mcp` / `hook` / `watch` / `imported` |
| `prompt` | その時のユーザーの依頼（フックが入れる。検索に使う） |
| `destination` / `destination_detail` / `risk` / `placeholders` / `step` | [MCP サーバー](mcp-server.ja.md) の入力と同じ |
| `pinned` | ピン留め |
| `hash` | 前後の空白を除いた中身のハッシュ（FNV-1a 64bit）。重複の判定に使う |

## しくみ

### 複数のプロセスから読み書きする

アプリと、AI ツールが起動する CLI（MCP・フック）が同時に書き込みます。そのため SQLite を WAL モードで開き、待ち時間を5秒にしています。書き込んだら `notify_post("com.clipstash.changed")` で知らせ、アプリは受け取って画面を更新します。

### 重複

同じ中身（ハッシュが同じ）が既にあれば、新しく足さずに先頭へ移します。説明は次の順で上書きします。

- AI が MCP で付けた説明は、フックや監視の自動の説明で上書きしない
- 自動の説明は、AI の説明で上書きする

### 検索

- 題・説明・中身・依頼を FTS5 の全文検索で探します。日本語は単語の区切りがないので、trigram（3文字ずつ）で索引を作ります。
- trigram は3文字未満を探せないので、2文字以下の検索は `LIKE` で探します。
- 並び順はピン留めが先、その中で新しい順です。経路（`source`）で絞れます（MCP サーバーと CLI に手でコピーしたものを出さないために使う）。

### 上限と保存期間

- 件数の上限（既定 500）と保存期間（既定は無期限）を超えたものを、追加のたびに消します。ピン留めは消さず、上限にも数えません。
- 手でコピーしたもの（`source: watch`）には、別に短い保存期間があります（`watchRetentionHours`、既定24時間。0 なら全体の期間に合わせる）。手でコピーしたものはその場で貼ることが多く、AI が保存したものほど長く残す必要がないためです。
- 何も追加されない間も手でコピーしたものを残さないよう、アプリは起動時と1時間ごとにも期限切れのものを消します。
- 上限と期間はアプリの設定（`com.clipstash.app` の UserDefaults）にあり、CLI も同じ値を読みます。`Store(readSettings: false)` にすると読みません（テスト用）。

### 貼った項目を上に出す

ポップアップで選んだ項目は、作った時刻を今にして先頭へ移します。

## 設計判断

- **SQLite を使う**: 試作版の JSONL は複数のプロセスが書き換えると壊れる恐れがありました。SQLite は macOS に入っていて、依存も増えません。
- **ハッシュは FNV-1a**: 重複の判定にだけ使うので、暗号用のハッシュは要りません。

## コード

- `Sources/ClipCore/ClipItem.swift`: モデルとハッシュ
- `Sources/ClipCore/Store.swift`: スキーマ、追加・検索・削除・上限
- `Sources/ClipCore/Detect.swift`: 言語・種類・秘密情報の推定、`Text`（一文に揃えるなど）

## テスト

- `Tests/ClipCoreTests/StoreTests.swift`: 追加と一覧、重複と説明の優先順位、上限と期間（ピン留めを残す、手でコピーしたものだけ短く消す）、日本語と短い語の検索、経路での絞り込み、検索索引との同期、2つの接続からの同時書き込み、試作版の取り込み
- `Tests/ClipCoreTests/TextTests.swift`: 文の分け方、一文への切り詰め、言語の推定
