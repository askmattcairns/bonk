// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BonkCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "BonkCore", targets: ["BonkCore"]),
        // The real git history adapter: shells out to `git`. Kept out of the core.
        .library(name: "BonkGit", targets: ["BonkGit"]),
    ],
    targets: [
        .target(name: "BonkCore"),
        .target(name: "BonkGit", dependencies: ["BonkCore"]),
        .testTarget(name: "BonkCoreTests", dependencies: ["BonkCore"]),
        .testTarget(name: "BonkGitTests", dependencies: ["BonkGit", "BonkCore"]),
    ]
)
