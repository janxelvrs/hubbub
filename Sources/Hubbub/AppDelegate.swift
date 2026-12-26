import AVFoundation
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = DictationController()
    private lazy var settingsWindow = SettingsWindow(
        dictionary: controller.dictionary, history: controller.history, status: status, updater: updater)
    private lazy var welcomeWindow = WelcomeWindow(status: status, retryModel: { [unowned self] in loadModel() })
    private var menuBarItem: MenuBarItem?
    private let status = AppStatus()
    private let updater = Updater()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.mainMenu()
        let menuBarItem = MenuBarItem { [unowned self] in
            status.refreshMicrophone()
            return MenuPanel(
                history: controller.history, status: status, updater: updater,
                retryModel: { self.loadModel() },
                openSettings: {
                    self.settingsWindow.show()
                    self.menuBarItem?.close()
                })
        }
        self.menuBarItem = menuBarItem
        controller.onStart = { menuBarItem.close() }
        controller.isModelReady = { [unowned self] in
            if case .failed = status.model { loadModel() }
            return status.model == .ready
        }

        updater.start()
        loadModel()
        status.refreshMicrophone()
        if !Settings.isOn(Settings.welcomed) { welcomeWindow.show() }
        Task {
            // The first-run guide explains the permissions and asks for them itself.
            if Settings.isOn(Settings.welcomed) {
                await status.requestMicrophone()
                status.requestAccessibility()
            }
            await watchPermission()
        }
    }

    /// Opening Hubbub again from Finder or Spotlight shows the settings, or the guide if it is unfinished.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if Settings.isOn(Settings.welcomed) { settingsWindow.show() } else { welcomeWindow.show() }
        return false
    }

    private func loadModel() {
        Task { [status, transcriber = controller.transcriber] in
            await transcriber.observe { model in
                Task { @MainActor in
                    // Progress reports can arrive late.
                    if case .downloading = model, status.model == .ready { return }
                    status.model = model
                }
            }
            _ = try? await transcriber.load()
        }
    }

    /// Turns the recording key on and off with the Accessibility permission, which can change at any time.
    private func watchPermission() async {
        while true {
            let active = AXIsProcessTrusted() && controller.hotkeys.start()
            if !active, status.hotkeyActive {
                // The key no longer arrives, so nobody could end the recording.
                controller.interrupt("Accessibility permission removed")
                controller.hotkeys.stop()
            }
            if active != status.hotkeyActive { status.hotkeyActive = active }
            try? await Task.sleep(for: .seconds(1.5), tolerance: .seconds(0.5))
        }
    }

    /// Invisible but required: without a main menu, Cmd+C, Cmd+V and Cmd+W do not work in the settings window.
    private static func mainMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let item = NSMenuItem()
        item.submenu = edit
        let menu = NSMenu()
        menu.addItem(NSMenuItem())  // Slot of the app menu
        menu.addItem(item)
        return menu
    }
}
