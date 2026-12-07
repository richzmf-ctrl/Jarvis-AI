// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "JarvisKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "JarvisKit", targets: ["JarvisKit"])],
    targets: [
        .target(name: "JarvisKit", linkerSettings: [.linkedLibrary("sqlite3")]),
        .testTarget(name: "JarvisKitTests", dependencies: ["JarvisKit"])
    ]
)
