// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RightHandKit",
    defaultLocalization: "zh-Hans",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "RightHandKit", targets: ["RightHandKit"]),
    ],
    targets: [
        .target(name: "RightHandKit", resources: [.process("Resources")]),
        .testTarget(name: "RightHandKitTests", dependencies: ["RightHandKit"]),
    ]
)
