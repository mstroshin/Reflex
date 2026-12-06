// swift-tools-version: 6.4
import PackageDescription

/// The Web host: the whole interface in Swift with ElementaryUI, built for Embedded Swift in WebAssembly.
let package = Package(
    name: "AppWeb",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(path: "../core"),
        .package(url: "https://github.com/elementary-swift/elementary-ui", exact: "0.9.2"),
        .package(url: "https://github.com/swiftwasm/JavaScriptKit", "0.63.1"..<"0.64.0"),
    ],
    targets: [
        .executableTarget(
            name: "AppWeb",
            dependencies: [
                .product(name: "AppCore", package: "core"),
                .product(name: "AppIntrospection", package: "core"),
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
