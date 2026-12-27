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
                .linkedFramework("Accelerate"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AVKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("CoreImage"),
                .linkedFramework("CoreText"),
                .linkedFramework("NaturalLanguage"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
