// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "SeekXKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SeekXCore", targets: ["SeekXCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/scinfu/SwiftSoup.git", exact: "2.14.5"),
    ],
    targets: [
        .target(name: "CommonMark", exclude: ["LICENSE"], resources: [.copy("Resources/entities.txt")]),
        .target(name: "SeekXCore", dependencies: ["CommonMark", "SwiftSoup"]),
    ]
)
