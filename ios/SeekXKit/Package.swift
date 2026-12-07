// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "SeekXKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SeekXCore", targets: ["SeekXCore"]),
        .library(name: "SeekXUI", targets: ["SeekXUI"]),
        .library(name: "SeekXData", targets: ["SeekXData"]),
    ],
    dependencies: [
        .package(url: "https://github.com/scinfu/SwiftSoup.git", exact: "2.14.5"),
    ],
    targets: [
        .target(name: "CommonMark", exclude: ["LICENSE"], resources: [.copy("Resources/entities.txt")]),
        .target(name: "SeekXCore", dependencies: ["CommonMark", "SwiftSoup"]),
        .target(name: "SeekXUI", dependencies: ["SeekXCore"], resources: [.process("Resources")], swiftSettings: [.defaultIsolation(MainActor.self)]),
        .target(name: "SeekXData", dependencies: ["SeekXCore"], swiftSettings: [.defaultIsolation(MainActor.self)]),
    ]
)
