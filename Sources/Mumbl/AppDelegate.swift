import AVFoundation
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = DictationController()
    private lazy var settingsWindow = SettingsWindow(
        dictionary: controller.dictionary, history: controller.history, status: status)
    private var menuBarItem: MenuBarItem?
    private let status = AppStatus()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.mainMenu()
        let menuBarItem = MenuBarItem { [unowned self] in
            status.refreshMicrophone()
            return MenuPanel(
                history: controller.history, status: status,
                retryModel: { self.loadModel() },
                openSettings: {
                    self.settingsWindow.show()
                    self.menuBarItem?.close()
                })
        }
        self.menuBarItem = menuBarItem
        controller.onStart = { menuBarItem.close() }

        loadModel()
        Task {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            status.refreshMicrophone()
            await activateHotkey()
        }
    }

    /// Mumbl im Finder oder Spotlight erneut öffnen zeigt die Einstellungen.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settingsWindow.show()
        return false
    }

    private func loadModel() {
        status.model = .loading
        Task {
            do {
                try await controller.transcriber.load(onDownload: { fraction in
                    Task { @MainActor in
                        if self.status.model == .ready { return }
                        self.status.model = .downloading(fraction)
                    }
                })
                status.model = .ready
            } catch {
                status.model = .failed(error.localizedDescription)
            }
        }
    }

    /// Fragt einmal nach der Bedienungshilfen-Freigabe und wartet dann, bis sie erteilt ist.
    private func activateHotkey() async {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        while !(AXIsProcessTrusted() && controller.hotkeys.start()) {
            try? await Task.sleep(for: .seconds(1.5))
        }
        status.hotkeyActive = true
    }

    /// Unsichtbar, aber nötig: Ohne Hauptmenü funktionieren Cmd+C, Cmd+V und Cmd+W im Einstellungsfenster nicht.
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
        menu.addItem(NSMenuItem())  // Platz des App-Menüs
        menu.addItem(item)
        return menu
    }
}
