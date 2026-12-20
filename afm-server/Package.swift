// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "AFMServer",
    platforms: [.macOS("27.0")],    dependencies: [
        .package(url: "https://github.com/vapor/vapor.git", from: "4.115.0")
    ],
    targets: [
        .executableTarget(
            name: "AFMServer",
            dependencies: [.product(name: "Vapor", package: "vapor")]
        )
    ]
)
