#!/bin/zsh
set -eu
cd "${0:A:h}/.."
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
cp Tests/RoundTrip.swift "$root/main.swift"
swiftc -swift-version 5 -target "$(uname -m)-apple-macos13.0" -module-cache-path "$PWD/build/cache" "$root/main.swift" Sync.swift Journal.swift -o "$root/test"
"$root/test" "$root" A setup "${1:-}"
"$root/test" "$root" B setup
"$root/test" "$root" A seed
"$root/test" "$root" B forward
"$root/test" "$root" A reverse
"$root/test" "$root" B compare
"$root/test" "$root" A fork
"$root/test" "$root" B fork
"$root/test" "$root" B conflict
"$root/test" "$root" A conflict
"$root/test" "$root" A qson
"$root/test" "$root" B checkQson
"$root/test" "$root" B qson
"$root/test" "$root" A checkQson
