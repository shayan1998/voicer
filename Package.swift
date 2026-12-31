// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Voicer",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "Voicer", targets: ["Voicer"])
    ],
    targets: [
        .target(
            name: "CTinyASR",
            path: "Sources/CTinyASR",
            publicHeadersPath: "include",
            linkerSettings: [
                .unsafeFlags([
                    "-Lvendor/tinyasr/target/release",
                    "-ltinyasr"
                ])
            ]
        ),
        .executableTarget(
            name: "Voicer",
            dependencies: ["CTinyASR"],
            path: "Sources/Voicer",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .unsafeFlags([
                    "-Lvendor/tinyasr/target/release",
                    "-ltinyasr"
                ])
            ]
        )
    ]
)
