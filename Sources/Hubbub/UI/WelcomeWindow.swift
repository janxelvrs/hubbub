import AppKit
import SwiftUI

/// First-run guide: both permissions, the speech model, and a first dictation on one page.
struct WelcomeView: View {
    let status: AppStatus
    let retryModel: () -> Void
    let finish: () -> Void

    @AppStorage(Settings.trigger) private var trigger = TriggerKey.rightCommand
    @State private var askedForAccessibility = false
    @State var trial = ""
    @FocusState private var trialFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            CardSection(title: "Set up") {
                microphone
                RowDivider()
                accessibility
                RowDivider()
                model
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Try it").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 4)
                KeyCard()
                trialField
            }
            VStack(spacing: 0) { LoginItemRow() }.card()
            footer
        }
        .padding(.horizontal, 32)
        .padding(.top, 14)
        .padding(.bottom, 24)
        .frame(width: 560)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(.brand)
        .onChange(of: status.isReady, initial: true) { trialFocused = status.isReady }
        .task {
            // Permissions change in System Settings, and macOS does not report it.
            while !Task.isCancelled {
                status.refreshMicrophone()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            Logo().fill(.white).frame(width: 31, height: 26)
                .frame(width: 60, height: 60)
                .background(Color.brandGradient, in: RoundedRectangle(cornerRadius: 15))
            VStack(alignment: .leading, spacing: 3) {
                Text("Welcome to Hubbub").font(.system(size: 26, weight: .bold))
                Text("Talk instead of type. Your voice never leaves this Mac.")
                    .font(.system(size: 13)).foregroundStyle(.secondary)
            }
        }
    }

    private var microphone: some View {
        Row(icon: "mic.fill", title: "Microphone", detail: status.microphoneAllowed ? Microphone.inUse : "To hear you") {
            if status.microphoneAllowed {
                Checkmark()
            } else {
                Button("Allow") { Task { await status.requestMicrophone() } }.buttonStyle(BrandButtonStyle())
            }
        }
    }

    private var accessibility: some View {
        Row(
            icon: "keyboard.fill", title: "Accessibility",
            detail: askedForAccessibility && !status.hotkeyActive
                ? "In System Settings, turn on the switch next to Hubbub" : "To notice the key and insert your text"
        ) {
            if status.hotkeyActive {
                Checkmark()
            } else if askedForAccessibility {
                Button("Open Settings") { status.openAccessibilitySettings() }.buttonStyle(BrandButtonStyle())
            } else {
                Button("Allow") {
                    status.requestAccessibility()
                    askedForAccessibility = true
                }
                .buttonStyle(BrandButtonStyle())
            }
        }
    }

    private var model: some View {
        Row(icon: "waveform", title: "Speech recognition", detail: modelDetail) {
            switch status.model {
            case .ready: Checkmark()
            case .loading: ProgressView().controlSize(.small)
            case .downloading(let fraction): ProgressView(value: fraction).frame(width: 110)
            case .failed: Button("Try Again", action: retryModel).buttonStyle(BrandButtonStyle())
            }
        }
    }

    private var modelDetail: String {
        switch status.model {
        case .ready: "Works offline from now on"
        case .loading: "Getting ready, this can take a minute the first time"
        case .downloading(let fraction): "Downloading about 460 MB, only once: \(Int(fraction * 100))%"
        case .failed(let reason): reason
        }
    }

    private var trialField: some View {
        TextField(
            status.isReady ? "Tap \(trigger.title), say something, tap again" : "Finish the steps above first",
            text: $trial, axis: .vertical
        )
        .textFieldStyle(.plain)
        .font(.system(size: 14))
        .lineLimit(2...4)
        .focused($trialFocused)
        .disabled(!status.isReady)
        .padding(12)
        .card()
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Logo().fill(.secondary).frame(width: 13, height: 11)
            Text("Hubbub lives in the menu bar at the top of your screen.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
            Spacer()
            Button("Done", action: finish).buttonStyle(BrandButtonStyle()).disabled(!status.isReady)
        }
    }
}

private struct Checkmark: View {
    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 20)).foregroundStyle(.green)
            .accessibilityLabel("Done")
    }
}

@MainActor
final class WelcomeWindow: NSObject, NSWindowDelegate {
    private let status: AppStatus
    private let retryModel: () -> Void
    private var window: NSWindow?

    init(status: AppStatus, retryModel: @escaping () -> Void) {
        self.status = status
        self.retryModel = retryModel
    }

    func show() {
        if window == nil {
            let view = WelcomeView(status: status, retryModel: retryModel) { [weak self] in self?.window?.close() }
            let controller = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.title = "Welcome to Hubbub"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.delegate = self
            // Otherwise the window is still empty here and centered by its corner.
            window.setContentSize(controller.view.fittingSize)
            window.center()
            self.window = window
            returnAfterPermission()
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Closing the window counts as finished once everything works. Otherwise the guide returns on the next launch.
    func windowWillClose(_ notification: Notification) {
        if status.isReady { UserDefaults.standard.set(true, forKey: Settings.welcomed) }
        window = nil
    }

    /// Comes back to the front when the switch in System Settings has been turned on.
    private func returnAfterPermission() {
        guard !status.hotkeyActive else { return }
        withObservationTracking { _ = status.hotkeyActive } onChange: { [weak self] in
            Task { @MainActor in if let self, self.window != nil { self.show() } }
        }
    }
}
