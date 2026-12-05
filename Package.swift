// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GrowthOS",
    defaultLocalization: "zh-Hans",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "GrowthOS", targets: ["GrowthOSApp"]),
        .library(name: "GrowthOSCore", targets: ["GrowthOSCore"]),
        .executable(name: "growthos-tests", targets: ["growthos-tests"]),
    ],
    targets: [
        .target(
            name: "GrowthOSCore",
            path: "Sources/GrowthOSCore",
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .executableTarget(
            name: "GrowthOSApp",
            dependencies: ["GrowthOSCore"],
            path: "Sources/GrowthOSApp",
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .executableTarget(
            name: "growthos-tests",
            dependencies: ["GrowthOSCore"],
            path: "Sources/growthos-tests",
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
    ]
)
