// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BeadsApp",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "BeadsApp", path: "Sources/BeadsApp")
    ]
)
