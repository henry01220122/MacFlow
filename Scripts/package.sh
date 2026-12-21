#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
Scripts/build.sh Release
app=build/Derived/Build/Products/Release/MacFlow.app
info="$app/Contents/Info.plist"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$info")
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$info")" = tw.local.MacFlow.Release
codesign --verify --deep --strict "$app"
mkdir -p dist
archive="dist/MacFlow-$version-macOS.zip"
ditto -c -k --norsrc --keepParent "$app" "$archive"
shasum -a 256 "$archive"
