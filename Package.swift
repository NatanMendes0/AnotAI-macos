// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AnotAI",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "AnotAI",
            path: "Sources/AnotAI"
        ),
        .testTarget(
            name: "AnotAITests",
            dependencies: ["AnotAI"],
            path: "Tests/AnotAITests"
        ),
    ]
)
