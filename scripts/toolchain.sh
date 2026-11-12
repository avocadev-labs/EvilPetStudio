# Shared compiler settings for build.sh and test.sh (sourced, not executed).
# The macOS 27 SDK turns SwiftUI property wrappers into macros whose plugin ships only with
# Xcode, so an older SDK is preferred when installed (override with SDKROOT).
SDK_DIR=/Library/Developer/CommandLineTools/SDKs
SDK="${SDKROOT:-}"
if [[ -z "$SDK" ]]; then
  for candidate in MacOSX26.5.sdk MacOSX26.sdk MacOSX15.2.sdk MacOSX.sdk; do
    [[ -d "$SDK_DIR/$candidate" ]] && { SDK="$SDK_DIR/$candidate"; break; }
  done
fi
DEV=/Library/Developer/CommandLineTools/Library/Developer
TESTING_FRAMEWORKS=$DEV/Frameworks
TESTING_LIBS=$DEV/usr/lib
TESTING_PLUGINS=/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
COMMON=(-swift-version 5 -sdk "$SDK" -target ${SWIFT_ARCH:-arm64}-apple-macos15.0 -parse-as-library
        -warnings-as-errors -module-cache-path build/module-cache)
