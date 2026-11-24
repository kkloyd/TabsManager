// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "TabShelf",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "TabShelf", targets: ["TabShelf"])
    ],
    targets: [
        .target(name: "TabShelfCore"),
        .executableTarget(
            name: "TabShelf",
            dependencies: ["TabShelfCore"]
        ),
        .testTarget(
            name: "TabShelfCoreTests",
            dependencies: ["TabShelfCore"]
        ),
        .testTarget(
            name: "TabShelfTests",
            dependencies: ["TabShelf", "TabShelfCore"]
        )
    ]
)
