// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "SeekXKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CommonMark", targets: ["CommonMark"]),
    ],
    targets: [
        .target(name: "CommonMark", exclude: ["LICENSE"], resources: [.copy("Resources/entities.txt")]),
    ]
)
