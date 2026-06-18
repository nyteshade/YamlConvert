// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "YAMLConvert",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.3.0"),
    ],
    targets: [
        .executableTarget(
            name: "YAMLConvert",
            dependencies: [
                .product(name: "Yams", package: "Yams"),
            ],
            path: "Sources/YAMLConvert"
        ),
        .testTarget(
            name: "YAMLConvertTests",
            dependencies: ["YAMLConvert"],
            path: "Tests/YAMLConvertTests"
        ),
    ]
)
