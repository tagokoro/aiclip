[English](building-and-testing.md) | 日本語

# 組み立てとテスト

## 必要なもの

- macOS 13 以降
- Swift 5.10（Xcode 15.4）以降。MCP の公式 Swift SDK（Swift 6.1 以上が必要）は使わず、自前で実装しています。新しい言語機能を使う時は Swift 5.10 でビルドできるか確かめます。
- 依存するパッケージは Sparkle だけです。

## 組み立て

```bash
swift build                    # ClipCore・clipstash・ClipStashApp
./scripts/bundle.sh            # build/ClipStash.app を作る（universal、Sparkle と clipstash を同梱）
./scripts/bundle.sh --install  # ~/Applications に置く（動いていれば終了してから置き換える）
```

`bundle.sh` は署名の証明書（`~/.clipstash-signing`）があればそれで、なければアドホック署名します。アドホック署名だと組み立てるたびに署名の要件が変わるので、アクセシビリティの許可を取り直すことになります。詳しくは [リリース](releasing.ja.md)。

## テスト

```bash
swift test
```

| テスト | 確かめること |
|---|---|
| `StoreTests` | 履歴の保存、重複、検索、上限、同時書き込み |
| `MCPServerTests` | MCP のやりとりとツール |
| `HookScenarioTests` | Stop フックの判定。`Scenarios/hook.json` 全体で precision 0.9・recall 0.8 以上 |
| `IntegrationsTests` | AI ツールへの登録と解除 |
| `PreviousNameTests` | 以前の名前からの引き継ぎ |
| `TextTests` | 一文への切り詰め、言語の推定 |

CI（`.github/workflows/ci.yml`）は PR と main への push ごとに `swift test` と `scripts/bundle.sh` を回します。

### テストを書く時の決まり

- 履歴を使う時は、`CLIPSTASH_HOME` か `Store(directory:)` で一時フォルダを使います。`Store(directory:readSettings: false)` にして、実際のアプリの設定（件数の上限など）を読まないようにします。
- AI ツールの設定を書き換える処理は、一時フォルダを HOME にして試します（`Integrations(home:)`）。
- システムのクリップボードを使ったら、元の内容に戻します。
- `pbcopy` / `pbpaste` で日本語を扱う時は `LANG=en_US.UTF-8` を付けます。付けないと文字化けします。
- フックの判定を変える時は、先に `Scenarios/hook.json` にシナリオを足します。

## 開発中にアプリを動かす

実際の履歴や AI ツールの設定に触れないよう、一時フォルダを使います。

```bash
CLIPSTASH_HOME="$(mktemp -d)" build/ClipStash.app/Contents/MacOS/ClipStashApp --show-picker
```

- アプリの起動は、以前の名前で登録された AI ツールを登録し直します。自分の環境で試す時はこの点に気を付けます。
- `clipstash install` / `uninstall` は実際の AI ツールの設定ファイルを書き換えます。
- 起動の引数は [アプリの画面](../features/app-windows.ja.md#起動の引数開発用) を見てください。

## 手で確かめること

画面の部分には自動テストがないので、変えたら次を確かめます。

- 呼び出すキーでポップアップが開き、↑↓・検索・Enter・⌘Enter・esc が効く
- TextEdit・ブラウザ・エディタなどで、Enter で貼れる（アクセシビリティを許可した状態）
- 文字入力位置のそばに出る
- 設定で呼び出すキーを変えると、再起動せずに効く
- パスワード管理アプリでコピーしたものが記録されない

## スクリーンショット

README と docs の画像（`docs/images/`）は、サンプルの履歴を入れた一時的な `CLIPSTASH_HOME` でアプリを起動し、ウィンドウを指定して撮ります。

```bash
screencapture -o -l <ウィンドウ番号> docs/images/picker-ja.png
```

ポップアップは前面から外れると閉じるので、出たらすぐ撮ります。英語版は `-AppleLanguages '(en)'` を付けて起動します。

## アイコンとロゴ

元の絵は `Resources/brand/` の SVG です。

| ファイル | 使う所 |
|---|---|
| `icon.svg` | アプリのアイコン |
| `logo.svg` | README の見出し（アイコン＋文字） |
| `menubar.svg` | メニューバーのアイコン（テンプレート画像。`icon.svg` のカードだけを1色で描き、留め具と行を抜いたもの） |
| `wordmark.svg` | 文字だけのロゴ（今は使っていない） |
| `icon-mono.svg` | アイコンの暗い単色版（今は使っていない） |

SVG を変えたら `scripts/make-icon.sh` を実行し、書き出した `Resources/AppIcon.icns`、`Resources/MenuBarIcon.png`（と `@2x`）、`docs/images/logo.png` もコミットします。`rsvg-convert` と `magick` が要ります（`brew install librsvg imagemagick`）。CI では作らず、`bundle.sh` はコミット済みのものをアプリに入れます。

- アイコンは、macOS のアイコンの決まりに合わせて、角丸の板を 1024 の中の 824 の大きさにして書き出します。
- メニューバーのアイコンは PNG にします。PDF にすると、rsvg が書くマスクを macOS が描けず、何も出ないためです。
- README のロゴは PNG にします。SVG の文字は見る人の端末のフォントで描かれ、Mac 以外では形が変わるためです。
