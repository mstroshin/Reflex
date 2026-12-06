// swift-tools-version: 6.2
import PackageDescription

/// The Swift core for Android. jextract (swift-java, JNI mode) generates the Java classes that the
/// Kotlin app calls; the Gradle module in this folder builds the shared libraries for each ABI.
let package = Package(
    name: "InventoryBridge",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "InventoryBridge", type: .dynamic, targets: ["InventoryBridge"]),
    ],
    dependencies: [
        .package(path: "../../core"),
        .package(url: "https://github.com/swiftlang/swift-java", exact: "0.7.0"),
    ],
    targets: [
        .target(
            name: "InventoryBridge",
            dependencies: [
                .product(name: "InventoryCore", package: "core"),
                .product(name: "InventoryIntrospection", package: "core"),
                .product(name: "InventoryStorage", package: "core"),
                .product(name: "SwiftJava", package: "swift-java"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .treatAllWarnings(as: .error),
            ],
            plugins: [
                .plugin(name: "JExtractSwiftPlugin", package: "swift-java"),
            ]
        ),
    ]
)
