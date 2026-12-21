#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
sample=build/MacFlowSample.app
mkdir -p "$sample/Contents/MacOS"
cat > "$sample/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>tw.local.MacFlow.Sample</string>
<key>CFBundleExecutable</key><string>MacFlowSample</string>
<key>CFBundleName</key><string>MacFlowSample</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
EOF
swiftc -module-cache-path build/modules Tests/Sample.swift -o "$sample/Contents/MacOS/MacFlowSample"
codesign --force --sign - "$sample"
