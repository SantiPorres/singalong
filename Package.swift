// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Singalong",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Singalong", path: "Sources/Singalong")
    ]
)
