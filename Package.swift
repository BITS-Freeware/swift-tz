// swift-tools-version:5.10
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "swift-tz",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
    ],
    products: [
        .library(name: "TZ", targets: ["TZ"]),
        .library(name: "TZData", targets: ["TZData"]),
    ],
    targets: [
        .target(
            name: "TZ",
            dependencies: ["TZData"]
        ),
        .target(
            name: "TZData",
            resources: [
                .copy("Resources")
            ]
        ),
        .testTarget(
            name: "TZTests",
            dependencies: ["TZ", "TZData"]
        ),
        .testTarget(
            name: "ConformanceTests",
            dependencies: ["TZ", "TZData"],
            resources: [
                .copy("Fixtures"),
                .copy("RFCExamples"),
                .copy("ConversionCases"),
            ]
        ),
        .executableTarget(
            name: "fuzz",
            dependencies: ["TZ", "TZData"],
            path: "Sources/fuzz"
        ),
        .executableTarget(
            name: "bench",
            dependencies: ["TZ", "TZData"],
            path: "Sources/bench"
        ),
    ]
)