// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PictureLifter",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "PictureLifterCore", targets: ["PictureLifterCore"]),
        .library(name: "PictureLifterUI", targets: ["PictureLifterUI"])
    ],
    targets: [
        .target(name: "PictureLifterCore"),
        .target(name: "PictureLifterUI", dependencies: ["PictureLifterCore"]),
        .testTarget(name: "PictureLifterCoreTests", dependencies: ["PictureLifterCore", "PictureLifterUI"])
    ]
)
