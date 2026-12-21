#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
configuration="${1:-Release}"
case "$configuration" in
  Debug|Release) ;;
  *) echo "Usage: Scripts/build.sh [Debug|Release]" >&2; exit 2 ;;
esac
xcodebuild -project MacFlow.xcodeproj -scheme MacFlow -configuration "$configuration" \
  -destination 'generic/platform=macOS' -derivedDataPath "$PWD/build/Derived" build
