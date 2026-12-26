import AVFoundation
import AppKit

/// State shown in the menu bar panel and the settings window.
@MainActor
@Observable
final class AppStatus {
    enum Model: Equatable { case loading, downloading(Double), ready, failed(String) }

    var model = Model.loading
    var hotkeyActive = false
    var microphoneAllowed = false

    var isReady: Bool { model == .ready && hotkeyActive && microphoneAllowed }

    var text: String {
        switch model {
        case .failed(let reason): "Model error: \(reason)"
        case .downloading(let fraction): "Downloading model: \(Int(fraction * 100))%"
        case .loading: "Preparing model…"
        case .ready: hotkeyActive && microphoneAllowed ? "Ready" : "Permissions missing"
        }
    }

    func refreshMicrophone() {
        microphoneAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    /// macOS shows its own dialog only once. Afterwards the choice can only be changed in System Settings.
    func requestMicrophone() async {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
        } else if !microphoneAllowed {
            openMicrophoneSettings()
        }
        refreshMicrophone()
    }

    /// Adds the app to the Accessibility list. macOS then offers to open System Settings.
    func requestAccessibility() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// The request also puts the app on the list in System Settings.
    func allowAccessibility() {
        requestAccessibility()
        openAccessibilitySettings()
    }

    func openMicrophoneSettings() { openPrivacySettings("Privacy_Microphone") }
    func openAccessibilitySettings() { openPrivacySettings("Privacy_Accessibility") }

    private func openPrivacySettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}
