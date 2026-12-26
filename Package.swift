// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Hubbub",
    platforms: [.macOS(.v15)],
    dependencies: [
        // No traits: speech recognition only, no TTS, no speaker separation, no text normalization.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.8", traits: [])
    ],
    targets: [
        .executableTarget(name: "Hubbub", dependencies: ["FluidAudio"]),
        .testTarget(name: "HubbubTests", dependencies: ["Hubbub"]),
    ],
    swiftLanguageModes: [.v5]
)
