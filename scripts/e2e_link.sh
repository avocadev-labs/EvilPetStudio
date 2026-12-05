#!/bin/zsh
# End-to-end EVIL PET Link check without touching the hardware: runs a copy of the built app under
# its own bundle id and defaults domain, on the virtual EVIL PET, with the level meters off (no
# microphone prompt), then plays a plug-in against it with scripts/link_probe.py.
# Usage: ./build.sh && scripts/e2e_link.sh
set -euo pipefail
cd "$(dirname "$0")/.."
DOMAIN=studio.evilpet.linktest
WORK=$(mktemp -d)
APP="$WORK/EVIL PET Link Test.app"
cp -R "build/EVIL PET Studio.app" "$APP"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $DOMAIN" "$APP/Contents/Info.plist"
codesign -f -s - "$APP" 2>/dev/null
defaults write $DOMAIN midiSettings.v1 -data "$(printf '{"useVirtualDevice":true}' | xxd -p | tr -d '\n')"
defaults write $DOMAIN audioMeter.visible -bool false
"$APP/Contents/MacOS/EvilPetStudio" > "$WORK/app.log" 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null; defaults delete $DOMAIN >/dev/null 2>&1; rm -rf "$WORK"' EXIT
sleep 3
python3 -I scripts/link_probe.py check
# The plug-in's own LinkClient, when plugin/build.sh has built it.
CHECK=plugin/build/LinkCheck_artefacts/Release/LinkCheck
if [[ -x $CHECK ]]; then $CHECK; else echo "skipped LinkCheck: run plugin/build.sh first"; fi
