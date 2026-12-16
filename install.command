#!/bin/zsh
set -eu
cd "${0:A:h}"
cloud="$HOME/Library/Mobile Documents/com~apple~CloudDocs/MacBook Sync"
[[ -d "${cloud:h}" ]] || { echo 'Zapni iCloud Drive'; exit 1; }
mkdir -p "$cloud" "$HOME/Applications" "$HOME/Library/LaunchAgents"
app="$HOME/Applications/MacPairWatch.app"
label=local.macpairwatch.monitor
agent="$HOME/Library/LaunchAgents/$label.plist"
bin="$app/Contents/MacOS/MacPairWatch"
role=${1:-}
if [[ -e "$agent" || -e "$app" ]]; then
 [[ -f "$agent" && -d "$app" && ! -L "$app" && ! -L "$agent" ]] || exit 1
 [[ $(plutil -extract ProgramArguments.0 raw "$agent") == "$bin" ]] || exit 1
 case $(plutil -extract ProgramArguments.1 raw "$agent") in
   M5|A) role=A ;;
   M3|B) role=B ;;
   *) exit 1 ;;
 esac
elif [[ -z "$role" ]]; then
 read "role?Zadej A pro první Mac nebo B pro druhý Mac: "
fi
[[ "$role" == A || "$role" == B ]] || exit 1
codesign --verify --strict build/MacPairWatch.app
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ditto build/MacPairWatch.app "$tmp/new.app"
codesign --verify --strict "$tmp/new.app"
new="$tmp/agent.plist"
plutil -create xml1 "$new"
plutil -insert Label -string "$label" "$new"
plutil -insert ProgramArguments -json '[]' "$new"
plutil -insert ProgramArguments.0 -string "$bin" "$new"
plutil -insert ProgramArguments.1 -string "$role" "$new"
plutil -insert ProgramArguments.2 -string "--background" "$new"
plutil -insert RunAtLoad -bool YES "$new"
if [[ -e "$agent" ]]; then
 backup=$(mktemp -d "$HOME/Library/MacPairWatch-backup.XXXXXXXX")
 cp "$agent" "$backup/"
 if launchctl print "gui/$UID/$label" >/dev/null 2>&1; then
   launchctl bootout "gui/$UID/$label"
 fi
 mv "$app" "$backup/"
 echo "Záloha v $backup"
fi
mv "$tmp/new.app" "$app"
mv "$new" "$agent"
for attempt in 1 2 3 4; do
 if launchctl bootstrap "gui/$UID" "$agent"; then break; fi
 sleep 2
 if launchctl print "gui/$UID/$label" >/dev/null 2>&1; then break; fi
done
launchctl print "gui/$UID/$label" >/dev/null
echo "MacPairWatch 2.1.1 · $(scutil --get LocalHostName) ($role)"
