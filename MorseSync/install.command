#!/bin/zsh
set -eu
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd "${0:A:h}/../build"
r=$(defaults read local.macpairwatch.monitor role)
[[ "$r" == A || "$r" == B ]] || exit 1
echo "První synchronizace použije postup MorseMania z Macu B a MorseScope z Macu A."
echo "Na druhém Macu se vybrané tréninkové položky po záloze nahradí."
read "answer?Povolit toto nastavení pro Mac $r? Napište ano: "
[[ "$answer" == ano ]] || exit 0
label=local.macpairwatch.morsesync
monitor=local.macpairwatch.monitor
[[ $(defaults read "$monitor" role) == "$r" && $(plutil -extract ProgramArguments.1 raw "$HOME/Library/LaunchAgents/$monitor.plist") == "$r" ]] || exit 1
base="$HOME/Library/Application Support/MacPairWatch/Trenink"
mkdir -p "$base" "$HOME/MacPairWatch-Export"
app="$HOME/Applications/MorseSync.app"
plist="$HOME/Library/LaunchAgents/$label.plist"
bin="$app/Contents/MacOS/MorseSync"
target="$HOME/MacPairWatch-Export/Trenink-Auto.json"
old=$(defaults export "$monitor" - | plutil -extract paths.3 raw - 2>/dev/null || true)
[[ -z "$old" || "$old" == "$target" ]] || { echo 'Jiný profil MorseMania';exit 1; }
codesign --verify --strict MorseSync.app
if [[ ! -e "$app" && ! -e "$plist" ]]; then
 ditto MorseSync.app "$app"
 codesign --verify --strict "$app"
 plutil -create xml1 "$plist"
 plutil -insert Label -string "$label" "$plist"
 plutil -insert ProgramArguments -json '[]' "$plist"
 plutil -insert ProgramArguments.0 -string "$bin" "$plist"
 plutil -insert RunAtLoad -bool true "$plist"
 plutil -insert KeepAlive -bool true "$plist"
else
 [[ $(plutil -extract ProgramArguments.0 raw "$plist") == "$bin" ]] && cmp "$bin" MorseSync.app/Contents/MacOS/MorseSync || exit 1
fi
defaults write "$monitor" paths -dict-add 3 -string "$target"
defaults read "$monitor" enabled | grep -Eq '^[[:space:]]*"?3"?,?[[:space:]]*$' || defaults write "$monitor" enabled -array-add -string 3
launchctl print "gui/$UID/$label" >/dev/null 2>&1 || launchctl bootstrap "gui/$UID" "$plist"
launchctl kickstart -k "gui/$UID/$monitor"
echo "Povolte obě složky Preferences a otevřete kartu MorseSync."
