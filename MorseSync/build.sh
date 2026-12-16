#!/bin/zsh
set -eu
cd "${0:A:h}/.."
mkdir -p build
cd build
a=MorseSync.app/Contents
mkdir -p "$a/MacOS"
swiftc -target "$(uname -m)"-apple-macos13.0 -module-cache-path "$PWD/cache" ../MorseSync/main.swift -o "$a/MacOS/MorseSync"
cat > "$a/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MorseSync</string>
<key>CFBundleIdentifier</key><string>local.macpairwatch.morsesync</string>
<key>CFBundleName</key><string>MorseSync</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force -s - MorseSync.app
