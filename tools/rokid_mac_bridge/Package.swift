// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RokidGodotBridge",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/angkaworn-dotcom/rokid-spatial.git", revision: "e35a458ce2ef39b095ffa4a1ae358f75cd57fb91")
    ],
    targets: [
        .executableTarget(
            name: "RokidGodotBridge",
            dependencies: [.product(name: "RokidKit", package: "rokid-spatial")]
        )
    ]
)
