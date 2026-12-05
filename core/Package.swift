// swift-tools-version: 6.2
import PackageDescription

/// Every Reflex target builds in the Swift 6 language mode with complete concurrency checking,
/// the remaining concurrency upcoming features and warnings treated as errors.
let strictSwift: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .treatAllWarnings(as: .error),
]

let package = Package(
    name: "Reflex",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "InventoryCore", targets: ["InventoryCore"]),
        .library(name: "InventoryIntrospection", targets: ["InventoryIntrospection"]),
        .library(name: "InventoryStorage", targets: ["InventoryStorage"]),
        .executable(name: "reflex-swift", targets: ["ReflexCLI"]),
    ],
    targets: [
        // Embedded Swift subset: no Foundation, no reflection, no Codable, no weak references.
        .target(name: "InventoryCore", swiftSettings: strictSwift),
        .target(name: "ReflexJSON", swiftSettings: strictSwift),
        .target(name: "IntrospectionKit", dependencies: ["ReflexJSON"], swiftSettings: strictSwift),
        .target(
            name: "InventoryIntrospection",
            dependencies: ["InventoryCore", "IntrospectionKit", "ReflexJSON"],
            swiftSettings: strictSwift
        ),
        // Hosts with a file system and Foundation.
        .target(name: "InventoryStorage", dependencies: ["InventoryCore"], swiftSettings: strictSwift),
        .executableTarget(
            name: "ReflexCLI",
            dependencies: ["InventoryCore", "InventoryIntrospection"],
            swiftSettings: strictSwift
        ),
        .testTarget(name: "ReflexJSONTests", dependencies: ["ReflexJSON"], swiftSettings: strictSwift),
    ]
)
