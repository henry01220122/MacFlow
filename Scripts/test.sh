#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p build
swiftc -module-cache-path build/modules MacFlow/Layout.swift MacFlow/Snap.swift MacFlow/Shake.swift MacFlow/PreviewLayout.swift MacFlow/SwitchLogic.swift MacFlow/Windows.swift MacFlow/HotKeys.swift Tests/main.swift -o build/layout-tests
build/layout-tests
