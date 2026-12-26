// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LyricWall",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "LyricWall", targets: ["LyricWall"])
    ],
    targets: [
        .executableTarget(
            name: "LyricWall",
            path: "Sources/LyricWall",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AVKit"),
                .linkedFramework("CoreImage"),
                .linkedFramework("CoreText"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
