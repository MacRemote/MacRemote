// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "MacRemoteKit",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "MacRemoteKit", targets: ["MacRemoteKit"]),
        .library(name: "MacRemoteDesign", targets: ["MacRemoteDesign"]),
    ],
    targets: [
        .target(name: "MacRemoteKit"),
        .target(
            name: "MacRemoteDesign",
            dependencies: ["MacRemoteKit"],
            resources: [
                .copy("Resources/KodeMono.ttf"),
                .copy("Resources/OFL.txt"),
            ]),
        .testTarget(name: "MacRemoteKitTests", dependencies: ["MacRemoteKit"]),
        .testTarget(name: "MacRemoteDesignTests", dependencies: ["MacRemoteDesign"]),
    ]
)
