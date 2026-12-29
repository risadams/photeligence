// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PhotoProbe",
    platforms: [.macOS("27.0")],
    dependencies: [.package(path: "../../Kit")],
    targets: [
        .target(name: "ProbeCore", dependencies: [.product(name: "PhotoReading", package: "Kit")]),
        .executableTarget(name: "PhotoProbe", dependencies: ["ProbeCore", .product(name: "PhotoReading", package: "Kit")]),
        .testTarget(name: "ProbeCoreTests", dependencies: ["ProbeCore"]),
    ]
)
