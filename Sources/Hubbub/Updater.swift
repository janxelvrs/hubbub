import AppKit
import Sparkle

/// Automatic updates through Sparkle. Only updates signed with our key are accepted, see docs/RELEASING.md.
@MainActor
@Observable
final class Updater: NSObject, SPUStandardUserDriverDelegate {
    /// Version of an update the user has not installed yet.
    private(set) var available: String?
    @ObservationIgnored private var controller: SPUStandardUpdaterController?

    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"

    func start() {
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    }

    var checksAutomatically: Bool {
        get {
            access(keyPath: \.checksAutomatically)
            return controller?.updater.automaticallyChecksForUpdates ?? false
        }
        set {
            withMutation(keyPath: \.checksAutomatically) { controller?.updater.automaticallyChecksForUpdates = newValue }
        }
    }

    /// Also brings the window of an update that was already found to the front.
    func check() {
        NSApp.activate()
        controller?.checkForUpdates(nil)
    }

    // The window of a scheduled check can open behind other apps, so the menu bar panel shows the update as well.
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        let version = update.displayVersionString
        MainActor.assumeIsolated { available = version }
    }
}
