// swift-tools-version: 6.2
import PackageDescription

/// Every target builds in the Swift 6 language mode with complete concurrency checking, the remaining
/// concurrency upcoming features and warnings treated as errors. Hosts use the same settings.
let strictSwift: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .treatAllWarnings(as: .error),
]

let package = Package(
    name: "Core",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "AppCore", targets: ["AppCore"]),
        .library(name: "AppIntrospection", targets: ["AppIntrospection"]),
        .library(name: "AppStorage", targets: ["AppStorage"]),
        .executable(name: "reflex-cli", targets: ["ReflexCLI"]),
    ],
    targets: [
        // The Core: screens, actions, navigation and the contracts of its dependencies.
        // Embedded Swift subset: no Foundation, reflection, Codable or weak references.
        .target(name: "AppCore", swiftSettings: strictSwift),
        // Introspection: the JSON contract that the headless CLI and every debug socket answer.
        .target(name: "ReflexJSON", swiftSettings: strictSwift),
        .target(name: "IntrospectionKit", dependencies: ["ReflexJSON"], swiftSettings: strictSwift),
        .target(
            name: "AppIntrospection",
            dependencies: ["AppCore", "IntrospectionKit", "ReflexJSON"],
            swiftSettings: strictSwift
        ),
        // Dependencies for hosts with a file system and Foundation.
        .target(name: "AppStorage", dependencies: ["AppCore"], swiftSettings: strictSwift),
        // The headless host: NDJSON on stdin and stdout, data from a fixture.
        .executableTarget(
            name: "ReflexCLI",
            dependencies: ["AppCore", "AppIntrospection"],
            swiftSettings: strictSwift
        ),
        .testTarget(name: "AppCoreTests", dependencies: ["AppCore"], swiftSettings: strictSwift),
        .testTarget(name: "ReflexJSONTests", dependencies: ["ReflexJSON"], swiftSettings: strictSwift),
    ]
)
