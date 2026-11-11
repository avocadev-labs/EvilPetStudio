#!/bin/zsh
# Builds build/EVIL PET Studio.app. Usage: ./build.sh [--debug] [--core-only] [--install]
#   --core-only  compile only the EvilPetCore module (fast type check)
#   --install    copy the app to /Applications (quits a running copy first)
# swiftc is invoked directly because SwiftPM is broken on Command Line Tools-only Macs;
# Package.swift remains for opening the project in Xcode.
set -euo pipefail
cd "$(dirname "$0")"

CONFIG=release
CORE_ONLY=0
INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --debug) CONFIG=debug ;;
    --core-only) CORE_ONLY=1 ;;
    --install) INSTALL=1 ;;
    *) echo "unknown option: $arg" >&2; exit 1 ;;
  esac
done

source ./scripts/toolchain.sh
OPT=(-O)
[[ $CONFIG == debug ]] && OPT=(-Onone -g)
mkdir -p build/$CONFIG

swiftc "${COMMON[@]}" "${OPT[@]}" -enable-testing -emit-library -static -emit-module \
  -module-name EvilPetCore -emit-module-path build/$CONFIG/EvilPetCore.swiftmodule \
  $(find Sources/EvilPetCore -name '*.swift' | sort) -o build/$CONFIG/libEvilPetCore.a
echo "built EvilPetCore ($CONFIG)"
[[ $CORE_ONLY -eq 1 ]] && exit 0

swiftc "${COMMON[@]}" "${OPT[@]}" -I build/$CONFIG -L build/$CONFIG -lEvilPetCore \
  -module-name EvilPetStudio \
  -framework AppKit -framework SwiftUI -framework CoreMIDI -framework Network -framework DiskArbitration -framework AVFoundation -framework CoreServices -framework AudioToolbox -framework CoreAudio -framework Accelerate \
  $(find Sources/EvilPetStudio -name '*.swift' | sort) -o build/$CONFIG/EvilPetStudio

APP="build/EVIL PET Studio.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp build/$CONFIG/EvilPetStudio "$APP/Contents/MacOS/EvilPetStudio"
cp Resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
# Bundle image/vector assets so the app can load them via Bundle.main.
for asset in Resources/*.png(N) Resources/*.pdf(N) Resources/*.tiff(N) Resources/*.icns(N); do
  [[ -e "$asset" ]] && cp "$asset" "$APP/Contents/Resources/"
done
codesign --force --deep --sign "${SIGN_IDENTITY:--}" --identifier studio.evilpet.app "$APP"
echo "built $APP"

if [[ $INSTALL -eq 1 ]]; then
  pkill -x EvilPetStudio 2>/dev/null || true
  rm -rf "/Applications/EVIL PET Studio.app"
  cp -R "$APP" "/Applications/EVIL PET Studio.app"
  echo "installed /Applications/EVIL PET Studio.app"
fi
