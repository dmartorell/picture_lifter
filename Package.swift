// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PictureLifter",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "PictureLifterCore", targets: ["PictureLifterCore"]),
        .library(name: "PictureLifterUI", targets: ["PictureLifterUI"]),
        .executable(name: "PictureLifterIPhone", targets: ["PictureLifterIPhone"]),
        .executable(name: "PictureLifterMac", targets: ["PictureLifterMac"])
    ],
    targets: [
        .target(name: "PictureLifterCore"),
        .target(name: "PictureLifterUI", dependencies: ["PictureLifterCore"]),
        .executableTarget(name: "PictureLifterIPhone", dependencies: ["PictureLifterCore"]),
        .executableTarget(name: "PictureLifterMac", dependencies: ["PictureLifterCore"]),
        .testTarget(name: "PictureLifterCoreTests", dependencies: ["PictureLifterCore", "PictureLifterUI"])
    ]
)
