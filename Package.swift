// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DesktopPet",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "DesktopPet",
            path: "Sources/DesktopPet",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
