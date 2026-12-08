// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MouseHeading",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MouseHeading", targets: ["MouseHeading"])
    ],
    targets: [
        .executableTarget(
            name: "MouseHeading",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("CoreMotion"),
                .linkedFramework("ApplicationServices"),
            ]
        ),
        .testTarget(name: "MouseHeadingTests", dependencies: ["MouseHeading"])
    ]
)
