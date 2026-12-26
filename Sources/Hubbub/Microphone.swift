import AVFoundation
import CoreAudio
import IOKit

/// Decides which microphone records. Pure logic without system access.
struct MicrophoneChoice {
    struct Device: Equatable {
        let id: String
        let transport: UInt32
        var model = ""
    }

    static let builtInID = "BuiltInMicrophoneDevice"

    /// Only real, directly connected microphones. This leaves out virtual devices (Loom, Zoom, BlackHole),
    /// aggregate devices, AirPlay, and the iPhone that macOS offers as a microphone on its own.
    /// Bluetooth comes last: headphones drop to phone quality while recording.
    private static let allowedTransports = [
        kAudioDeviceTransportTypeBuiltIn, kAudioDeviceTransportTypeUSB, kAudioDeviceTransportTypeThunderbolt,
        kAudioDeviceTransportTypePCI, kAudioDeviceTransportTypeFireWire,
        kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE,
    ]

    static func isAllowed(_ device: Device) -> Bool {
        allowedTransports.contains(device.transport)
            && !["iPhone", "iPad"].contains { device.model.localizedCaseInsensitiveContains($0) }
    }

    /// Order: the user's choice, the built-in microphone, the system default, the best connected one.
    /// With the lid closed, the hardware mutes the built-in microphone, so it never counts.
    static func pick(from devices: [Device], chosenID: String, systemDefaultID: String?, lidClosed: Bool) -> String? {
        let usable = devices.filter { isAllowed($0) && !(lidClosed && $0.id == builtInID) }
        for id in [chosenID, builtInID, systemDefaultID] {
            if let match = usable.first(where: { $0.id == id }) { return match.id }
        }
        return usable.min { rank($0) < rank($1) }?.id
    }

    private static func rank(_ device: Device) -> Int {
        allowedTransports.firstIndex(of: device.transport) ?? .max
    }
}

enum Microphone {
    /// Every microphone Hubbub would use. Loom, iPhones and the like are missing on purpose.
    static func all() -> [AVCaptureDevice] { connected().filter { MicrophoneChoice.isAllowed(describe($0)) } }

    static func connected() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone], mediaType: .audio, position: .unspecified).devices
    }

    /// Sentence for the interface.
    static var inUse: String {
        selected().map { "Now using \($0.localizedName)" } ?? "No usable microphone connected"
    }

    /// The microphone the next recording starts with.
    static func selected() -> AVCaptureDevice? {
        let devices = connected()
        let id = MicrophoneChoice.pick(
            from: devices.map(describe),
            chosenID: UserDefaults.standard.string(forKey: Settings.microphoneID) ?? "",
            systemDefaultID: AVCaptureDevice.default(for: .audio)?.uniqueID,
            lidClosed: isLidClosed())
        return devices.first { $0.uniqueID == id }
    }

    static func isLidClosed() -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        let value = IORegistryEntryCreateCFProperty(service, "AppleClamshellState" as CFString, nil, 0)
        return value?.takeRetainedValue() as? Bool ?? false
    }

    private static func describe(_ device: AVCaptureDevice) -> MicrophoneChoice.Device {
        .init(
            id: device.uniqueID, transport: UInt32(bitPattern: device.transportType),
            model: "\(device.modelID) \(device.localizedName)")
    }
}
