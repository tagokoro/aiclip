#!/bin/sh
# 配布用の DMG を build/ に作る。開くとアプリと Applications へのリンクが並び、ドラッグで入れられる。
#   VERSION  バージョン (既定 0.1.0)。署名は bundle.sh と同じ
set -e
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
export VERSION
scripts/bundle.sh

DMG="build/AI-Clipboard-$VERSION.dmg"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "build/AI Clipboard.app" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname "AI Clipboard" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"
echo "作りました: $DMG"
