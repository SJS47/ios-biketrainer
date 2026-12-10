// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Trainer",
    platforms: [
        .iOS(.v17),
    ],
    products: [
        // Die App selbst
        .library(name: "Trainer", targets: ["Trainer"]),
        // Live-Aktivität (Sperrbildschirm und Dynamic Island)
        .library(name: "TrainerWidget", targets: ["TrainerWidget"]),
    ],
    targets: [
        // Plattformunabhängig: FIT-Datei, Physik, Protokolle, Zonen, Bestwerte
        .target(name: "TrainerCore"),
        // Gemeinsam für App und Live-Aktivität: Farben und Datenmodell der Live-Aktivität
        .target(name: "TrainerShared"),
        .target(name: "Trainer", dependencies: ["TrainerCore", "TrainerShared"]),
        .target(name: "TrainerWidget", dependencies: ["TrainerShared"]),
    ],
    swiftLanguageModes: [.v5]
)
