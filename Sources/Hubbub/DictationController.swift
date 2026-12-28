import AppKit
import FluidAudio

/// Connects the key, recording, recognition and pasting.
@MainActor
final class DictationController {
    let transcriber = Transcriber()
    let hotkeys = HotkeyMonitor()
    let dictionary = DictionaryStore()
    let history = HistoryStore()

    var onStart: (() -> Void)?
    /// Whether the speech model can be used right now.
    var isModelReady: () -> Bool = { true }

    /// A forgotten recording ends on its own.
    private static let maximumDuration: Duration = .seconds(30 * 60)
    /// After a longer wait the user has probably moved on, so the text is not pasted anymore.
    private static let maximumWait: Duration = .seconds(5)

    private let recorder = Recorder()
    private let overlay = Overlay()
    private let paster = Paster()
    private let editWatcher = EditWatcher()
    private lazy var learner = Learner(dictionary: dictionary)
    private let startSound = NSSound(named: "Tink")
    private let stopSound = NSSound(named: "Pop")

    /// Increases with every recording, so that late callbacks from an old one have no effect.
    private var generation = 0
    private var active = false
    private var hintTask: Task<Void, Never>?
    private var previewTask: Task<Void, Never>?
    private var limitTask: Task<Void, Never>?
    private var pipeline = TextPipeline()
    private var reuse = BatchWindowReuseContext()
    /// Queues start and stop, so that a quick restart cannot overtake the stop.
    private var lastStep: Task<Void, Never>?
    /// Queues results, so that texts arrive in the order they were spoken.
    private var lastDelivery: Task<Void, Never>?

