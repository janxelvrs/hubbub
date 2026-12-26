import FluidAudio
import Foundation

/// Parakeet TDT 0.6b v3 through FluidAudio, entirely local.
actor Transcriber {
    /// Shorter recordings are accidental key presses.
    private static let minimumSamples = Recorder.sampleRate * 3 / 10

    private var loading: Task<AsrManager, Error>?
    private var activeVocabulary: [String] = []
    private var onStatus: (@Sendable (AppStatus.Model) -> Void)?
    /// Set when the files are complete but unusable. The next attempt then downloads them again.
    private var needsFreshDownload = false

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
        let manager = try await load()
        if vocabulary != activeVocabulary {
            activeVocabulary = vocabulary
            await manager.setCustomVocabulary(vocabulary.map { CustomVocabularyTerm(text: $0) })
        }
        return try await Self.run(manager, samples, reuse: reuse)
    }

    private func makeManager() async throws -> AsrManager {
        // Shared FluidAudio folder: an existing model is not downloaded again.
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
            let onStatus = onStatus
            try await AsrModels.download(
                force: needsFreshDownload, progressHandler: { onStatus?(.downloading($0.fractionCompleted)) })
            needsFreshDownload = false
            onStatus?(.loading)
            models = try AsrModels.loadLocal(from: directory)
        }
        let manager = AsrManager(models: models)
        // The first run is much slower, so do it now.
        _ = try await Self.run(manager, [Float](repeating: 0, count: Recorder.sampleRate))
        return manager
    }

    private static func run(_ manager: AsrManager, _ samples: [Float], reuse: BatchWindowReuseContext? = nil) async throws -> String {
        var state = TdtDecoderState.make()
        let padding = max(0, Recorder.sampleRate - samples.count)
        let audio = samples + [Float](repeating: 0, count: padding)
        let text = try await manager.transcribe(audio, decoderState: &state, reuse: reuse).text
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
