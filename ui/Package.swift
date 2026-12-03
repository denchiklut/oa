// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Ody",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Ody", targets: ["Ody"])],
    dependencies: [.package(path: "../devkit")],
    targets: [
        .executableTarget(
            name: "Ody",
            dependencies: [
                .product(name: "DevKit", package: "devkit"),
                .product(name: "DevKitLive", package: "devkit"),
            ],
            resources: [
                .copy("Resources/ThemeTextures"), .copy("Resources/mark-github.svg"),
                .copy("Resources/web_content_behavior.json"),
            ]
        )
    ]
)
