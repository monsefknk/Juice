// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Juice",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "juice", targets: ["juice"])],
    targets: [
        .target(name: "JuiceKit"),
        .executableTarget(name: "juice", dependencies: ["JuiceKit"]),
        .testTarget(name: "JuiceKitTests", dependencies: ["JuiceKit"]),
    ]
)
