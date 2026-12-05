import Testing

/// Entry point: the suite is built with swiftc (no SwiftPM test runner on this toolchain).
@main
struct TestMain {
    static func main() async {
        await Testing.__swiftPMEntryPoint() as Never
    }
}
