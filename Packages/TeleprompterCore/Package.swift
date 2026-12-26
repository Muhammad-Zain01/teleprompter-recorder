// swift-tools-version: 6.2
import PackageDescription

// The core of the app: models, file rules, saving and export.
// It has no UI, camera or window code, so it can be tested quickly.
let package = Package(
    name: "TeleprompterCore",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "TeleprompterCore", targets: ["TeleprompterCore"])
    ],
    targets: [
        .target(name: "TeleprompterCore"),
        .testTarget(name: "TeleprompterCoreTests", dependencies: ["TeleprompterCore"])
    ]
)
