// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Juice",
    platforms: [.macOS(.v13)],
    products: [.library(name: "JuiceKit", targets: ["JuiceKit"])],
    targets: [
        .target(name: "JuiceKit"),
        .testTarget(name: "JuiceKitTests", dependencies: ["JuiceKit"]),
    ]
)
