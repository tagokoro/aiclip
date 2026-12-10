[English](localization.md) | 日本語

# 翻訳

## 方針

- 画面の文字列は、ソースに日本語で書きます（原文は日本語）。英語の訳は `Resources/Localizable.xcstrings` にあります。
- 日本語でも英語でもない環境では英語で出します（`CFBundleDevelopmentRegion` が `en`）。
- CLI の出力は今は日本語だけです。

## 文字列の書き方

| 場所 | 書き方 |
|---|---|
| SwiftUI の `Text("…")`、`Button("…")` など | そのまま書けば訳される |
| AppKit の文字列、`ClipCore` で画面に出る文字列 | `String(localized: "…")` |
| 文字列を組み立てる時 | 部品に分けず、文ごとに `String(localized: "\(app) でコピーしたコマンド（\(n)行）")` のように書く。語順が言語で違うため |
| 画面に出さない文字列（ログ、識別子） | 訳さない |

## 文字列を足したり変えたりした時

```bash
scripts/sync-strings.sh
```

ソースから文字列を集めて `Resources/Localizable.xcstrings` に入れます。その後、新しい文字列の英語の訳を埋めます。

## アプリへの組み込み

`scripts/bundle.sh` がアプリを組み立てる時に作ります。

- 英語: `xcstringstool` で `.xcstrings` から `en.lproj` を作ります。
- 日本語: 原文（キー）をそのまま値にした表を、すべての文字列について `ja.lproj` に作ります。日本語の表に欠けた文字列があると、日本語の環境でも開発言語（英語）の表から引かれてしまうためです。

## 確かめ方

`-AppleLanguages '(en)'` または `'(ja)'` を付けてアプリを起動し、画面を見ます。
