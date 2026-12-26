import Foundation

enum TriggerKey: String, CaseIterable, Identifiable {
    case rightCommand, rightOption, rightControl, function

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rightCommand: "Right Command"
        case .rightOption: "Right Option"
        case .rightControl: "Right Control"
        case .function: "Fn"
        }
    }

    var symbol: String {
        switch self {
        case .rightCommand: "⌘"
        case .rightOption: "⌥"
        case .rightControl: "⌃"
        case .function: "fn"
        }
    }

    var keyCode: Int64 {
        switch self {
        case .rightCommand: 54
        case .rightOption: 61
        case .rightControl: 62
        case .function: 63
        }
    }

    /// Geräteabhängige Bits, die links und rechts unterscheiden (NX_DEVICER…KEYMASK).
    var flag: UInt64 {
        switch self {
        case .rightCommand: 0x10
        case .rightOption: 0x40
        case .rightControl: 0x2000
        case .function: 0x800000
        }
    }
}

/// Alle Einstellungen liegen in UserDefaults. Die Oberfläche bindet dieselben Schlüssel per @AppStorage.
enum Settings {
    static let trigger = "trigger"
    static let microphoneID = "microphoneID"  // leer = automatisch
    static let sounds = "sounds"
    static let livePreview = "livePreview"
    static let paragraphs = "paragraphs"
    static let removeFillers = "removeFillers"
    static let trailingSpace = "trailingSpace"
    static let saveHistory = "saveHistory"
    static let learn = "learnFromCorrections"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            trigger: TriggerKey.rightCommand.rawValue, microphoneID: "",
            sounds: true, livePreview: true, paragraphs: true, removeFillers: true, trailingSpace: true,
            saveHistory: true, learn: true,
        ])
    }

    static func isOn(_ key: String) -> Bool { UserDefaults.standard.bool(forKey: key) }

    static var triggerKey: TriggerKey {
        UserDefaults.standard.string(forKey: trigger).flatMap(TriggerKey.init) ?? .rightCommand
    }

    static var dataFolder: URL {
        URL.applicationSupportDirectory.appending(path: "Mumbl", directoryHint: .isDirectory)
    }
}
