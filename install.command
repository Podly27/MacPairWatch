#!/bin/zsh
set -eu
cd "${0:A:h}"
case "$(sysctl -n machdep.cpu.brand_string)" in
  'Apple M3'*) role=M3 ;;
  'Apple M5'*) role=M5 ;;
  *) echo 'Requires one M3 and one M5'; exit 1 ;;
esac
cloud="$HOME/Library/Mobile Documents/com~apple~CloudDocs/MacBook Sync"
[[ -d "${cloud:h}" ]] || { echo 'Zapni iCloud Drive'; exit 1; }
mkdir -p "$cloud" "$HOME/Applications" "$HOME/Library/LaunchAgents"
app="$HOME/Applications/MacPairWatch.app"
label=local.macpairwatch.monitor
agent="$HOME/Library/LaunchAgents/$label.plist"
[[ ! -e "$app" && ! -e "$agent" ]] || { echo 'MacPairWatch již existuje'; exit 1; }
codesign --verify --strict build/MacPairWatch.app
ditto build/MacPairWatch.app "$app"
bin="$app/Contents/MacOS/MacPairWatch"
plutil -create xml1 "$agent"
plutil -insert Label -string "$label" "$agent"
plutil -insert ProgramArguments -json '[]' "$agent"
plutil -insert ProgramArguments.0 -string "$bin" "$agent"
plutil -insert ProgramArguments.1 -string "$role" "$agent"
plutil -insert ProgramArguments.2 -string "--background" "$agent"
plutil -insert RunAtLoad -bool YES "$agent"
launchctl bootstrap "gui/$UID" "$agent"
echo "MacPairWatch běží v horní liště – $role"
