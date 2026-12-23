// swift-tools-version: 6.2

import PackageDescription

/// 每个文件用到别的模块里的东西，都要自己写上那个模块的导入，少写了编不过（Swift 7 起默认这样）
let strictImports = SwiftSetting.enableUpcomingFeature("MemberImportVisibility")

let package = Package(
    name: "SeekXKit",
    platforms: [.iOS(.v16), .macOS(.v14)],
    products: [
        .library(name: "SeekXCore", targets: ["SeekXCore"]),
        .library(name: "SeekXUI", targets: ["SeekXUI"]),
        .library(name: "SeekXData", targets: ["SeekXData"]),
        .library(name: "SeekXAccount", targets: ["SeekXAccount"]),
        .library(name: "SeekXHome", targets: ["SeekXHome"]),
        .library(name: "SeekXPost", targets: ["SeekXPost"]),
        .library(name: "SeekXMessages", targets: ["SeekXMessages"]),
        .library(name: "SeekXProfile", targets: ["SeekXProfile"]),
        .library(name: "SeekXEditor", targets: ["SeekXEditor"]),
        .library(name: "SeekXNewPost", targets: ["SeekXNewPost"]),
        .library(name: "SeekXLottery", targets: ["SeekXLottery"]),
        .library(name: "SeekXImageHost", targets: ["SeekXImageHost"]),
    ],
    dependencies: [
        .package(url: "https://github.com/scinfu/SwiftSoup.git", exact: "2.14.5"),
        .package(url: "https://github.com/swhitty/SwiftDraw.git", exact: "0.31.0"),
    ],
    targets: [
        .target(name: "CommonMark", exclude: ["LICENSE"], resources: [.copy("Resources/entities.txt")], swiftSettings: [strictImports]),
        .target(name: "SeekXCore", dependencies: ["CommonMark", "SwiftSoup"], swiftSettings: [strictImports]),
        .target(name: "SeekXUI", dependencies: ["SeekXCore"], resources: [.process("Resources")], swiftSettings: [.defaultIsolation(MainActor.self), strictImports]),
        .binaryTarget(name: "SeekXTLS", path: "Frameworks/SeekXTLS.xcframework"),
        .target(
            name: "SeekXData",
            dependencies: ["SeekXCore", "SwiftDraw", "SeekXTLS"],
            swiftSettings: [.defaultIsolation(MainActor.self), strictImports],
            linkerSettings: [.linkedFramework("Security"), .linkedLibrary("iconv")]
        ),
        .target(name: "SeekXAccount", dependencies: ["SeekXCore", "SeekXUI", "SeekXData", "SeekXEditor"], resources: [.process("Resources")], swiftSettings: [.defaultIsolation(MainActor.self), strictImports]),
        .target(name: "SeekXHome", dependencies: ["SeekXCore", "SeekXUI", "SeekXData"], resources: [.process("Resources")], swiftSettings: [.defaultIsolation(MainActor.self), strictImports]),
        .target(name: "SeekXEditor", dependencies: ["SeekXCore", "SeekXUI", "SeekXData"], resources: [.process("Resources")], swiftSettings: [.defaultIsolation(MainActor.self), strictImports]),
        .target(name: "SeekXPost", dependencies: ["SeekXCore", "SeekXUI", "SeekXData", "SeekXEditor"], resources: [.process("Resources")], swiftSettings: [.defaultIsolation(MainActor.self), strictImports]),
        .target(name: "SeekXMessages", dependencies: ["SeekXCore", "SeekXUI", "SeekXData", "SeekXEditor"], resources: [.process("Resources")], swiftSettings: [.defaultIsolation(MainActor.self), strictImports]),
        .target(name: "SeekXProfile", dependencies: ["SeekXCore", "SeekXUI", "SeekXData"], swiftSettings: [.defaultIsolation(MainActor.self), strictImports]),
        .target(name: "SeekXNewPost", dependencies: ["SeekXCore", "SeekXUI", "SeekXData", "SeekXEditor"], resources: [.process("Resources")], swiftSettings: [.defaultIsolation(MainActor.self), strictImports]),
        .target(name: "SeekXLottery", dependencies: ["SeekXCore", "SeekXUI", "SeekXData", "SeekXEditor"], swiftSettings: [.defaultIsolation(MainActor.self), strictImports]),
        .target(name: "SeekXImageHost", dependencies: ["SeekXCore", "SeekXUI", "SeekXData", "SeekXEditor"], resources: [.process("Resources")], swiftSettings: [.defaultIsolation(MainActor.self), strictImports]),
    ]
)
