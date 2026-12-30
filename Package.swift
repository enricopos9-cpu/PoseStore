// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PoseCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "PoseCore", targets: ["PoseCore"])],
    dependencies: [.package(url: "https://github.com/weichsel/ZIPFoundation.git", exact: "0.9.21")],
    targets: [
        .target(name: "PoseCore", dependencies: ["ZIPFoundation"]),
        .testTarget(name: "PoseCoreTests", dependencies: ["PoseCore", "ZIPFoundation"])
    ]
)
