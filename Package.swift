// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "My5470c",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ScanKit", targets: ["ScanKit"]),
        .executable(name: "My5470cApp", targets: ["My5470cApp"]),
    ],
    targets: [
        // Pure, platform-light scanning engine — no UI, no hardware in tests.
        .target(name: "ScanKit"),
        // SwiftUI macOS app (run with `swift run My5470cApp`).
        .executableTarget(
            name: "My5470cApp", dependencies: ["ScanKit"],
            resources: [.process("Resources")]),
        // Fixtures captured from the real 5470c (scanimage -L / --help) drive these tests.
        .testTarget(
            name: "ScanKitTests", dependencies: ["ScanKit"],
            resources: [.copy("Fixtures")]),
    ],
    // Swift 6 language mode: strict concurrency on from day one.
    swiftLanguageModes: [.v6]
)
