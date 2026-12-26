import FluidAudio
import Foundation

/// Parakeet TDT 0.6b v3 über FluidAudio, komplett lokal.
actor Transcriber {
    /// Kürzere Aufnahmen sind versehentliche Tastendrücke.
    private static let minimumSamples = Recorder.sampleRate * 3 / 10

    private var loading: Task<AsrManager, Error>?
    private var activeVocabulary: [String] = []

    /// Lädt das Modell einmal. Weitere Aufrufe warten auf denselben Ladevorgang, nach einem Fehler wird neu versucht.
    @discardableResult
    func load(onDownload: (@Sendable (Double) -> Void)? = nil) async throws -> AsrManager {
        if let loading { return try await loading.value }
        let task = Task { try await Self.makeManager(onDownload: onDownload) }
        loading = task
        do {
            return try await task.value
        } catch {
            loading = nil
            throw error
        }
    }

    /// `reuse` gehört zu genau einer Aufnahme: Bereits für die Vorschau erkannte Abschnitte werden nicht erneut berechnet.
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

    private static func makeManager(onDownload: (@Sendable (Double) -> Void)?) async throws -> AsrManager {
        // Gemeinsamer FluidAudio-Ordner: Ein schon vorhandenes Modell wird nicht erneut geladen.
        let directory = AsrModels.defaultCacheDirectory(for: .v3)
        let models: AsrModels
        if AsrModels.modelsExist(at: directory, version: .v3) {
            models = try AsrModels.loadLocal(from: directory)
        } else {
            models = try await AsrModels.downloadAndLoad(progressHandler: { onDownload?($0.fractionCompleted) })
        }
        let manager = AsrManager(models: models)
        // Der erste Durchlauf ist deutlich langsamer, deshalb schon hier.
        _ = try await run(manager, [Float](repeating: 0, count: Recorder.sampleRate))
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
