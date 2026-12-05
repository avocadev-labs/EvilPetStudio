#!/bin/zsh
# Builds dist/EVIL-PET-Studio-<version>.pkg: the app and the VST3 as universal (arm64 + x86_64)
# binaries, for sharing with someone who doesn't build from source.
# Ad-hoc signed only (no Developer ID here), so the recipient uses "Open Anyway" once.
# Never touches the installed /Applications app or ~/Library VST3.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(sed -nE 's/^project\(EvilPetStudioVST3 VERSION ([0-9.]+).*/\1/p' plugin/CMakeLists.txt)
APP="build/EVIL PET Studio.app"
EXE="$APP/Contents/MacOS/EvilPetStudio"
STAGE=build/package
ROOT=$STAGE/root
PKG="dist/EVIL-PET-Studio-$VERSION.pkg"

# swiftc has no multi-arch mode: build each slice, then merge.
SWIFT_ARCH=x86_64 ./build.sh > /dev/null
rm -rf $STAGE && mkdir -p $STAGE
cp "$EXE" $STAGE/EvilPetStudio-x86_64
./build.sh > /dev/null
lipo -create "$EXE" $STAGE/EvilPetStudio-x86_64 -output "$EXE"
codesign --force --deep --sign - --identifier studio.evilpet.app "$APP"

PLUGIN_BUILD=build/plugin-release
cmake -S plugin -B $PLUGIN_BUILD -G Ninja -DCMAKE_BUILD_TYPE=Release \
  "-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64" -DEVILPET_INSTALL_PLUGIN=OFF > $STAGE/configure.log 2>&1 \
  || { tail -n 30 $STAGE/configure.log; exit 1; }
cmake --build $PLUGIN_BUILD --target EvilPetStudio_VST3 > $STAGE/plugin.log 2>&1 \
  || { grep -E "error" $STAGE/plugin.log | head -40; exit 1; }
VST3="$PLUGIN_BUILD/EvilPetStudio_artefacts/Release/VST3/Evil Pet Studio.vst3"
codesign --force --deep --sign - "$VST3"

mkdir -p "$ROOT/Applications" "$ROOT/Library/Audio/Plug-Ins/VST3"
cp -R "$APP" "$ROOT/Applications/"
cp -R "$VST3" "$ROOT/Library/Audio/Plug-Ins/VST3/"

# Pin both bundles to their paths: by default Installer "relocates" a bundle onto any
# copy with the same bundle id it finds elsewhere on the disk.
pkgbuild --analyze --root $ROOT $STAGE/components.plist > /dev/null
count=$(plutil -p $STAGE/components.plist | grep -c RootRelativeBundlePath)
for (( i = 0; i < count; i++ )); do
  plutil -replace "$i.BundleIsRelocatable" -bool NO $STAGE/components.plist
done
pkgbuild --root $ROOT --component-plist $STAGE/components.plist --identifier studio.evilpet.installer \
  --version "$VERSION" --install-location / $STAGE/component.pkg > /dev/null

mkdir -p $STAGE/resources dist
cp packaging/README.txt $STAGE/resources/
productbuild --synthesize --package $STAGE/component.pkg $STAGE/distribution.xml > /dev/null
sed -i '' "s|<installer-gui-script minSpecVersion=\"[0-9]*\">|&<title>EVIL PET Studio $VERSION</title><readme file=\"README.txt\"/>|" \
  $STAGE/distribution.xml
productbuild --distribution $STAGE/distribution.xml --resources $STAGE/resources \
  --package-path $STAGE "$PKG" > /dev/null
echo "built $PKG"
