// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Perch",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CPerch", linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreFoundation")]),
        .target(name: "PerchCore", dependencies: ["CPerch"]),
        .executableTarget(name: "Perch", dependencies: ["PerchCore"]),
        .executableTarget(name: "PerchCheck", dependencies: ["PerchCore"]),
    ]
)
