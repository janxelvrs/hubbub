import CoreAudio
import Testing
@testable import Mumbl

struct MicrophoneTests {
    private typealias Device = MicrophoneChoice.Device
    private let builtIn = Device(id: MicrophoneChoice.builtInID, transport: kAudioDeviceTransportTypeBuiltIn)
    private let loom = Device(id: "loom", transport: kAudioDeviceTransportTypeVirtual)
    private let iPhone = Device(id: "iphone", transport: kAudioDeviceTransportTypeContinuityCaptureWireless)
    private let iPhoneCable = Device(id: "iphone-usb", transport: kAudioDeviceTransportTypeUSB, model: "iPhone Microphone")
    private let earPods = Device(id: "earpods", transport: kAudioDeviceTransportTypeUSB)
    private let airPods = Device(id: "airpods", transport: kAudioDeviceTransportTypeBluetooth)

    private var everything: [Device] { [loom, iPhone, iPhoneCable, airPods, earPods, builtIn] }

    @Test func openLidUsesBuiltIn() {
        for system in ["loom", "iphone", "earpods", nil] {
            #expect(MicrophoneChoice.pick(from: everything, chosenID: "", systemDefaultID: system, lidClosed: false) == builtIn.id)
        }
    }

    @Test func closedLidNeverUsesBuiltInLoomOrPhone() {
        for system in ["loom", "iphone", "iphone-usb", builtIn.id, nil] {
            #expect(MicrophoneChoice.pick(from: everything, chosenID: "", systemDefaultID: system, lidClosed: true) == "earpods")
        }
        // Lieber eine klare Fehlermeldung als ein falsches Mikrofon.
        #expect(MicrophoneChoice.pick(
            from: [loom, iPhone, iPhoneCable, builtIn], chosenID: "", systemDefaultID: "loom", lidClosed: true) == nil)
    }

    @Test func ownChoiceWinsOnlyWhenUsable() {
        func pick(_ id: String, lidClosed: Bool) -> String? {
            MicrophoneChoice.pick(from: everything, chosenID: id, systemDefaultID: nil, lidClosed: lidClosed)
        }
        #expect(pick("airpods", lidClosed: false) == "airpods")
        #expect(pick("loom", lidClosed: false) == builtIn.id)
        #expect(pick("iphone", lidClosed: true) == "earpods")
        #expect(pick(builtIn.id, lidClosed: true) == "earpods")
        #expect(pick("abgesteckt", lidClosed: false) == builtIn.id)
    }
}
