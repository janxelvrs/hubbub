import AVFoundation
import AppKit
import FluidAudio

Settings.registerDefaults()
Settings.protectDataFolder()
Transcriber.pinModelSource()

// Diagnosis without microphone and interface: Hubbub --transcribe file.wav
if let flag = CommandLine.arguments.firstIndex(of: "--transcribe"), CommandLine.arguments.count > flag + 1 {
    let url = URL(fileURLWithPath: CommandLine.arguments[flag + 1])
    do {
        let samples = try AudioConverter().resampleAudioFile(url)
        let transcriber = Transcriber()
        let clock = ContinuousClock()
        let loadTime = try await clock.measure { try await transcriber.load() }
        let dictionary = DictionaryStore()
        var text = ""
        let runTime = try await clock.measure { text = try await transcriber.transcribe(samples, vocabulary: dictionary.boostedWords) }
        print("Raw:   \(text)")
        print("Final: \(TextPipeline(replacer: Replacer(dictionary.rules)).process(text))")
        FileHandle.standardError.write(Data("Load \(loadTime), transcription \(runTime)\n".utf8))
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("Error: \(error.localizedDescription)\n".utf8))
        exit(1)
    }
}

// Recording diagnosis: records for 2 seconds and prints measurements only, no audio.
if CommandLine.arguments.contains("--test-microphone") {
    print("Permission: \(AVCaptureDevice.authorizationStatus(for: .audio).rawValue) (3 = allowed)")
    let usable = Microphone.all().map(\.uniqueID)
    for device in Microphone.connected() {
        print("Device: \(device.localizedName) [\(device.uniqueID)] \(usable.contains(device.uniqueID) ? "usable" : "blocked")")
    }
    print("Default: \(AVCaptureDevice.default(for: .audio)?.localizedName ?? "none")")
    print("Lid closed: \(Microphone.isLidClosed()), selected: \(Microphone.selected()?.localizedName ?? "none")")
    let recorder = Recorder()
    do {
        try await recorder.start(onReady: {}, onLevel: { _ in })
        try await Task.sleep(for: .seconds(2))
        let samples = await recorder.stop()
        let peak = samples.map(abs).max() ?? 0
        let rms = (samples.reduce(0) { $0 + $1 * $1 } / Float(max(1, samples.count))).squareRoot()
        print("Samples: \(samples.count) (expected about 32000), peak \(peak), RMS \(rms), zeros \(samples.filter { $0 == 0 }.count)")
        print("Format: \(String(describing: recorder.lastFormat))")
    } catch {
        print("Error: \(error)")
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
