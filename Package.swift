// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "IconInverter",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "IconInverterCore"),
        .executableTarget(name: "IconInverter", dependencies: ["IconInverterCore"]),
        // A plain executable, because XCTest needs full Xcode and this builds with the Command Line Tools.
        .executableTarget(name: "IconInverterChecks", dependencies: ["IconInverterCore"]),
    ]
)
