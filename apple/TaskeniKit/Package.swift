// swift-tools-version: 6.0
// TaskeniKit: code shared by the macOS and iOS apps and their extensions — REST API client,
// models, the quick-add parser port, Keychain token store, the web-bridge contract, the offline
// queue, widget snapshot storage and Live Activity attributes. No third-party dependencies.
import PackageDescription

let package = Package(
    name: "TaskeniKit",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "TaskeniKit", targets: ["TaskeniKit"]),
    ],
    targets: [
        .target(name: "TaskeniKit"),
        .testTarget(
            name: "TaskeniKitTests",
            dependencies: ["TaskeniKit"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
