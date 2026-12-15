// swift-tools-version: 5.9
import Foundation
import PackageDescription

// Open-Core auto-detection:
// Public MIT clones omit Sources/QuillPressPro and compile QuillPress (Core) cleanly with zero errors.
// Private / Commercial builds include Sources/QuillPressPro and unlock the QuillPressPro executable target.
let packageDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let hasProModule = FileManager.default.fileExists(
    atPath: packageDir.appendingPathComponent("Sources/QuillPressPro").path
)

var products: [Product] = [
    .library(name: "QuillPressCore", targets: ["QuillPressCore"]),
    .executable(name: "QuillPress", targets: ["QuillPressApp"])
]

var targets: [Target] = [
    .target(
        name: "QuillPressCore",
        path: "Sources/QuillPressCore"
    ),
    .executableTarget(
        name: "QuillPressApp",
        dependencies: ["QuillPressCore"],
        path: "Sources/QuillPressApp"
    )
]

if hasProModule {
    products.append(.library(name: "QuillPressPro", targets: ["QuillPressPro"]))
    products.append(.executable(name: "QuillPressProApp", targets: ["QuillPressProApp"]))
    targets.append(
        .target(
            name: "QuillPressPro",
            dependencies: ["QuillPressCore"],
            path: "Sources/QuillPressPro",
            exclude: ["LICENSE-PRO.md"]
        )
    )
    targets.append(
        .executableTarget(
            name: "QuillPressProApp",
            dependencies: ["QuillPressCore", "QuillPressPro"],
            path: "Sources/QuillPressProApp"
        )
    )
}

if hasProModule {
    targets.append(.testTarget(name: "QuillPressProTests", dependencies: ["QuillPressPro"]))
}
targets.append(.testTarget(name: "QuillPressTests", dependencies: ["QuillPressCore"]))
let package = Package(
    name: "QuillPress",
    platforms: [
        .macOS(.v14)
    ],
    products: products,
    targets: targets
)
