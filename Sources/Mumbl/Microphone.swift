import AVFoundation
import CoreAudio
import IOKit

/// Legt fest, welches Mikrofon aufnimmt. Reine Logik ohne Systemzugriff.
struct MicrophoneChoice {
    struct Device: Equatable {
        let id: String
        let transport: UInt32
        var model = ""
    }

    static let builtInID = "BuiltInMicrophoneDevice"

    /// Nur echte, direkt angeschlossene Mikrofone. Nicht dabei sind damit virtuelle Geräte (Loom, Zoom, BlackHole),
    /// Sammelgeräte, AirPlay und das iPhone, das macOS von sich aus als Mikrofon anbietet.
    /// Bluetooth steht hinten: Kopfhörer schalten beim Aufnehmen auf Telefonqualität.
    private static let allowedTransports = [
        kAudioDeviceTransportTypeBuiltIn, kAudioDeviceTransportTypeUSB, kAudioDeviceTransportTypeThunderbolt,
        kAudioDeviceTransportTypePCI, kAudioDeviceTransportTypeFireWire,
        kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE,
    ]

    static func isAllowed(_ device: Device) -> Bool {
        allowedTransports.contains(device.transport)
            && !["iPhone", "iPad"].contains { device.model.localizedCaseInsensitiveContains($0) }
    }

    /// Reihenfolge: eigene Wahl, eingebautes Mikrofon, Standard des Systems, bestes angeschlossenes.
    /// Bei geschlossenem Deckel ist das eingebaute hardwareseitig stumm und zählt nie.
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
    /// Alle Mikrofone, die Mumbl benutzen würde. Loom, iPhone und Ähnliches fehlen hier absichtlich.
    static func all() -> [AVCaptureDevice] { connected().filter { MicrophoneChoice.isAllowed(describe($0)) } }

    static func connected() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone], mediaType: .audio, position: .unspecified).devices
    }

    /// Das Mikrofon, mit dem die nächste Aufnahme startet.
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
