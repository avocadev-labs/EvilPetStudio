#!/bin/zsh
# Builds EvilPetCore and runs the Swift Testing suite in Tests/EvilPetCoreTests.
# Usage: ./test.sh [--filter <name>]   (extra arguments go to the test runner)
set -euo pipefail
cd "$(dirname "$0")"
./build.sh --debug --core-only >/dev/null
source ./scripts/toolchain.sh

swiftc "${COMMON[@]}" -Onone -I build/debug -L build/debug -lEvilPetCore \
  -F "$TESTING_FRAMEWORKS" -framework Testing -plugin-path "$TESTING_PLUGINS" \
  -Xlinker -rpath -Xlinker "$TESTING_FRAMEWORKS" -Xlinker -rpath -Xlinker "$TESTING_LIBS" \
  -module-name EvilPetCoreTests \
  $(find Tests/EvilPetCoreTests -name '*.swift' | sort) -o build/debug/EvilPetCoreTests
build/debug/EvilPetCoreTests "$@"
