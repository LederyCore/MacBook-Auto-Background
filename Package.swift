// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LidAwake",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "LidAwake", targets: ["LidAwake"]),
        .library(name: "LidAwakeCore", targets: ["LidAwakeCore"])
    ],
    targets: [
        .target(
            name: "LidAwakeCore",
            path: "Sources/LidAwakeCore"
        ),
        .executableTarget(
            name: "LidAwake",
            dependencies: ["LidAwakeCore"],
            path: "Sources/LidAwake",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("Security"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .testTarget(
            name: "LidAwakeCoreTests",
            dependencies: ["LidAwakeCore"],
            path: "Tests/LidAwakeCoreTests"
        )
    ]
)
