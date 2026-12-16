// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Rush",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(
            name: "RushCore",
            targets: ["RushCore"]
        ),
        .executable(
            name: "Rush",
            targets: ["Rush"]
        )
    ],
    targets: [
        .target(
            name: "RushCore",
            path: "Sources/RushCore",
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("MediaPlayer"),
                .linkedFramework("Network"),
                .linkedFramework("JavaScriptCore"),
                .linkedFramework("Security"),
                .linkedFramework("CryptoKit")
            ]
        ),
        .executableTarget(
            name: "Rush",
            dependencies: ["RushCore"],
            path: "Sources/Rush",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("WebKit")
            ]
        ),
        .testTarget(
            name: "RushTests",
            dependencies: ["RushCore"],
            path: "Tests/RushTests"
        )
    ]
)
