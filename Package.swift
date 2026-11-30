// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Rooibos",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/Defaults", exact: "9.0.9"),
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", exact: "3.1.0"),
    ],
    targets: [
        .executableTarget(
            name: "Rooibos",
            dependencies: ["Defaults", "KeyboardShortcuts"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "RooibosTests",
            dependencies: ["Rooibos"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
