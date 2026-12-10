[English](architecture.md) | 日本語

# 全体の設計

## 目的

AI の回答のうち「ユーザーが会話の外へ手で持ち出すもの」（自分で実行するコマンド、Web コンソールに貼る値、送る文章など）を、一文の説明付きで履歴に溜めます。ユーザーは ⌥V のポップアップで説明を見て選び、今いるアプリに貼ります。

AI はファイルの編集やコマンドの実行を自分でできるので、クリップボードが要るのは AI が手を出せない場所へ渡す時だけです。何を保存するかの基準は [保存の基準](features/saving-rules.ja.md) にあります。

## 部品

Swift Package 1つで、3つのターゲットに分かれています。

| ターゲット | 種類 | 役割 |
|---|---|---|
| `ClipCore` | ライブラリ | 履歴のモデルと保存（SQLite）、MCP サーバー、フックの判定、AI ツールへの登録、AI に渡す基準の文面。画面を持たない |
| `clipstash` | CLI | AI ツールから起動される入口（`mcp`、`hook`）と、人が使うコマンド（`install`、`list` など）。アプリに同梱する |
| `ClipStashApp` | メニューバー常駐アプリ | ポップアップ、呼び出すキー、クリップボードの監視、履歴ウィンドウ、設定、オンボーディング、自動更新 |

配布物は `ClipStash.app` 1つです。CLI は `ClipStash.app/Contents/MacOS/clipstash` に入っていて、AI ツールの設定にはこの絶対パスを書きます。利用者が別に何かを入れる必要はありません。

## データの流れ

```
 AI ツール (Claude Code / Claude Desktop / Cursor / VS Code)
   │ stdio (MCP)                      │ Claude Code のフック
   ▼                                  ▼
 clipstash mcp                        clipstash hook session-start  … 基準の要約を AI に渡す
   save_to_clipboard                clipstash hook claude-code    … 保存し忘れを拾う
   │                                  │
   └──────────────┬───────────────────┘
                  ▼
   ~/Library/Application Support/ClipStash/history.sqlite  (WAL)
                  │  notify_post("com.clipstash.changed")
                  ▼
 ClipStashApp ── ⌥V ──▶ ポップアップ ── Enter ──▶ クリップボード ＋ ⌘V を前面のアプリへ
   ▲
   └── クリップボードの監視（手でコピーしたもの）
```

- 書き込むのは CLI（AI ツールが起動する）とアプリの2種類のプロセスです。SQLite の WAL モードで同時に読み書きします。
- CLI が書き込んだら Darwin の通知（`notify_post`）でアプリに知らせ、履歴ウィンドウを更新します。
- 履歴の1項目は、どこから来ても同じ形（`ClipItem`）です。来た経路は `source` に残します: `mcp`（AI が保存）、`hook`（フックが自動で保存）、`watch`（手でコピー）、`imported`（試作版から取り込み）。

## 大きな設計判断

| 判断 | 理由 |
|---|---|
| macOS のみ、Swift で書く | 文字入力位置の取得、⌘V の送信、全体で効くショートカットに macOS の API が要る |
| MCP を自前で実装する | 公式の Swift SDK は Swift 6.1 以上が必要で、Swift 5.10 でもビルドできるようにしたい。使うのは stdio の JSON-RPC の一部だけなので小さく済む |
| 保存の判断は AI に任せ、フックは補助 | 何を持ち出すかは文脈で決まるので、AI の判断を優先する。フックは AI が呼び忘れた時だけ、迷ったら保存しない側で働く |
| ユーザーの CLAUDE.md などのルールファイルは書き換えない | 配布するアプリが利用者のルールに手を入れるのは押し付けになる。基準は MCP の `instructions`、ツールの説明、Claude Code の SessionStart フックで渡す |
| 履歴は手元だけに置く | 履歴にはコマンドや下書きが入る。送らなくても機能は成り立つ。ネットワークに出るのはアップデートの確認だけ |
| 手でコピーしたものは MCP で AI に返さない。履歴は暗号化しない | 手でコピーしたものについてのセキュリティ要件はこれだけ。履歴の守りは、よくあるクリップボード管理アプリと同じ程度にとどめる（[クリップボード監視](features/clipboard-watcher.ja.md#設計判断)） |
| 説明は短い一文 | ポップアップで一覧するため。長く書かれても保存時に最初の一文だけ残す |
| 自己署名の証明書で毎回同じように署名する | 署名の要件が変わらなければ、更新してもアクセシビリティの許可が外れない。Apple の Developer ID は利用者が増えてから |
| 名前に「Claude」を入れない | 商標のため |

## 対応環境

- macOS 13 以降、Apple シリコンと Intel（universal）
- 開発: Swift 5.10（Xcode 15.4）以降

## 機能ごとの文書

[ドキュメントの一覧](README.ja.md#機能) を見てください。
