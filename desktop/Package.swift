// swift-tools-version: 6.2
import PackageDescription

let strictSwift: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .treatAllWarnings(as: .error),
]

/// Linux (GTK 4) and Windows (WinUI 3) host. SwiftCrossUI's DefaultBackend picks the native toolkit.
let package = Package(
    name: "ReflexDesktop",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(path: "../core"),
        .package(url: "https://github.com/moreSwift/swift-cross-ui", exact: "0.11.0"),
    ],
    targets: [
        .executableTarget(
            name: "ReflexDesktop",
            dependencies: [
                "ReflexDebugServer",
                .product(name: "InventoryCore", package: "core"),
                .product(name: "InventoryIntrospection", package: "core"),
                .product(name: "InventoryStorage", package: "core"),
                .product(name: "SwiftCrossUI", package: "swift-cross-ui"),
                .product(name: "DefaultBackend", package: "swift-cross-ui"),
            ],
            swiftSettings: strictSwift
        ),
        // Loopback NDJSON server on POSIX sockets or Winsock, shared by the Linux and Windows builds.
        .target(name: "ReflexDebugServer", swiftSettings: strictSwift),
    ]
)
