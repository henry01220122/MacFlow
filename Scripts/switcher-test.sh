#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p build/test-ui
swiftc -D SWITCH_TEST -module-cache-path build/modules MacFlow/{Layout,Windows,WindowPreview,PreviewLayout,PreviewStrip,SwitchLogic,SwitchKeys,AppSwitcher,SwitcherView}.swift Tests/SwitcherCheck.swift -o build/switcher-test
build/switcher-test "$@"
