// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Elite",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "EliteCore", targets: ["EliteCore"]),
        .executable(name: "EliteApp", targets: ["EliteApp"])
    ],
    dependencies: [
        .package(url: "https://github.com/Redbreva/BBCGameKit.git", from: "1.2.0"),
    ],
    targets: [
        .target(
            name: "EliteCore",
            path: "Sources/EliteCore"
        ),
        .executableTarget(
            name: "EliteApp",
            dependencies: [
                "EliteCore",
                .product(name: "BBCAppShell", package: "BBCGameKit"),
                .product(name: "BBCController", package: "BBCGameKit"),
                .product(name: "BBCIconMask", package: "BBCGameKit"),
            ],
            path: "Sources/EliteApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("GameController"),
                .linkedFramework("CoreHaptics")
            ]
        ),
        .testTarget(
            name: "EliteCoreTests",
            dependencies: ["EliteCore"],
            path: "Tests/EliteCoreTests"
        )
    ]
)
