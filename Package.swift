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
        .library(
            name: "KresCoreBindings",
            targets: ["KresCoreBindings"]
        ),
        .library(
            name: "KresUI",
            targets: ["KresUI"]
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
        // Signalsmith Stretch (MIT) with a C face; moves a song to another key.
        .target(
            name: "KresStretch",
            path: "Sources/KresStretch"
        ),
        .target(
            name: "RushCore",
            dependencies: ["KresStretch", "KresShared"],
            path: "Sources/RushCore",
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("Accelerate"),
                .linkedFramework("CoreAudio", .when(platforms: [.macOS])),
                .linkedFramework("CoreMedia"),
                .linkedFramework("MediaPlayer"),
                .linkedFramework("Network"),
                .linkedFramework("Security"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("ShazamKit"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .target(
            name: "KresShared",
            path: "Sources/KresShared"
        ),
        // The Mac program: only what starts the app. The rest is in KresUI.
        .executableTarget(
            name: "Rush",
            dependencies: ["KresUI"],
            path: "Sources/Rush"
        ),
        .target(
            name: "KresUI",
            dependencies: ["RushCore", "KresCoreBindings", "KresShared"],
            path: "Sources/KresUI",
            linkerSettings: [
                .linkedFramework("AppKit", .when(platforms: [.macOS])),
                .linkedFramework("AVKit"),
                .linkedFramework("Carbon", .when(platforms: [.macOS])),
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
        ),
        .testTarget(
            name: "KresUITests",
            dependencies: ["KresUI"],
            path: "Tests/KresUITests"
        )
    ],
    cxxLanguageStandard: .cxx17
)
