// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Hubbub",
    platforms: [.macOS(.v15)],
    dependencies: [
        // No traits: speech recognition only, no TTS, no speaker separation, no text normalization.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.8", traits: []),
        .package(url: "https://github.com/sparkle-project/Sparkle.git", exact: "2.11.1"),
    ],
    targets: [
        .executableTarget(
            name: "Hubbub", dependencies: ["FluidAudio", "Sparkle"],
            // build-app.sh puts Sparkle there.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .testTarget(name: "HubbubTests", dependencies: ["Hubbub"]),
    ],
    swiftLanguageModes: [.v5]
)
