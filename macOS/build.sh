#!/bin/bash
# From a trusted local copy of OpenTick. Nothing is fetched or installed globally.
set -euo pipefail
cd "$(dirname "$0")/.."
w=${1:?Supply an absolute scratch directory}
[[ "$w" == /* ]] || exit 2
mkdir -p "$w"
python3 macOS/port.py "$w/port"
(cd "$w/port"; cargo test --offline --workspace --lib; cargo build --offline --release -p opentick_server)
app="$w/OpenTick.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
cp macOS/Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
cp tools/opentick/LICENSE "$app/Contents/Resources/OpenTick-LICENSE.txt"
swiftc -target arm64-apple-macosx14.0 -O -import-objc-header macOS/Bridge.h macOS/main.swift "$w/port/target/release/libopentick_server.a" -o "$app/Contents/MacOS/OpenTick"
/usr/bin/strip -S -x "$app/Contents/MacOS/OpenTick"
icons="$w/OpenTick.iconset"
mkdir -p "$icons"
swift macOS/icon.swift "$w/icon.png"
for n in 16 32 128 256 512; do
  sips -z "$n" "$n" "$w/icon.png" --out "$icons/icon_${n}x${n}.png" >/dev/null
  sips -z "$((n*2))" "$((n*2))" "$w/icon.png" --out "$icons/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/OpenTick.icns"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
OPENTICK_PREVIEW="$w/preview.png" "$app/Contents/MacOS/OpenTick" --self-test
OPENTICK_PREVIEW="$w/compact.png" "$app/Contents/MacOS/OpenTick" --self-test --compact
