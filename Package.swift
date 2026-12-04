// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Elite",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "EliteCore", targets: ["EliteCore"])
    ],
    targets: [
        .target(
            name: "EliteCore",
            path: "Sources/EliteCore"
        ),
        .testTarget(
            name: "EliteCoreTests",
            dependencies: ["EliteCore"],
            path: "Tests/EliteCoreTests"
        )
    ]
)
