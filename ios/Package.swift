// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Reflex",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "InventoryCore", targets: ["InventoryCore"]),
        .library(name: "InventoryIntrospection", targets: ["InventoryIntrospection"]),
        .executable(name: "reflex-swift", targets: ["ReflexCLI"]),
    ],
    targets: [
        .target(name: "InventoryCore"),
        .target(name: "IntrospectionKit"),
        .target(name: "InventoryIntrospection", dependencies: ["InventoryCore", "IntrospectionKit"]),
        .executableTarget(name: "ReflexCLI", dependencies: ["InventoryCore", "InventoryIntrospection"]),
    ]
)
