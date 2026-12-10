// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "WAVE",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "WAVE", targets: ["WAVE"])
    ],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "WAVE",
            dependencies: [],
            path: "Sources",
            resources: [],
            swiftSettings: [
                .unsafeFlags(["-Xfrontend", "-disable-availability-checking"])
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Vision"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("ApplicationServices")
            ]
        )
    ]
)