// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "MacRemoteKit",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "MacRemoteKit", targets: ["MacRemoteKit"])
    ],
    targets: [
        .target(name: "MacRemoteKit"),
        .testTarget(name: "MacRemoteKitTests", dependencies: ["MacRemoteKit"]),
    ]
)
