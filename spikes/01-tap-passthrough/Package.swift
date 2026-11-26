// swift-tools-version: 6.0
// Spike 1: process tap + private aggregate device passthrough. Throwaway code.
import PackageDescription

let package = Package(
    name: "TapPassthrough",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(
            name: "TapPassthrough",
            swiftSettings: [.unsafeFlags(["-Ounchecked"])]
        )
    ]
)
