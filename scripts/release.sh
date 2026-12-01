#!/bin/sh
# リリースの成果物 (DMG と Sparkle の appcast.xml) を build/release/ に作る。
#   VERSION  必須 (例: 0.2.0)。タグは v$VERSION
#   SPARKLE_ED_KEY_FILE  Sparkle の秘密鍵。省略時は ~/.ai-clipboard-signing/sparkle-ed25519
#   --publish  GitHub Release v$VERSION を作って2つを添付する (公開リポジトリでないと、利用者のアプリから更新を取りに行けない)
set -e
MODE="$1"
cd "$(dirname "$0")/.."
[ -n "$VERSION" ] || { echo "VERSION を指定してください (例: VERSION=0.2.0 $0)" >&2; exit 1; }
export VERSION
KEY="${SPARKLE_ED_KEY_FILE:-${AICLIP_SIGNING_DIR:-$HOME/.ai-clipboard-signing}/sparkle-ed25519}"
[ -f "$KEY" ] || { echo "Sparkle の鍵がありません: $KEY (scripts/make-signing-keys.sh で作る)" >&2; exit 1; }
REPO="tagokoro/ai-clipboard"

scripts/make-dmg.sh
OUT="build/release"
rm -rf "$OUT"
mkdir -p "$OUT"
cp "build/AI-Clipboard-$VERSION.dmg" "$OUT/"
# appcast には今回の版だけを載せる。最新のリリースに添付し、アプリは releases/latest/download/appcast.xml を見る
.build/artifacts/sparkle/Sparkle/bin/generate_appcast --ed-key-file "$KEY" --maximum-deltas 0 \
  --download-url-prefix "https://github.com/$REPO/releases/download/v$VERSION/" -o "$OUT/appcast.xml" "$OUT"
echo "作りました: $OUT/AI-Clipboard-$VERSION.dmg, $OUT/appcast.xml"

if [ "$MODE" = "--publish" ]; then
  gh release create "v$VERSION" -R "$REPO" --title "AI Clipboard $VERSION" --generate-notes \
    "$OUT/AI-Clipboard-$VERSION.dmg" "$OUT/appcast.xml"
fi
