// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Rush",
    platforms: [
        .macOS(.v26),
        .iOS(.v26)
    ],
    products: [
        .library(
            name: "RushCore",
            targets: ["RushCore"]
        ),
        .library(
            name: "KresCoreBindings",
            targets: ["KresCoreBindings"]
        ),
        .executable(
            name: "Rush",
            targets: ["Rush"]
        )
    ],
    targets: [
        .binaryTarget(
            name: "KresCoreFFI",
            path: "build/KresCoreFFI.xcframework"
        ),
        .target(
            name: "KresCoreBindings",
            dependencies: ["KresCoreFFI"],
            path: "Sources/KresCoreBindings"
        ),
        .target(
            name: "RushCore",
            path: "Sources/RushCore",
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("Accelerate"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("MediaPlayer"),
                .linkedFramework("Network"),
                .linkedFramework("JavaScriptCore"),
                .linkedFramework("Security"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .executableTarget(
            name: "Rush",
            dependencies: ["RushCore", "KresCoreBindings"],
            path: "Sources/Rush",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreImage"),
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
