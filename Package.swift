// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "EGECore",
    platforms: [.macOS(.v14)],
    products: [.library(name: "EGE", targets: ["EGE"])],
    targets: [
        .target(name: "EGE", path: "Domain", exclude: ["ImportService.swift"]),
        .testTarget(name: "EGETests", dependencies: ["EGE"], path: "Tests")
    ]
)
