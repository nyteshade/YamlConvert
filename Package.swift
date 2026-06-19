// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Transmute",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.3.0"),
        .package(url: "https://github.com/LebJe/TOMLKit.git", from: "0.6.0"),
        .package(url: "https://github.com/toon-format/toon-swift.git", from: "0.4.0"),
        .package(url: "https://github.com/a2/MessagePack.swift", from: "4.0.0"),
        .package(url: "https://github.com/valpackett/SwiftCBOR.git", from: "0.4.0"),
    ],
    targets: [
        .executableTarget(
            name: "Transmute",
            dependencies: [
                .product(name: "Yams", package: "Yams"),
                .product(name: "TOMLKit", package: "TOMLKit"),
                .product(name: "ToonFormat", package: "toon-swift"),
                .product(name: "MessagePack", package: "MessagePack.swift"),
                .product(name: "SwiftCBOR", package: "SwiftCBOR"),
            ],
            path: "Sources/Transmute"
        ),
        .testTarget(
            name: "TransmuteTests",
            dependencies: ["Transmute"],
            path: "Tests/TransmuteTests"
        ),
    ]
)
