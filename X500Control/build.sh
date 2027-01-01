#!/bin/zsh
# Runs the tests and builds "build/X500 Control.app". Needs only the Xcode Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
app="build/X500 Control.app"
mkdir -p build

swiftc -swift-version 5 Sources/Core/*.swift Tests/main.swift -o build/tests &
tests=$!
swiftc -swift-version 5 -O -parse-as-library -target arm64-apple-macosx26.0 \
    Sources/Core/*.swift Sources/App/*.swift -o build/X500Control &
main=$!
wait $tests; wait $main
build/tests

rm -rf build/AppIcon.iconset "$app"
mkdir -p build/AppIcon.iconset "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/Info.plist"
# The photo is not in the repo. Without it the app shows a speaker symbol.
if [[ -f Resources/speaker.png ]]; then cp Resources/speaker.png "$app/Contents/Resources/"; fi
cp build/X500Control "$app/Contents/MacOS/"
"$app/Contents/MacOS/X500Control" --icon "$PWD/build/icon.png"
for size in 16 32 128 256 512; do
    sips -z $size $size build/icon.png --out build/AppIcon.iconset/icon_${size}x${size}.png >/dev/null
    sips -z $((size * 2)) $((size * 2)) build/icon.png --out build/AppIcon.iconset/icon_${size}x${size}@2x.png >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
echo "Built $app"
