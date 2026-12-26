import AVFoundation
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = DictationController()
    private lazy var settingsWindow = SettingsWindow(
        dictionary: controller.dictionary, history: controller.history, status: status)
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let status = AppStatus()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Mumbl")
        NSApp.mainMenu = Self.mainMenu()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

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

    // MARK: - Menü

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        status.refreshMicrophone()
        let title = status.isReady ? "Ready: \(Settings.triggerKey.title)" : status.text
        menu.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: ""))
        if !status.microphoneAllowed { add("Allow Microphone…", #selector(openMicrophoneSettings), to: menu) }
        if !status.hotkeyActive { add("Allow Accessibility…", #selector(openAccessibilitySettings), to: menu) }
        if case .failed = status.model { add("Reload Model", #selector(retryModel), to: menu) }

        menu.addItem(.separator())
        if !controller.history.entries.isEmpty { add("Copy Last Dictation", #selector(copyLast), to: menu) }
        add("Settings…", #selector(openSettings), to: menu).keyEquivalent = ","
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Mumbl", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @discardableResult
    private func add(_ title: String, _ action: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func retryModel() { loadModel() }
    @objc private func openMicrophoneSettings() { status.openMicrophoneSettings() }
    @objc private func openAccessibilitySettings() { status.openAccessibilitySettings() }

    @objc private func openSettings() { settingsWindow.show() }

    @objc private func copyLast() {
        guard let last = controller.history.entries.first else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(last.text, forType: .string)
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
