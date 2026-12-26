import AVFoundation
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum ModelState { case loading, downloading(Double), ready, failed(String) }

    private let controller = DictationController()
    private lazy var settingsWindow = SettingsWindow(dictionary: controller.dictionary, history: controller.history)
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var modelState = ModelState.loading
    private var hotkeyActive = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Mumbl")
        NSApp.mainMenu = Self.mainMenu()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        loadModel()
        Task {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            await activateHotkey()
        }
    }

    private func loadModel() {
        modelState = .loading
        Task {
            do {
                try await controller.transcriber.load(onDownload: { fraction in
                    Task { @MainActor in
                        if case .ready = self.modelState { return }
                        self.modelState = .downloading(fraction)
                    }
                })
                modelState = .ready
            } catch {
                modelState = .failed(error.localizedDescription)
            }
        }
    }

    /// Fragt einmal nach der Bedienungshilfen-Freigabe und wartet dann, bis sie erteilt ist.
    private func activateHotkey() async {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        while !(AXIsProcessTrusted() && controller.hotkeys.start()) {
            try? await Task.sleep(for: .seconds(1.5))
        }
        hotkeyActive = true
    }

    // MARK: - Menü

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let microphoneAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        menu.addItem(NSMenuItem(title: statusText(microphoneAllowed), action: nil, keyEquivalent: ""))
        if !microphoneAllowed { add("Allow Microphone…", #selector(openMicrophoneSettings), to: menu) }
        if !hotkeyActive { add("Allow Accessibility…", #selector(openAccessibilitySettings), to: menu) }
        if case .failed = modelState { add("Reload Model", #selector(retryModel), to: menu) }

        menu.addItem(.separator())
        if !controller.history.entries.isEmpty { add("Copy Last Dictation", #selector(copyLast), to: menu) }
        add("Settings…", #selector(openSettings), to: menu).keyEquivalent = ","
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Mumbl", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func statusText(_ microphoneAllowed: Bool) -> String {
        switch modelState {
        case .failed(let reason): return "Model error: \(reason)"
        case .downloading(let fraction): return "Downloading model: \(Int(fraction * 100))%"
        case .loading: return "Preparing model…"
        case .ready:
            return microphoneAllowed && hotkeyActive ? "Ready: \(Settings.triggerKey.title)" : "Permissions missing"
        }
    }

    @discardableResult
    private func add(_ title: String, _ action: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func retryModel() { loadModel() }
    @objc private func openMicrophoneSettings() { openPrivacySettings("Privacy_Microphone") }
    @objc private func openAccessibilitySettings() { openPrivacySettings("Privacy_Accessibility") }

    private func openPrivacySettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }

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
