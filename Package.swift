// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ImgFlowStudio",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "ImgFlowCore", targets: ["ImgFlowCore"]),
        .executable(name: "ImgFlowStudio", targets: ["ImgFlowStudio"]),
    ],
    targets: [
        .target(
            name: "ImgFlowCore",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "ImgFlowStudio",
            dependencies: ["ImgFlowCore"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "ImgFlowCoreTests",
            dependencies: ["ImgFlowCore"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
    ]
)
