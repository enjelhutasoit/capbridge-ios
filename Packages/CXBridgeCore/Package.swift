// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CXBridgeCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "CXBridgeCore", targets: ["CXBridgeCore"])
    ],
    targets: [
        .target(name: "CXBridgeCore", path: "Sources/CXBridgeCore"),
        .testTarget(name: "CXBridgeCoreTests", dependencies: ["CXBridgeCore"])
    ],
    swiftLanguageModes: [.v6]
)
