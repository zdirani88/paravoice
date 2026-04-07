// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "ParaVoice",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ParaVoice", targets: ["ParaVoice"])
    ],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", from: "0.7.9")
    ],
    targets: [
        .executableTarget(
            name: "ParaVoice",
            dependencies: [
                .product(name: "FluidAudio", package: "FluidAudio")
            ],
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        )
    ]
)
