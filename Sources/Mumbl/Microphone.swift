import AVFoundation
import CoreAudio
import IOKit

enum Microphone {
    static let builtInID = "BuiltInMicrophoneDevice"

    static func all() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone], mediaType: .audio, position: .unspecified).devices
    }

    /// Das in den Einstellungen gewählte Mikrofon, sonst die automatische Wahl.
    static func selected() -> AVCaptureDevice? {
        let id = UserDefaults.standard.string(forKey: Settings.microphoneID) ?? ""
        guard !id.isEmpty, !(id == builtInID && isLidClosed()), let device = AVCaptureDevice(uniqueID: id)
        else { return preferred() }
        return device
    }

    /// Bevorzugt das eingebaute Mikrofon: Bluetooth-Kopfhörer schalten beim Aufnehmen sonst auf Telefonqualität.
    /// Bei geschlossenem Deckel ist es hardwareseitig stumm, dann zählt nur ein externes.
    static func preferred() -> AVCaptureDevice? {
        let lidClosed = isLidClosed()
        if !lidClosed, let builtIn = AVCaptureDevice(uniqueID: builtInID) { return builtIn }

        if let system = AVCaptureDevice.default(for: .audio), system.uniqueID != builtInID { return system }
        let external = all().filter { $0.uniqueID != builtInID && !isVirtual($0) }
        return external.first { $0.transportType == Int32(bitPattern: kAudioDeviceTransportTypeUSB) } ?? external.first
    }

    static func isLidClosed() -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        let value = IORegistryEntryCreateCFProperty(service, "AppleClamshellState" as CFString, nil, 0)
        return value?.takeRetainedValue() as? Bool ?? false
    }

    private static func isVirtual(_ device: AVCaptureDevice) -> Bool {
        [kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate]
            .contains(UInt32(bitPattern: device.transportType))
    }
}
