#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/cache
# Keep Swift's module cache path consistent even when the checkout path varies in case.
opts=(-swift-version 5 -target "$(uname -m)-apple-macosx14.0" -module-cache-path "$(/bin/pwd -P)/.build/cache")
swiftc "${opts[@]}" Sources/Layout.swift Tests/main.swift -o .build/checks
.build/checks
swiftc "${opts[@]}" Sources/{Layout,Tiling,Windows}.swift Tests/Preview/main.swift -o .build/preview-test
.build/preview-test
bundle=".build/Zonefold.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp Info.plist "$bundle/Contents/"
cp LICENSE "$bundle/Contents/Resources/LICENSE.txt"
plutil -lint "$bundle/Contents/Info.plist"
swiftc "${opts[@]}" Tools/Icon.swift -o .build/icon
.build/icon
cp .build/ZonefoldApp.icns "$bundle/Contents/Resources/ZonefoldApp.icns"
swiftc "${opts[@]}" -O -whole-module-optimization Sources/*.swift -o "$bundle/Contents/MacOS/Zonefold"
codesign --force --sign - --timestamp=none "$bundle"
codesign --verify --strict --verbose=2 "$bundle"
if [[ -e Zonefold.app ]]; then
    if [[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Zonefold.app/Contents/Info.plist) != local.zonefold.desktop ]]; then
        echo 'An unrelated Zonefold.app is in this folder. Move it before building.'
        exit 1
    fi
    mv Zonefold.app ".build/previous-$(date +%s).app"
fi
mv "$bundle" .
echo "Built $PWD/Zonefold.app"
