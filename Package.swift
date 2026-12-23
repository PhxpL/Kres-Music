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
                .linkedFramework("Security"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .target(
            name: "KresShared",
            path: "Sources/KresShared"
        ),
        .executableTarget(
            name: "Rush",
            dependencies: ["RushCore", "KresCoreBindings", "KresShared"],
            path: "Sources/Rush",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreImage"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("WebKit"),
                .linkedFramework("WidgetKit")
            ]
        ),
        // Scripts/bundle-app.sh wraps this in a .appex, which starts at NSExtensionMain.
        .executableTarget(
            name: "KresWidget",
            dependencies: ["KresShared"],
            path: "Sources/KresWidget",
            swiftSettings: [.unsafeFlags(["-application-extension"])],
            linkerSettings: [
                .linkedFramework("WidgetKit"),
                .linkedFramework("SwiftUI"),
                .unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"])
            ]
        ),
        .testTarget(
            name: "RushTests",
            dependencies: ["RushCore", "KresShared"],
            path: "Tests/RushTests"
        )
    ]
)
