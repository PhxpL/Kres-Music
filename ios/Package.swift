// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "KresMusicIOS",
    platforms: [
        .iOS(.v26)
    ],
    products: [
        .library(
            name: "KresMusicIOS",
            targets: ["KresMusicIOS"]
        )
    ],
    dependencies: [
        .package(path: "..")
    ],
    targets: [
        .target(
            name: "KresMusicIOS",
            dependencies: [
                .product(name: "RushCore", package: "ytplayer"),
                .product(name: "KresCoreBindings", package: "ytplayer")
            ],
            path: "Sources/KresMusicIOS"
        )
    ]
)