    init() {
        hotkeys.onAction = { [weak self] in self?.perform($0) }
        // Never keep listening while nobody is at the Mac.
        observe(DistributedNotificationCenter.default(), .init("com.apple.screenIsLocked"))
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.willSleepNotification)
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.sessionDidResignActiveNotification)
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.interrupt("Mac locked") }
        }
    }

    /// Ends the recording without the user. The text goes to the clipboard, because nobody chose a place for it.
    func interrupt(_ reason: String) {
        guard active else { return }
        hotkeys.reset()
        finish(interruption: reason)
    }

    private func perform(_ action: TriggerLogic.Action) {
        switch action {
        case .start: start()
        case .finish: finish()
        case .cancel: cancel()
        case .askToConfirmCancel: askToConfirmCancel()
        }
    }

    private func enqueue(_ step: @escaping @MainActor () async -> Void) {
        let previous = lastStep
        lastStep = Task {
            await previous?.value
            await step()
        }
    }

    private func start() {
        guard isModelReady() else {
            hotkeys.reset()
            overlay.showMessage("Speech recognition is not ready yet")
            return
        }
        generation += 1
        active = true
        let id = generation
        onStart?()
        overlay.showRecording()
        // A new recording ends the observation of the previous text.
        Task { await editWatcher.finish() }

        // Settings and dictionary apply to a whole recording.
        dictionary.reloadIfChanged()
        pipeline = TextPipeline(
            removeFillers: Settings.isOn(Settings.removeFillers), paragraphs: Settings.isOn(Settings.paragraphs),
            replacer: Replacer(dictionary.rules))
        reuse = BatchWindowReuseContext()
        limitTask = Task { [weak self] in
            try? await Task.sleep(for: Self.maximumDuration)
            if !Task.isCancelled { self?.interrupt("Stopped after 30 minutes") }
        }

        enqueue { [self] in
            guard id == generation, active else { return }
            do {
                try await recorder.start(
                    onReady: { Task { @MainActor in self.recordingIsLive(id) } },
                    onLevel: { rms in Task { @MainActor in self.overlay.model.push(rms) } },
                    onFailure: {
                        Task { @MainActor in if id == self.generation { self.interrupt("Microphone disconnected") } }
                    })
            } catch {
                guard id == generation else { return }
                active = false
                limitTask?.cancel()
                hotkeys.reset()
                overlay.showMessage(error.localizedDescription)
            }
        }
    }

    private func recordingIsLive(_ id: Int) {
        guard id == generation, active else { return }
        if Settings.isOn(Settings.sounds) { startSound?.play() }
        if Settings.isOn(Settings.livePreview) { startPreview(id) }
    }

    /// Keeps transcribing the growing recording. The final result still comes from the whole recording.
    private func startPreview(_ id: Int) {
        let vocabulary = dictionary.boostedWords
        var live = pipeline
        live.paragraphs = false
        previewTask = Task { [transcriber, recorder, reuse, live] in
            let clock = ContinuousClock()
            var pause = Duration.milliseconds(500)
            while true {
                try? await Task.sleep(for: pause)
                guard !Task.isCancelled else { return }
                let began = clock.now
                let samples = await recorder.snapshot()
                let text = try? await transcriber.transcribe(samples, vocabulary: vocabulary, reuse: reuse)
                guard !Task.isCancelled, id == generation, active else { return }
                if let text, !text.isEmpty { overlay.model.preview = live.process(text) }
                // Spend at most a fifth of the time computing, even for long recordings.
                pause = max(.milliseconds(500), (clock.now - began) * 4)
            }
        }
    }

    private func finish(interruption: String? = nil) {
        guard active else { return }
        active = false
        let id = generation
        let preview = previewTask
        let (pipeline, reuse, vocabulary) = (pipeline, reuse, dictionary.boostedWords)
        preview?.cancel()
        hintTask?.cancel()
        limitTask?.cancel()
        overlay.showTranscribing()
        // The text belongs where the user is now, even if they switch apps before it is ready.
        let app = NSWorkspace.shared.frontmostApplication?.processIdentifier
        // Nothing to learn from in our own windows.
        let learns = interruption == nil && Settings.isOn(Settings.learn) && app != ProcessInfo.processInfo.processIdentifier
        let field = learns ? app.map { editWatcher.captureField(in: $0) } : nil
        enqueue { [self] in
            // Record slightly longer, otherwise the last syllable is often cut off on release.
            try? await Task.sleep(for: .milliseconds(120))
            let samples = await recorder.stop()
            if Settings.isOn(Settings.sounds) { stopSound?.play() }
            // Outside the queue: the next recording may already start.
            let previous = lastDelivery
            lastDelivery = Task {
                await preview?.value
                await previous?.value
                await self.transcribeAndPaste(samples, id, pipeline, vocabulary, reuse, app, field, interruption)
            }
        }
    }

    private func transcribeAndPaste(
        _ samples: [Float], _ id: Int, _ pipeline: TextPipeline, _ vocabulary: [String], _ reuse: BatchWindowReuseContext,
        _ app: pid_t?, _ field: Task<EditWatcher.Field?, Never>?, _ interruption: String?
    ) async {
        let clock = ContinuousClock()
        let began = clock.now
        let message: String?
        var didPaste = false
        do {
            let raw = try await transcriber.transcribe(samples, vocabulary: vocabulary, reuse: reuse)
            let text = pipeline.process(raw)
            if !samples.contains(where: { $0 != 0 }) {
                // Real microphones always have noise. Exact zeros mean muted or blocked.
                message = "No sound from microphone"
            } else if text.isEmpty {
                message = "Nothing recognized"
            } else {
                if Settings.isOn(Settings.saveHistory) {
                    history.add(text, duration: Double(samples.count) / Double(Recorder.sampleRate))
                }
                if let interruption {
                    paster.copy(text)
                    message = "\(interruption). Text copied to clipboard"
                } else if clock.now - began > Self.maximumWait {
                    paster.copy(text)
                    message = "This took a while. Text copied to clipboard"
                } else if NSWorkspace.shared.frontmostApplication?.processIdentifier != app {
                    paster.copy(text)
                    message = "You switched apps. Text copied to clipboard"
                } else {
                    didPaste = paster.paste(Settings.isOn(Settings.trailingSpace) ? text + " " : text)
                    message = didPaste ? nil : "Text copied to clipboard"
                }
                if didPaste, let app, let field {
                    let pastedAt = ProcessInfo.processInfo.systemUptime
                    let textID = UUID()
                    let applied = pipeline.replacements(in: raw)
                    Task { [editWatcher, weak self] in
                        await editWatcher.start(pasted: text, app: app, field: field) {
                            // Without a key press, the app or web page changed the text and not the user.
                            guard let self, self.hotkeys.lastKeyPress > pastedAt else { return }
                            self.learn(from: $0, to: $1, text: textID, applied: applied)
                        }
                    }
                }
            }
        } catch {
            message = "Transcription failed: \(error.localizedDescription)"
        }
        if id == generation {
            if let message { overlay.showMessage(message) } else { overlay.hide() }
        }
        // Give the app time to read the clipboard before the next text replaces it.
        if didPaste { try? await Task.sleep(for: .milliseconds(250)) }
    }

    private func learn(from original: String, to edited: String, text: UUID, applied: [Correction]) {
        guard Settings.isOn(Settings.learn) else { return }
        overlay.showLessons(learner.observe(original: original, edited: edited, text: text, applied: applied))
    }

    private func cancel() {
        guard active else { return }
        active = false
        previewTask?.cancel()
        hintTask?.cancel()
        limitTask?.cancel()
        let id = generation
        enqueue { [self] in
            _ = await recorder.stop()
            // Stay visible until the microphone is really off.
            if id == generation { overlay.hide() }
        }
    }

    private func askToConfirmCancel() {
        overlay.model.hint = "Press Esc again to cancel"
        hintTask?.cancel()
        hintTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(TriggerLogic.escapeWindow))
            if !Task.isCancelled { self?.overlay.model.hint = nil }
        }
    }
}
