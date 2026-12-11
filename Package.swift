// swift-tools-version:6.0
import PackageDescription

// HubCore：啟動器的純邏輯（作品清單、版本比較、狀態判斷），可在 Linux 上測試。
let package = Package(
    name: "HubCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "HubCore", targets: ["HubCore"])
    ],
    targets: [
        .target(name: "HubCore"),
        .testTarget(name: "HubCoreTests", dependencies: ["HubCore"])
    ]
)
