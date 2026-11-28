// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CXAuthAndScopeKit",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "CXAuthAndScopeKit", targets: ["CXAuthAndScopeKit"])
    ],
    targets: [
        .target(name: "CXAuthAndScopeKit", path: "Sources/CXAuthAndScopeKit")
    ],
    swiftLanguageModes: [.v6]
)
