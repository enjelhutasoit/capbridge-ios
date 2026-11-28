// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CXTelemetryAndStability",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "CXTelemetryAndStability", targets: ["CXTelemetryAndStability"])
    ],
    targets: [
        .target(name: "CXTelemetryAndStability", path: "Sources/CXTelemetryAndStability")
    ],
    swiftLanguageModes: [.v6]
)
