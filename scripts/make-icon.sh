#!/bin/sh
# Resources/brand の SVG から、アプリのアイコンと README のロゴを書き出す。SVG を変えたら実行してコミットする。
#   Resources/AppIcon.icns     アプリのアイコン (bundle.sh がアプリに入れる)
#   Resources/MenuBarIcon.png, MenuBarIcon@2x.png  メニューバーのアイコン (テンプレート画像)。
#                              PDF だと rsvg が書くマスクを macOS が描けないので PNG にする
#   docs/images/logo.png       README の見出しのロゴ (SVG の文字は見る人のフォントで描かれるので PNG にする)
# 要るもの: rsvg-convert と magick (brew install librsvg imagemagick)。CI では使わない
set -e
cd "$(dirname "$0")/.."
ICONSET="$(mktemp -d)/AppIcon.iconset"
trap 'rm -rf "$(dirname "$ICONSET")"' EXIT
mkdir -p "$ICONSET"

# macOS のアイコンの決まりに合わせ、角丸の板を 1024 の中の 824 にする (周りは影の分の余白)。
# icon.svg の板は 512 の中の 480 なので、1024 × 824 / 480 で描いてから 1024 の透明な余白を付ける
master="$(dirname "$ICONSET")/master.png"
rsvg-convert -w 1758 -h 1758 Resources/brand/icon.svg \
  | magick - -resize 879x879 -gravity center -background none -extent 1024x1024 "$master"
for size in 16 32 128 256 512; do
  magick "$master" -resize "${size}x${size}" "$ICONSET/icon_${size}x${size}.png"
  magick "$master" -resize "$((size * 2))x$((size * 2))" "$ICONSET/icon_${size}x${size}@2x.png"
done
iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns

rsvg-convert -w 18 -h 18 Resources/brand/menubar.svg -o Resources/MenuBarIcon.png
rsvg-convert -w 36 -h 36 Resources/brand/menubar.svg -o Resources/MenuBarIcon@2x.png

# README は 2 倍の大きさで書き出し、表示する幅は README 側で決める
rsvg-convert -z 2 Resources/brand/logo.svg -o docs/images/logo.png
echo "書き出しました: Resources/AppIcon.icns, Resources/MenuBarIcon*.png, docs/images/logo.png"
