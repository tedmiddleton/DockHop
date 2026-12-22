// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DockHop",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "DockHopCore",
            targets: ["DockHopCore"]
        ),
        .executable(
            name: "DockHop",
            targets: ["DockHop"]
        )
    ],
    targets: [
        .target(
            name: "DockHopCore",
            path: "Sources/DockHopCore"
        ),
        .executableTarget(
            name: "DockHop",
            dependencies: ["DockHopCore"],
            path: "Sources/DockHop"
        ),
        .testTarget(
            name: "DockHopCoreTests",
            dependencies: ["DockHopCore"],
            path: "Tests/DockHopCoreTests"
        )
    ]
)
