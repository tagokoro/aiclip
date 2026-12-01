#!/bin/sh
# AI Clipboard.app を build/ に組み立てる。aiclip (MCP・フック用の CLI) を同梱する。
#   --install  ~/Applications に置く (動いていれば終了してから置き換える)
#   SIGN_IDENTITY  署名に使う証明書の名前。省略時はアドホック署名
set -e
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
APP="build/AI Clipboard.app"

swift build -c release --product AIClipboardApp
swift build -c release --product aiclip
BIN="$(swift build -c release --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/AIClipboardApp" "$APP/Contents/MacOS/AIClipboard"
cp "$BIN/aiclip" "$APP/Contents/MacOS/aiclip"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.aiclipboard.app</string>
  <key>CFBundleName</key><string>AI Clipboard</string>
  <key>CFBundleDisplayName</key><string>AI Clipboard</string>
  <key>CFBundleExecutable</key><string>AIClipboard</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict></plist>
EOF

IDENTITY="${SIGN_IDENTITY:--}"
codesign --force --sign "$IDENTITY" "$APP/Contents/MacOS/aiclip"
codesign --force --sign "$IDENTITY" "$APP"
echo "組み立てました: $APP"

if [ "$1" = "--install" ]; then
  pkill -f "AI Clipboard.app/Contents/MacOS/AIClipboard" 2>/dev/null && sleep 1 || true
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/AI Clipboard.app"
  cp -R "$APP" "$HOME/Applications/"
  echo "置きました: $HOME/Applications/AI Clipboard.app"
fi
