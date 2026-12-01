#!/bin/sh
# AI Clipboard.app をビルドして ~/Applications に置く
set -e
cd "$(dirname "$0")"
APP="${APP:-$HOME/Applications/AI Clipboard.app}"

mkdir -p "$APP/Contents/MacOS"
swiftc -O -framework AppKit -framework Carbon main.swift -o "$APP/Contents/MacOS/AIClipboard"
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.ai-clipboard.picker</string>
  <key>CFBundleName</key><string>AI Clipboard</string>
  <key>CFBundleExecutable</key><string>AIClipboard</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
EOF
codesign --force --sign - "$APP"
echo "ビルドしました: $APP"
