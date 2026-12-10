// swift-tools-version: 6.0
// Tests für den plattformunabhängigen Kern. Läuft unter Linux und macOS: `cd DevTests && swift test`
import PackageDescription

let package = Package(
    name: "DevTests",
    targets: [
        .target(name: "TrainerCore"),
        .testTarget(name: "CoreTests", dependencies: ["TrainerCore"]),
    ],
    swiftLanguageModes: [.v5]
)
