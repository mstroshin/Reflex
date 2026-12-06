// swift-tools-version: 6.2
import PackageDescription

let strictSwift: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .treatAllWarnings(as: .error),
]

// The desktop host on SwiftCrossUI. SwiftPM builds every platform's DefaultBackend dependency, so
// set SCUI_DEFAULT_BACKEND to the toolkit:
// reflex:if linux
// GtkBackend for Linux (GTK 4), which also runs on a Mac with GTK from Homebrew;
// reflex:end
// reflex:if windows
// WinUIBackend for Windows (WinUI 3).
// reflex:end
let package = Package(
    name: "AppDesktop",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(path: "../core"),
        .package(url: "https://github.com/moreSwift/swift-cross-ui", exact: "0.11.0"),
    ],
    targets: [
        .executableTarget(
            name: "AppDesktop",
            dependencies: [
                "ReflexDebugServer",
                .product(name: "AppCore", package: "core"),
                .product(name: "AppIntrospection", package: "core"),
                .product(name: "AppStorage", package: "core"),
                .product(name: "SwiftCrossUI", package: "swift-cross-ui"),
                .product(name: "DefaultBackend", package: "swift-cross-ui"),
            ],
            swiftSettings: strictSwift
        ),
        // The debug introspection server: loopback NDJSON on POSIX sockets or Winsock.
        .target(name: "ReflexDebugServer", swiftSettings: strictSwift),
    ]
)
