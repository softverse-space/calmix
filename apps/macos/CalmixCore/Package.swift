// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CalmixCore",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "CalmixCore", targets: ["CalmixCore"]),
    ],
    targets: [
        .target(name: "CalmixCore"),
        .testTarget(name: "CalmixCoreTests", dependencies: ["CalmixCore"]),
    ]
)
