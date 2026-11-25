// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "TabsManager",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "TabsManager", targets: ["TabsManager"])
    ],
    targets: [
        .target(name: "TabsManagerCore"),
        .executableTarget(
            name: "TabsManager",
            dependencies: ["TabsManagerCore"]
        ),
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
