#!/bin/zsh
set -eu
cd "${0:A:h}"
out=build/MacPairWatch.app
mkdir -p "$out/Contents/MacOS"
swiftc -swift-version 5 -target "$(uname -m)-apple-macos13.0" -module-cache-path "$PWD/build/cache" main.swift Sync.swift Journal.swift Board.swift MorsePanel.swift AppTransfer.swift DockSync.swift Maintenance.swift Folders.swift -o "$out/Contents/MacOS/MacPairWatch"
cat > "$out/Contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MacPairWatch</string>
<key>CFBundleIdentifier</key><string>local.macpairwatch.monitor</string>
<key>CFBundleName</key><string>MacPairWatch</string>
<key>CFBundleShortVersionString</key><string>2.4.0</string>
<key>CFBundleVersion</key><string>13</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSLocalNetworkUsageDescription</key><string>Vyhledání spárovaného Macu a přímý přenos vybraných dat.</string>
<key>NSBonjourServices</key><array><string>_macpairwatch._tcp</string><string>_macpairwatch._udp</string></array>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force -s - "$out"
"$out/Contents/MacOS/MacPairWatch" --test
