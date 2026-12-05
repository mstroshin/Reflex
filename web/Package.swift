// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "ReflexWeb",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(path: "../core"),
        .package(url: "https://github.com/elementary-swift/elementary-ui", exact: "0.9.2"),
        .package(url: "https://github.com/swiftwasm/JavaScriptKit", "0.63.1"..<"0.64.0"),
    ],
    targets: [
        .executableTarget(
            name: "ReflexWeb",
            dependencies: [
                .product(name: "InventoryCore", package: "core"),
                .product(name: "InventoryIntrospection", package: "core"),
                .product(name: "ElementaryUI", package: "elementary-ui"),
                .product(name: "JavaScriptKit", package: "JavaScriptKit"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .treatAllWarnings(as: .error),
            ]
        ),
    ]
)
