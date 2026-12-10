# ClipStash

[English](README.md) | 日本語

AI の回答から「あなたが手で持ち出すもの」（自分で実行するコマンド、他のアプリに貼る設定、送る文面）を、**一文の説明付き**で履歴に溜めておき、貼り付けたい場所で ⌥V を押して選んで貼れる macOS アプリです。

- AI（Claude Code / Claude Desktop / Cursor / VS Code）が MCP で、説明・貼り付け先・危険度を付けて保存します
- 手で ⌘C したものも、コピー元のアプリ名付きで履歴に入ります（パスワード管理アプリと秘密情報は除外）
- ⌥V で文字入力位置のそばに一覧が出て、選んだ行だけ中身が広がります。Enter で元のアプリに貼り付けます

<img src="docs/images/picker-ja.png" width="560" alt="⌥V のポップアップ。一文の説明が並び、選んだ行だけ中身が広がる">

## インストール

対応 OS は macOS 13 以降です（Apple シリコンと Intel の両方）。

1. [Releases](https://github.com/tagokoro/clipstash/releases/latest) から `ClipStash-<バージョン>.dmg` をダウンロードします。
2. DMG を開き、ClipStash を Applications フォルダにドラッグします。
3. 初めて開く時は「開発元を確認できない」と止められます。Apple の公証を受けていないためで、次のどれかで開けます。
   - **macOS 15 以降**: 一度開こうとして止められた後、「システム設定 → プライバシーとセキュリティ」の下の方にある「このまま開く」を押します。
   - **macOS 13・14**: Finder で Control キーを押しながらアプリをクリックし、「開く」を選びます。
   - **ターミナルを使う場合**: `xattr -dr com.apple.quarantine "/Applications/ClipStash.app"`

初回はオンボーディングが開き、アクセシビリティの許可、呼び出すキー、AI ツールとの接続を順に設定します。あとからメニューバーのアイコン →「設定…」で変えられます。

<img src="docs/images/onboarding-ja.png" width="480" alt="オンボーディングの最初の画面（アクセシビリティの許可）">

### 更新

新しい版は自動で確認します（[Sparkle](https://sparkle-project.org)）。メニューバーのアイコン →「アップデートを確認…」でも確認できます。更新ファイルは EdDSA の鍵で署名してあり、アプリは毎回同じ証明書で署名しているので、更新してもアクセシビリティの許可は外れません。

## プライバシー

- 履歴は手元の `~/Library/Application Support/ClipStash/history.sqlite` にだけ保存します。
- 利用状況などの情報は送りません。外へ出る通信は、更新の確認で GitHub の appcast.xml を取りに行くことだけです。
- パスワード管理アプリが「記録しない」と印を付けたコピーと、API キーやパスワードらしき内容は記録しません。

## 組み立てと起動（開発中）

```bash
./scripts/bundle.sh            # build/ClipStash.app を作る
./scripts/bundle.sh --install  # ~/Applications に置く
open ~/Applications/"ClipStash.app"
```

## コマンドラインの clipstash

アプリに同梱されています（`ClipStash.app/Contents/MacOS/clipstash`）。

| コマンド | 内容 |
|---|---|
| `clipstash install <claude-code\|claude-desktop\|cursor\|vscode\|all>` | AI ツールに登録する。設定ファイルは書き換える前にバックアップを取る |
| `clipstash uninstall <…>` | 登録を解除する |
| `clipstash status` | 登録状況 |
| `clipstash list [検索語]` / `show N` / `copy N` | 履歴を見る・コピーする |
| `clipstash guidelines` | AI に渡している「いつ保存するか」の基準 |
| `clipstash mcp` / `clipstash hook claude-code` | AI ツールから呼ばれる（直接使うことはない） |

## AI がいつ保存するか

「会話の外へ、あなたが手で持ち出して使うもの」だけを保存します。AI が自分でファイルに書いたコードや実行済みのコマンド、例示、ログ、秘密情報は保存しません。全文は `clipstash guidelines` で見られます（`Sources/ClipCore/Guidelines.swift`）。

## 開発

```bash
swift build
swift test   # ストア、MCP、フックの判定 (Tests/ClipCoreTests/Scenarios/hook.json)、連携設定
```

画面の文字列を足したり変えたりしたら、`scripts/sync-strings.sh` で `Resources/Localizable.xcstrings` に集め、英語の訳を埋めます。

## リリース（メンテナー向け）

1. 最初の一度だけ `scripts/make-signing-keys.sh` で、アプリに署名する自己署名の証明書と、Sparkle の鍵を作ります（`~/.clipstash-signing`）。なくすと利用者の許可や自動更新に響くので、別の場所にもバックアップします。
2. GitHub の Secrets に `SIGN_P12_BASE64`・`SIGN_P12_PASSWORD`・`SPARKLE_ED_KEY` を登録します（`.github/workflows/release.yml` を参照）。
3. `v0.2.0` のようなタグを push すると、CI が署名した DMG と appcast.xml を GitHub Release に添付します。手元では `VERSION=0.2.0 scripts/release.sh` で同じものを `build/release/` に作れます。
