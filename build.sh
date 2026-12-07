#!/bin/zsh
set -euo pipefail

cd "${0:A:h}"
output="$PWD/build"
mkdir -p "$output"

for architecture in arm64 x86_64; do
    xcrun swiftc -O -target "$architecture-apple-macos13" \
        -module-cache-path "$output/cache-$architecture" \
        Sources/*.swift -o "$output/RenewalDesk-$architecture"
done

xcrun swiftc -module-cache-path "$output/cache-icon" MakeIcon.swift -o "$output/MakeIcon"
"$output/MakeIcon" "$output/AppIcon.icns"

version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)"
app="$output/续期台 $version.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
cp "$output/AppIcon.icns" "$app/Contents/Resources/"
xcrun lipo -create "$output/RenewalDesk-arm64" "$output/RenewalDesk-x86_64" \
    -output "$app/Contents/MacOS/RenewalDesk"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/RenewalDesk" --self-test

archive="$output/续期台-$version.zip"
ditto -c -k --keepParent --norsrc "$app" "$archive"
printf '%s\n' "$app" "$archive"
