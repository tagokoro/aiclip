# ClipStash

AI の回答から「ユーザーが手で持ち出すもの」を一文の説明付きで履歴に溜め、⌥V のポップアップで選んで貼る macOS アプリ。無料・オープンソースで一般配布する。

- 計画（承認済み）: `docs/plan.md`
- 進み具合と次の作業: `docs/HANDOFF.md`（作業を始める前に読む）

## 方針（ユーザーと決めたこと）

- macOS のみ。最初は Apple の署名なしの DMG で配り、自己署名の証明書で毎回同じように署名して、更新でアクセシビリティの許可が外れないようにする。利用者が増えたら Developer ID の署名と公証に切り替える。
- 連携先は Claude Code（MCP と Stop フック）、Claude Desktop、Cursor、VS Code（いずれも MCP）。
- AI が保存するのは「会話の外へ、ユーザーが手で持ち出して使うもの」だけ。基準の正本は `docs/saving-rules.md`、AI に渡す英語版は `Sources/ClipCore/Guidelines.swift`（MCP の instructions、ツールの説明、Claude Code の SessionStart フック）。基準を変えたら両方を揃え、`swift test` と `eval/run.sh`（有料、流す前にユーザーに確認）で測る。
- ユーザーの CLAUDE.md などのルールファイルは書き換えない。
- 説明（description）は短い一文。長いものは保存時に最初の一文だけ残す（`Text.oneSentence`）。
- ポップアップは「検索欄 / 概要を1行ずつ / 選んだ行だけ中身が広がる」の形。
- 呼び出すキーは設定画面で自由に変えられる（初期値 ⌥V）。
- 名前は `ClipStash`（2026-12-10 に決定）。画面に出る名前・アプリ（`ClipStash.app`）は `ClipStash`、CLI・MCP サーバー名は `clipstash`、バンドル ID は `com.clipstash.app`、環境変数は `CLIPSTASH_*`。「Claude」は入れない（商標）。
- 以前の名前「aiclip」「Paste Proxy」「AI Clipboard」の保存先・設定・登録名は `Sources/ClipCore/PreviousName.swift` にだけ置き、改名後の初回起動で引き継ぐのに使う。

## 構成

- `Sources/ClipCore`: モデル、SQLite ストア（WAL・trigram の全文検索）、判定ロジック（フック）、MCP サーバー、各ツールへの登録
- `Sources/clipstash`: CLI（`mcp` / `hook claude-code` / `install` / `uninstall` / `status` / `list` など）。アプリに同梱する
- `Sources/ClipStashApp`: メニューバー常駐アプリ（AppKit ＋ SwiftUI）
- `Resources/Localizable.xcstrings`: 画面の文字列の英語訳。`scripts/sync-strings.sh` でソースから集める
- `scripts/bundle.sh`: `build/ClipStash.app` を組み立てる（universal、Sparkle 同梱）。`--install` で `~/Applications` に置く
- `scripts/make-signing-keys.sh`: 署名の証明書と Sparkle の鍵を `~/.clipstash-signing` に一度だけ作る。`make-dmg.sh` / `release.sh`: DMG と appcast を作る
- `.github/workflows`: CI（テスト）とリリース（タグ v* で署名して GitHub Release へ）

## 開発の決まりごと

- 手元は Swift 5.10（Xcode 15.4）。MCP の公式 Swift SDK は 6.1 以上が必要なので使わず、自前で実装している。
- `swift test` で確認する。フックの判定は `Tests/ClipCoreTests/Scenarios/hook.json` のシナリオで測る（precision 0.9 / recall 0.8 以上）。
- テストで履歴を使う時は `CLIPSTASH_HOME` を一時フォルダにする。`Store(directory:readSettings: false)` で実際のアプリ設定を読まないようにする。
- pbcopy で日本語を扱う時は `LANG=en_US.UTF-8` を付ける。テストでクリップボードを使ったら元に戻す。
- ユーザーは画面を使いながら作業しているので、キーやマウスの操作を送る GUI の確認は避ける。見た目は `screencapture -l <ウィンドウ番号>` でウィンドウを指定して撮る。
- AI ツールの設定ファイルを書き換える操作（`clipstash install` など）は、ユーザーに確認してから行う。
- リポジトリは GitHub の tagokoro/clipstash（公開。2026-12-10 に tagokoro/aiclip から改名した。同じ日に、コミットの作者のメールアドレスを noreply に書き換えた履歴で作り直した。前のリポジトリは tagokoro/aiclip-old に非公開で残す）。コミットの作者は `168629596+tagokoro@users.noreply.github.com` にする（このリポジトリの git 設定に入れてある）。作り直す前の履歴（`c1e6253` など）から切ったブランチは push しない。コミット・push・公開（public への切り替え）は頼まれてから行う。
- 会話は日本語。
