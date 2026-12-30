#!/bin/bash
set -eu
cd "$(dirname "$0")"
dest="build/Codex Context Viewer.app/Contents"
mkdir -p "$dest/MacOS" "$dest/Resources"
cat > "$dest/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleLocalizations</key><array><string>en</string><string>zh-Hans</string></array>
<key>CFBundleName</key><string>Codex Context Viewer</string>
<key>CFBundleIdentifier</key><string>local.contextviewer.CodexContextViewer</string>
<key>CFBundleVersion</key><string>44</string>
<key>CFBundleShortVersionString</key><string>1.10.0</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleExecutable</key><string>ContextViewer</string>
<key>CFBundleIconFile</key><string>Viewer.icns</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
swiftc -target "$(uname -m)"-apple-macosx14.0 -swift-version 5 -O Data.swift QuotaSync.swift StatusPanel.swift Motion.swift WindowTracking.swift Follow.swift UI.swift Dashboard.swift DragTests.swift main.swift -o "$dest/MacOS/ContextViewer"
if [ -e Viewer.icns ];then cp Viewer.icns "$dest/Resources/";fi
codesign --force --sign - "$dest/.."
