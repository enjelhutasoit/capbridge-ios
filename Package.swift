// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CapBridge-iOS",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "CXBridgeCore", targets: ["CXBridgeCore"]),
        .library(name: "CXAuthAndScopeKit", targets: ["CXAuthAndScopeKit"]),
        .library(name: "CXTelemetryAndStability", targets: ["CXTelemetryAndStability"])
    ],
    targets: [
        .target(name: "CXBridgeCore", path: "Packages/CXBridgeCore/Sources/CXBridgeCore"),
        .target(name: "CXAuthAndScopeKit", path: "Packages/CXAuthAndScopeKit/Sources/CXAuthAndScopeKit"),
        .target(name: "CXTelemetryAndStability", path: "Packages/CXTelemetryAndStability/Sources/CXTelemetryAndStability"),
        .testTarget(name: "CXBridgeCoreTests", dependencies: ["CXBridgeCore"], path: "Packages/CXBridgeCore/Tests/CXBridgeCoreTests")
    ],
    swiftLanguageModes: [.v6]
)
