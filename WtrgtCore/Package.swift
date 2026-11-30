// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "WtrgtCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "WtrgtCore", targets: ["WtrgtCore"]),
    ],
    targets: [
        .target(name: "WtrgtCore"),
        .testTarget(
            name: "WtrgtCoreTests",
            dependencies: ["WtrgtCore"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
