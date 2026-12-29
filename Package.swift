// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "FanCurve",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "CSMC", linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "FanCore", dependencies: ["CSMC"]),
        .executableTarget(name: "fancurved", dependencies: ["FanCore"],
                          linkerSettings: [.linkedFramework("SystemConfiguration")]),
        .executableTarget(name: "FanCurveApp", dependencies: ["FanCore"]),
        .executableTarget(name: "selftest", dependencies: ["FanCore"]),
    ]
)
