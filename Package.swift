// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Mumbl",
    platforms: [.macOS(.v15)],
    dependencies: [
        // Ohne Traits: nur Spracherkennung, kein TTS, keine Sprechertrennung, keine Text-Normalisierung.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.8", traits: [])
    ],
    targets: [
        .executableTarget(name: "Mumbl", dependencies: ["FluidAudio"]),
        .testTarget(name: "MumblTests", dependencies: ["Mumbl"]),
    ],
    swiftLanguageModes: [.v5]
)
