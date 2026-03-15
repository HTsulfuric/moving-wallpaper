// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "moving-wallpaper",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "moving-wallpaper",
            path: "Sources/moving-wallpaper"
        )
    ]
)
