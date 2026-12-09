#!/bin/sh
# ソースコードで使っている画面の文字列を Resources/Localizable.xcstrings に集める。
# 文字列を足したり変えたりした後に実行し、英語の訳を埋める。
set -e
cd "$(dirname "$0")/.."
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swift build --product AIClipboardApp -Xswiftc -emit-localized-strings -Xswiftc -emit-localized-strings-path -Xswiftc "$OUT"
[ -f Resources/Localizable.xcstrings ] || echo '{"sourceLanguage":"ja","strings":{},"version":"1.0"}' > Resources/Localizable.xcstrings
xcrun xcstringstool sync Resources/Localizable.xcstrings --stringsdata "$OUT"/*.stringsdata
echo "更新しました: Resources/Localizable.xcstrings"
