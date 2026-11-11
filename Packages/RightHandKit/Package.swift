// swift-tools-version: 6.2
import PackageDescription

// 设置 App、访达扩展、后台服务共用的代码：数据模型、XPC 协议、路径处理等。
// 这里不放任何界面代码，方便直接用 `swift test` 跑单元测试。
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
