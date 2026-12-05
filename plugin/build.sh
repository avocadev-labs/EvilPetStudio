#!/bin/zsh
# Builds the VST3 (JUCE's copy step installs it to ~/Library/Audio/Plug-Ins/VST3) and the tests.
#   ./build.sh          build + install the plug-in, build the tests
#   ./build.sh --test   also run the tests
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release > build/configure.log 2>&1 \
  || { tail -n 30 build/configure.log; exit 1; }
cmake --build build > build/build.log 2>&1 || { grep -E "error|warning:" build/build.log | head -40; exit 1; }
grep -E "warning:" build/build.log | grep -v "/JUCE/" | head -20 || true
echo "built: $HOME/Library/Audio/Plug-Ins/VST3/Evil Pet Studio.vst3"
if [[ "${1:-}" == "--test" ]]; then
  build/EvilPetPluginTests_artefacts/Release/EvilPetPluginTests
fi
