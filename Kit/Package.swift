// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Kit",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        .library(name: "PhotoReading", targets: ["PhotoReading"]),
        .library(name: "Albums", targets: ["Albums"]),
        .library(name: "Sharing", targets: ["Sharing"]),
    ],
    targets: [
        .target(
            name: "PhotoReading",
            resources: [.copy("Resources/siglip2.mlpackage"), .copy("Resources/activities.json")]),
        .target(
            name: "Albums", dependencies: ["PhotoReading"],
            resources: [.copy("Resources/towns.bin"), .copy("Resources/parks.bin")]),
        .target(name: "Sharing", dependencies: ["Albums", "PhotoReading"]),
        .testTarget(name: "KitTests", dependencies: ["PhotoReading", "Albums", "Sharing"]),
    ]
)
