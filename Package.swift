// swift-tools-version:5.9
// For opening the project in Xcode. Command-line builds use build.sh / test.sh (swiftc),
// because SwiftPM is broken on Command Line Tools-only installs.
import PackageDescription

let package = Package(
    name: "EvilPetStudio",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "EvilPetStudio", targets: ["EvilPetStudio"])],
    targets: [
        .target(name: "EvilPetCore", exclude: ["README.md"]),
        .executableTarget(name: "EvilPetStudio", dependencies: ["EvilPetCore"]),
        .testTarget(name: "EvilPetCoreTests", dependencies: ["EvilPetCore"], exclude: ["TestMain.swift"]),
    ]
)
