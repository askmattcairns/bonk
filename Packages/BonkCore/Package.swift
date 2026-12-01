// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BonkCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "BonkCore", targets: ["BonkCore"]),
    ],
    targets: [
        .target(name: "BonkCore"),
        .testTarget(name: "BonkCoreTests", dependencies: ["BonkCore"]),
    ]
)
