import AVFoundation

/// Records 16 kHz mono audio into memory. Nothing is written to disk.
final class Recorder: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    static let sampleRate = 16_000

    enum Failure: LocalizedError {
        case noMicrophone
        var errorDescription: String? { Microphone.isLidClosed() ? "Lid closed, no external microphone" : "No microphone available" }
    }

    private let controlQueue = DispatchQueue(label: "hubbub.recorder.control", qos: .userInteractive)
    private let sampleQueue = DispatchQueue(label: "hubbub.recorder.samples", qos: .userInteractive)

    private var session: AVCaptureSession?  // controlQueue only
    private var samples: [Float] = []  // sampleQueue only
    private var observers: [NSObjectProtocol] = []  // controlQueue only
    private(set) var lastFormat: AudioStreamBasicDescription?  // for --test-microphone
    private var onReady: (@Sendable () -> Void)?  // sampleQueue only
    private var onLevel: (@Sendable (Float) -> Void)?  // sampleQueue only

    /// `onReady` fires with the first real audio buffer. From then on no word is lost.
    /// `onFailure` fires when the microphone disappears during the recording.
    func start(
        onReady: @escaping @Sendable () -> Void, onLevel: @escaping @Sendable (Float) -> Void,
        onFailure: @escaping @Sendable () -> Void = {}
    ) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            controlQueue.async {
                do {
                    self.session?.stopRunning()
                    self.sampleQueue.sync {
                        self.samples.removeAll(keepingCapacity: true)
                        self.onReady = onReady
                        self.onLevel = onLevel
                    }
                    let session = try self.makeSession()
                    self.session = session
                    self.observe(session, onFailure)
                    session.startRunning()
                    done.resume()
                } catch {
                    self.session = nil
                    done.resume(throwing: error)
                }
            }
        }
    }

    /// The recording so far, for the live preview.
    func snapshot() async -> [Float] {
        await withCheckedContinuation { done in
            sampleQueue.async { done.resume(returning: self.samples) }
        }
    }

    func stop() async -> [Float] {
        await withCheckedContinuation { done in
            controlQueue.async {
                self.session?.stopRunning()
                self.session = nil
                self.removeObservers()
                let result = self.sampleQueue.sync {
                    self.onReady = nil
                    self.onLevel = nil
                    defer { self.samples = [] }
                    return self.samples
                }
                done.resume(returning: result)
            }
        }
    }

    private func observe(_ session: AVCaptureSession, _ onFailure: @escaping @Sendable () -> Void) {
        removeObservers()
        let device = session.inputs.lazy.compactMap { ($0 as? AVCaptureDeviceInput)?.device }.first
        observers = [
            NotificationCenter.default.addObserver(
                forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil) { _ in onFailure() },
            NotificationCenter.default.addObserver(
                forName: AVCaptureDevice.wasDisconnectedNotification, object: device, queue: nil) { _ in onFailure() },
        ]
    }

    private func removeObservers() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    private func makeSession() throws -> AVCaptureSession {
        guard let device = Microphone.selected() else { throw Failure.noMicrophone }

        let session = AVCaptureSession()
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: Self.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        output.setSampleBufferDelegate(self, queue: sampleQueue)
        guard session.canAddInput(input), session.canAddOutput(output) else { throw Failure.noMicrophone }
        session.addInput(input)
        session.addOutput(output)
        return session
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if lastFormat == nil, let description = CMSampleBufferGetFormatDescription(buffer) {
            lastFormat = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee
        }
        guard let block = CMSampleBufferGetDataBuffer(buffer) else { return }
        let count = CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size
        guard count > 0 else { return }
        var chunk = [Float](repeating: 0, count: count)
        guard CMBlockBufferCopyDataBytes(
            block, atOffset: 0, dataLength: count * MemoryLayout<Float>.size, destination: &chunk) == noErr
        else { return }

        samples.append(contentsOf: chunk)
        onReady?()
        onReady = nil
        let rms = (chunk.reduce(0) { $0 + $1 * $1 } / Float(count)).squareRoot()
        onLevel?(rms)
    }
}
