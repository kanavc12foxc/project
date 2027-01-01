// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FitnessCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "FitnessContracts", targets: ["FitnessContracts"]),
        .library(name: "FitnessData", targets: ["FitnessData"]),
        .library(name: "FitnessAI", targets: ["FitnessAI"])
    ],
    targets: [
        .target(
            name: "FitnessContracts"
        ),
        .target(
            name: "FitnessData",
            dependencies: ["FitnessContracts"]
        ),
        .target(
            name: "FitnessAI",
            dependencies: ["FitnessContracts"]
        ),
        .testTarget(
            name: "FitnessDataTests",
            dependencies: ["FitnessData", "FitnessContracts"]
        ),
        .testTarget(
            name: "FitnessAITests",
            dependencies: ["FitnessAI", "FitnessContracts"]
        )
    ]
)
