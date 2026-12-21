#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p build/test-ui
swiftc -module-cache-path build/modules MacFlow/Layout.swift MacFlow/Snap.swift MacFlow/Windows.swift MacFlow/Palette.swift MacFlow/PreviewStrip.swift MacFlow/PreviewLayout.swift Tests/PaletteCheck.swift -o build/palette-test
build/palette-test
