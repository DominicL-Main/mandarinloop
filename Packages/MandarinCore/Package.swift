// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MandarinCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "MandarinCore", targets: ["MandarinCore"])],
    targets: [
        .target(
            name: "MandarinCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "MandarinCoreTests",
            dependencies: ["MandarinCore"],
            resources: [.copy("Fixtures")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
