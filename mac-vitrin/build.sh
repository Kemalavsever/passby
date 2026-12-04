#!/bin/zsh
# Passby Vitrin (macOS) — Xcode projesi olmadan derler: mac-vitrin/build/Passby Vitrin.app
# Kullanım: ./mac-vitrin/build.sh && open "mac-vitrin/build/Passby Vitrin.app"
set -euo pipefail

HERE=${0:A:h}
REPO=${HERE:h}
APP="$HERE/build/Passby Vitrin.app"
NODE=$(command -v node || echo /opt/homebrew/bin/node)

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -parse-as-library -O -swift-version 5 \
  -target "$(uname -m)-apple-macos14.0" \
  "$HERE"/Sources/*.swift \
  -o "$APP/Contents/MacOS/PassbyVitrin"

BUILD=$(date "+%d.%m %H:%M")
sed -e "s|__REPO__|$REPO|" -e "s|__NODE__|$NODE|" -e "s|__BUILD__|$BUILD|" "$HERE/Info.plist" > "$APP/Contents/Info.plist"

# Uygulama ikonu (ios/scripts/render_icon.swift üretir)
ICONSET=$(mktemp -d)/AppIcon.iconset
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z $size $size "$HERE/icon.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) "$HERE/icon.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# Yerel imza (Bluetooth izni bu kimliğe bağlanır)
codesign --force --sign - "$APP"

# Sunucuyla aynı imzayı ürettiğini doğrula
"$APP/Contents/MacOS/PassbyVitrin" --selftest "$REPO/shared/link-test-vector.json"
echo "✓ $APP"
