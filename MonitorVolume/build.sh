#!/bin/zsh
# Runs the tests and builds "build/Monitor Volume.app". Needs only the Xcode Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
app="build/Monitor Volume.app"
mkdir -p build

swiftc -swift-version 5 Sources/Core/*.swift Tests/main.swift -o build/tests &
tests=$!
swiftc -swift-version 5 -O -parse-as-library -target arm64-apple-macosx26.0 \
    Sources/Core/*.swift Sources/App/*.swift -o build/MonitorVolume &
main=$!
wait $tests; wait $main
build/tests

rm -rf build/AppIcon.iconset "$app"
mkdir -p build/AppIcon.iconset "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp build/MonitorVolume "$app/Contents/MacOS/"
"$app/Contents/MacOS/MonitorVolume" --icon "$PWD/build/icon.png"
for size in 16 32 128 256 512; do
    sips -z $size $size build/icon.png --out build/AppIcon.iconset/icon_${size}x${size}.png >/dev/null
    sips -z $((size * 2)) $((size * 2)) build/icon.png --out build/AppIcon.iconset/icon_${size}x${size}@2x.png >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
echo "Built $app"
