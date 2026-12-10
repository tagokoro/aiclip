[English](releasing.md) | 日本語

# リリース

メンテナー向けです。

## 配り方の方針

- GitHub Releases に DMG を置きます。DMG を開くと、アプリと Applications へのリンクが並び、ドラッグで入れられます。
- 今は Apple の Developer ID で署名・公証していません。代わりに**自己署名の証明書で毎回同じように署名**します。署名の要件（バンドル ID ＋ 証明書）が変わらないので、更新してもアクセシビリティの許可が残ります。
- 公証していないので、利用者は初回だけ「開発元を確認できない」の警告を越える必要があります。手順は README にあります。
- 自動更新は Sparkle 2 です。更新ファイルは Sparkle 独自の EdDSA 鍵で署名するので、Apple の署名がなくても改ざんを防げます。
- Homebrew の cask は、Developer ID の署名に切り替えてから対応します（公証していない cask の扱いが厳しいため）。

## 鍵（最初の一度だけ）

```bash
scripts/make-signing-keys.sh
```

`~/.clipstash-signing`（`CLIPSTASH_SIGNING_DIR` で変えられる）に次を作ります。既にあるものは作り直しません。

| ファイル | 用途 |
|---|---|
| `identity.p12` / `password` | アプリに署名する自己署名の証明書 |
| `sparkle-ed25519` | Sparkle の更新ファイルに署名する秘密鍵。公開鍵は `Resources/sparkle-public-key` に書き出す |

**どちらも必ず別の場所にバックアップします。** 証明書をなくすと利用者全員が許可を取り直すことになり、Sparkle の鍵をなくすと自動更新が届かなくなります。

## GitHub Secrets

`.github/workflows/release.yml` が使います。

| 名前 | 中身 |
|---|---|
| `SIGN_P12_BASE64` | `identity.p12` を base64 にしたもの |
| `SIGN_P12_PASSWORD` | `password` の中身 |
| `SPARKLE_ED_KEY` | `sparkle-ed25519` の中身 |

## リリースする

1. `v0.2.0` のようなタグを push します。
2. CI がテストし、署名した `ClipStash-<版>.dmg` と `appcast.xml` を作って GitHub Release に添付します。

手元で同じものを作るには:

```bash
VERSION=0.2.0 scripts/release.sh            # build/release/ に作る
VERSION=0.2.0 scripts/release.sh --publish  # GitHub Release も作る
```

## 自動更新のしくみ

- アプリは `https://github.com/tagokoro/clipstash/releases/latest/download/appcast.xml` を見ます（`bundle.sh` が `Info.plist` の `SUFeedURL` に書く）。
- appcast には今回の版だけを載せ、最新のリリースに添付します。
- リポジトリが公開されていないと、利用者のアプリから appcast を取りに行けません。

## スクリプト

| スクリプト | 内容 |
|---|---|
| `scripts/bundle.sh` | `build/ClipStash.app` を組み立てて署名する（universal、Sparkle と CLI の clipstash とアイコンを同梱、翻訳の表を作る） |
| `scripts/make-dmg.sh` | `build/ClipStash-<版>.dmg` を作る（`hdiutil`） |
| `scripts/release.sh` | DMG と appcast を作り、`--publish` で GitHub Release に添付する |
| `scripts/make-signing-keys.sh` | 証明書と Sparkle の鍵を作る |
| `scripts/make-icon.sh` | アイコンと README のロゴを SVG から書き出す（[組み立てとテスト](building-and-testing.ja.md#アイコンとロゴ)） |

`bundle.sh` は一時的なキーチェーンに証明書を読み込んで署名し、終わったらキーチェーンの検索リストを元に戻します。Sparkle の中の XPC サービスや Updater.app も同じ証明書で署名し直します。

## Developer ID に切り替える時

1. Apple Developer Program に登録します。
2. `SIGN_IDENTITY` に Developer ID の証明書の名前を渡して署名します（`bundle.sh` が対応済み）。
3. hardened runtime と公証（`notarytool`、`stapler`）を足します。
4. 署名の要件が変わるので、利用者は一度だけ許可を取り直すことになります。リリースノートで案内します。
