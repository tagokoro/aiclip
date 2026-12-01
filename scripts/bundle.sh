#!/bin/sh
# AI Clipboard.app を build/ に組み立てる。aiclip (MCP・フック用の CLI) を同梱する。
#   --install  ~/Applications に置く (動いていれば終了してから置き換える)
#   SIGN_IDENTITY  署名に使う証明書の名前 (Developer ID に切り替えた時用)
#   SIGN_P12 / SIGN_P12_PASSWORD  自己署名の証明書。省略時は ~/.ai-clipboard-signing のもの、それもなければアドホック署名
set -e
MODE="$1" # 署名の途中で set -- を使うので、先に取っておく
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
APP="build/AI Clipboard.app"
# 自動更新の情報。GitHub Releases の最新のリリースに appcast.xml を添付する
FEED_URL="${FEED_URL:-https://github.com/tagokoro/ai-clipboard/releases/latest/download/appcast.xml}"

# Apple シリコンと Intel の両方で動くようにする
BUILD="swift build -c release --arch arm64 --arch x86_64"
$BUILD --product AIClipboardApp
$BUILD --product aiclip
BIN="$($BUILD --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN/AIClipboardApp" "$APP/Contents/MacOS/AIClipboard"
cp "$BIN/aiclip" "$APP/Contents/MacOS/aiclip"
ditto "$BIN/Frameworks/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
# 画面の文字列。英語は訳から作る。日本語は原文 (キー) をそのまま値にした表を作る。
# 日本語の表に無い文字列は開発言語 (英語) の表から引かれてしまうので、全部の文字列を入れておく
xcrun xcstringstool compile Resources/Localizable.xcstrings -o "$APP/Contents/Resources"
mkdir -p "$APP/Contents/Resources/ja.lproj"
python3 -c 'import json, sys; json.dump({k: k for k in json.load(open(sys.argv[1]))["strings"]}, sys.stdout, ensure_ascii=False)' \
  Resources/Localizable.xcstrings > "$APP/Contents/Resources/ja.lproj/Localizable.json"
plutil -convert binary1 "$APP/Contents/Resources/ja.lproj/Localizable.json" -o "$APP/Contents/Resources/ja.lproj/Localizable.strings"
rm "$APP/Contents/Resources/ja.lproj/Localizable.json"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.aiclipboard.app</string>
  <key>CFBundleName</key><string>AI Clipboard</string>
  <key>CFBundleDisplayName</key><string>AI Clipboard</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>ja</string></array>
  <key>CFBundleExecutable</key><string>AIClipboard</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>SUFeedURL</key><string>$FEED_URL</string>
  <key>SUPublicEDKey</key><string>$(cat Resources/sparkle-public-key)</string>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict></plist>
EOF

# 署名に使う証明書。SIGN_IDENTITY があればそれ (Developer ID に切り替えた時用)、
# 自己署名の証明書 (scripts/make-signing-cert.sh) があればそれ、どちらもなければアドホック署名
SIGN_P12="${SIGN_P12:-${AICLIP_SIGNING_DIR:-$HOME/.ai-clipboard-signing}/identity.p12}"
KC=""
if [ -n "$SIGN_IDENTITY" ]; then
  IDENTITY="$SIGN_IDENTITY"
elif [ -f "$SIGN_P12" ]; then
  # 一時的なキーチェーンに読み込み、検索リストに足して署名し、終わったら元に戻す
  [ -n "$SIGN_P12_PASSWORD" ] || SIGN_P12_PASSWORD="$(cat "$(dirname "$SIGN_P12")/password")"
  KC="$(mktemp -d)/signing.keychain-db"
  KC_PASSWORD="$(openssl rand -hex 16)"
  ORIG_KEYCHAINS="$(security list-keychains -d user | tr "\n" " ")" # 引用符付きで並ぶので eval で戻す
  restore_keychains() {
    eval "set -- $ORIG_KEYCHAINS"
    security list-keychains -d user -s "$@"
    security delete-keychain "$KC" 2>/dev/null || true
  }
  trap restore_keychains EXIT
  security create-keychain -p "$KC_PASSWORD" "$KC"
  security set-keychain-settings "$KC" # 自動でロックしない
  security unlock-keychain -p "$KC_PASSWORD" "$KC"
  security import "$SIGN_P12" -k "$KC" -P "$SIGN_P12_PASSWORD" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k "$KC_PASSWORD" "$KC" >/dev/null
  eval "set -- $ORIG_KEYCHAINS"
  security list-keychains -d user -s "$@" "$KC"
  # 自己署名の証明書は信頼されていないので名前では選べない。SHA-1 で指定する
  IDENTITY="$(security find-identity -p codesigning "$KC" | awk '/"AI Clipboard Self-Signed"/ { print $2; exit }')"
else
  IDENTITY="-"
fi
# 中から順に署名する。Sparkle の中の XPC サービスや Updater.app も同じ証明書で署名し直す
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
codesign --force --sign "$IDENTITY" "$SPARKLE/XPCServices/Installer.xpc"
codesign --force --sign "$IDENTITY" --preserve-metadata=entitlements "$SPARKLE/XPCServices/Downloader.xpc"
codesign --force --sign "$IDENTITY" "$SPARKLE/Autoupdate"
codesign --force --sign "$IDENTITY" "$SPARKLE/Updater.app"
codesign --force --sign "$IDENTITY" "$APP/Contents/Frameworks/Sparkle.framework"
codesign --force --sign "$IDENTITY" "$APP/Contents/MacOS/aiclip"
codesign --force --sign "$IDENTITY" "$APP"
if [ -n "$KC" ]; then restore_keychains; trap - EXIT; fi
codesign -dr - "$APP" 2>/dev/null | sed 's/^/署名の要件: /'
echo "組み立てました: $APP"

if [ "$MODE" = "--install" ]; then
  pkill -f "AI Clipboard.app/Contents/MacOS/AIClipboard" 2>/dev/null && sleep 1 || true
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/AI Clipboard.app"
  cp -R "$APP" "$HOME/Applications/"
  echo "置きました: $HOME/Applications/AI Clipboard.app"
fi
