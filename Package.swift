// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Kit",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "Kit", targets: ["Kit"])],
    targets: [
        .target(name: "KitCore"),
        .executableTarget(name: "Kit", dependencies: ["KitCore"]),
        .testTarget(name: "KitCoreTests", dependencies: ["KitCore"]),
        .testTarget(name: "KitTests", dependencies: ["Kit"])
    ]
)
