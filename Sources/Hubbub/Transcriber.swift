import FluidAudio
import Foundation

/// Parakeet TDT 0.6b v3 through FluidAudio, entirely local.
actor Transcriber {
    /// Shorter recordings are accidental key presses.
    private static let minimumSamples = Recorder.sampleRate * 3 / 10

    private var loading: Task<AsrManager, Error>?
    /// Queues transcriptions. Core ML would load the model again for every parallel one, and that takes up to
    /// a minute if macOS has deleted the compiled model from its cache, which happens when disk space runs low.
    private var lastRun: Task<String, Error>?
    private var activeVocabulary: [String] = []
    private var onStatus: (@Sendable (AppStatus.Model) -> Void)?
    /// Set when the files are complete but unusable. The next attempt then downloads them again.
    private var needsFreshDownload = false

    /// Always the same model version from the same server, no matter what is uploaded there later.
    /// Raise the revision only after testing the new model.
    static func pinModelSource() {
        ModelRegistry.baseURL = "https://huggingface.co"
        ModelRegistry.revisionOverrides = [
            "FluidInference/parakeet-tdt-0.6b-v3-coreml": "7dd20fe6b1797d35f5e3307e8b1732d9a178edfe"
        ]
    }

    func observe(_ handler: @escaping @Sendable (AppStatus.Model) -> Void) { onStatus = handler }

    /// Loads the model once. Further calls wait for the same load, and a failed load is retried.
    @discardableResult
    func load() async throws -> AsrManager {
        if let loading { return try await loading.value }
        let task = Task { try await makeManager() }
        loading = task
        onStatus?(.loading)
        do {
            let manager = try await task.value
            onStatus?(.ready)
            return manager
        } catch {
            loading = nil
            onStatus?(.failed(error.localizedDescription))
            throw error
        }
    }

    /// `reuse` belongs to exactly one recording: sections already transcribed for the preview are not computed again.
    func transcribe(
        _ samples: [Float], vocabulary: [String] = [], reuse: BatchWindowReuseContext? = nil
    ) async throws -> String {
        guard samples.count >= Self.minimumSamples else { return "" }
        let previous = lastRun
        let run = Task {
            _ = await previous?.result
            return try await transcribeNow(samples, vocabulary: vocabulary, reuse: reuse)
        }
        lastRun = run
        return try await run.value
    }

    private func transcribeNow(_ samples: [Float], vocabulary: [String], reuse: BatchWindowReuseContext?) async throws -> String {
        let manager = try await load()
        if vocabulary != activeVocabulary {
            activeVocabulary = vocabulary
            await manager.setCustomVocabulary(vocabulary.map { CustomVocabularyTerm(text: $0) })
        }
        return try await Self.run(manager, samples, reuse: reuse)
    }

    private func makeManager() async throws -> AsrManager {
        // Shared FluidAudio folder: a model that another app already downloaded is used as it is.
        let directory = AsrModels.defaultCacheDirectory(for: .v3)
        let models: AsrModels
        if !needsFreshDownload, AsrModels.modelsExist(at: directory, version: .v3) {
            do {
                models = try AsrModels.loadLocal(from: directory)
            } catch {
                needsFreshDownload = true
                throw error
            }
        } else {
            try await downloadModel(to: directory)
            needsFreshDownload = false
            onStatus?(.loading)
            models = try AsrModels.loadLocal(from: directory)
        }
        let manager = AsrManager(config: ASRConfig(parallelChunkConcurrency: 1), models: models)
        // The first run is much slower, so do it now.
        _ = try await Self.run(manager, [Float](repeating: 0, count: Recorder.sampleRate))
        return manager
    }

    /// Other apps share the model folder, so it only changes once the new model is complete.
    /// An interrupted download continues where it stopped.
    private func downloadModel(to directory: URL) async throws {
        let files = FileManager.default
        let staging = Settings.dataFolder.appending(path: "Download", directoryHint: .isDirectory)
        let fresh = staging.appending(path: directory.lastPathComponent, directoryHint: .isDirectory)
        let onStatus = onStatus
        try await AsrModels.download(to: fresh, progressHandler: { onStatus?(.downloading($0.fractionCompleted)) })
        // FluidAudio's note about our pinned revision would make other apps download the model again.
        try? files.removeItem(at: fresh.appending(path: ".fluidaudio-revision"))
        if files.fileExists(atPath: directory.path) {
            _ = try files.replaceItemAt(directory, withItemAt: fresh)
        } else {
            try files.createDirectory(at: directory.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.moveItem(at: fresh, to: directory)
        }
        try? files.removeItem(at: staging)
    }

    private static func run(_ manager: AsrManager, _ samples: [Float], reuse: BatchWindowReuseContext? = nil) async throws -> String {
        var state = TdtDecoderState.make()
        let padding = max(0, Recorder.sampleRate - samples.count)
        let audio = samples + [Float](repeating: 0, count: padding)
        let text = try await manager.transcribe(audio, decoderState: &state, reuse: reuse).text
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
