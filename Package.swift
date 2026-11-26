// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "TabsManager",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "TabsManager", targets: ["TabsManager"]),
        .executable(name: "TabsManagerBridge", targets: ["TabsManagerBridge"])
    ],
    targets: [
        .target(name: "TabsManagerCore"),
        .executableTarget(
            name: "TabsManager",
            dependencies: ["TabsManagerCore"]
        ),
        // The Firefox/Zen native messaging host, installed inside the app bundle.
        .executableTarget(name: "TabsManagerBridge"),
        .testTarget(
            name: "TabsManagerCoreTests",
            dependencies: ["TabsManagerCore"]
        ),
        .testTarget(
            name: "TabsManagerTests",
            dependencies: ["TabsManager", "TabsManagerCore"]
        )
    ]
)
