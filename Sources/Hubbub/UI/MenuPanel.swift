import AVFoundation
import AppKit
import SwiftUI

/// Panel below the menu bar icon: only what you need every day.
struct MenuPanel: View {
    let history: HistoryStore
    let status: AppStatus
    let updater: Updater
    let retryModel: () -> Void
    let openSettings: () -> Void

    @AppStorage(Settings.trigger) private var trigger = TriggerKey.rightCommand
    @AppStorage(Settings.microphoneID) private var microphoneID = ""
    @AppStorage(Settings.sounds) private var sounds = true
    @AppStorage(Settings.livePreview) private var livePreview = true
    @AppStorage(Settings.paragraphs) private var paragraphs = true
    @AppStorage(Settings.learn) private var learn = true
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            permissions
            if let version = updater.available {
                Button("Update to \(version)…", action: updater.check).buttonStyle(BrandButtonStyle())
            }
            if let last = history.entries.first { lastDictation(last) }
            VStack(spacing: 0) {
                choice("Key", value: trigger.title) {
                    Picker("Key", selection: $trigger) {
                        ForEach(TriggerKey.allCases) { Text($0.title).tag($0) }
                    }
                }
                Divider().padding(.horizontal, 12)
                choice("Microphone", value: Microphone.selected()?.localizedName ?? "None") {
                    Picker("Microphone", selection: $microphoneID) {
                        Text("Automatic").tag("")
                        ForEach(Microphone.all(), id: \.uniqueID) { Text($0.localizedName).tag($0.uniqueID) }
                    }
                }
            }
            .card()
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    Tile(title: "Preview", icon: "text.bubble.fill", isOn: $livePreview)
                    Tile(title: "Sounds", icon: "speaker.wave.2.fill", isOn: $sounds)
                }
                GridRow {
                    Tile(title: "Paragraphs", icon: "paragraphsign", isOn: $paragraphs)
                    Tile(title: "Learning", icon: "sparkles", isOn: $learn)
                }
            }
            footer
        }
        .padding(14)
        .frame(width: 300)
        .tint(.brand)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Logo().fill(.white).frame(width: 16, height: 13)
                .frame(width: 30, height: 30)
                .background(Color.brandGradient, in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text("Hubbub").font(.system(size: 14, weight: .bold))
                HStack(spacing: 5) {
                    Circle().fill(status.isReady ? .green : .orange).frame(width: 6, height: 6)
                    Text(status.text).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if case .failed = status.model {
                IconButton(title: "Reload model", icon: "arrow.clockwise", tint: .brand, action: retryModel)
            }
            Text(Updater.version).font(.system(size: 10).monospacedDigit()).foregroundStyle(.tertiary)
                .frame(maxHeight: .infinity, alignment: .top)
                .accessibilityLabel("Version \(Updater.version)")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var permissions: some View {
        if !status.microphoneAllowed {
            Button("Allow Microphone…") { Task { await status.requestMicrophone() } }.buttonStyle(BrandButtonStyle())
        }
        if !status.hotkeyActive {
            Button("Allow Accessibility…", action: status.allowAccessibility).buttonStyle(BrandButtonStyle())
        }
    }

    private func lastDictation(_ entry: HistoryStore.Entry) -> some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(entry.text, forType: .string)
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                copied = false
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(copied ? "Copied" : "Last dictation")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(copied ? Color.brand : .secondary)
                    Text(CorrectionFinder.normalized(entry.text))
                        .font(.system(size: 12)).lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(copied ? Color.brand : .secondary)
            }
            .padding(12)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Copy last dictation")
    }

    private func choice(_ title: String, value: String, @ViewBuilder picker: () -> some View) -> some View {
        Menu {
            picker().pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 12, weight: .medium))
                Spacer(minLength: 12)
                Text(value).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel("\(title), \(value)")
    }

    private var footer: some View {
        HStack {
            Button(action: openSettings) { Label("Settings", systemImage: "gearshape") }
                .keyboardShortcut(",")
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .buttonStyle(.plain)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }
}

/// A toggle as a tile: colored means on.
private struct Tile: View {
    let title: String
    let icon: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold)).frame(width: 18)
                Text(title).font(.system(size: 12, weight: .medium))
                Spacer(minLength: 0)
            }
            .foregroundStyle(isOn ? Color.brand : .secondary)
            .padding(.horizontal, 11)
            .frame(height: 38)
            .frame(maxWidth: .infinity)
            .background(
                isOn ? Color.brand.opacity(0.14) : .primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 11))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// Menu bar icon with its panel. Returns focus to the previous app after closing.
@MainActor
final class MenuBarItem: NSObject, NSPopoverDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private let makePanel: () -> MenuPanel
    private var previousApp: NSRunningApplication?
    private var closedAt: TimeInterval = 0

    init(makePanel: @escaping () -> MenuPanel) {
        self.makePanel = makePanel
        super.init()
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        item.button?.image = Logo.menuBarImage
        item.button?.target = self
        item.button?.action = #selector(toggle)
    }

    func close() { popover.performClose(nil) }

    @objc private func toggle() {
        guard !popover.isShown, let button = item.button else { return close() }
        // The same click may have closed the panel already, so do not reopen it right away.
        guard ProcessInfo.processInfo.systemUptime - closedAt > 0.25 else { return }
        previousApp = NSWorkspace.shared.frontmostApplication
        // Rebuilt every time, so that microphones and the last dictation are current.
        let controller = NSHostingController(rootView: makePanel())
        controller.sizingOptions = .preferredContentSize
        popover.contentViewController = controller
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        closedAt = ProcessInfo.processInfo.systemUptime
        let app = previousApp
        previousApp = nil
        popover.contentViewController = nil
        // Wait briefly: a click into another app or the settings takes precedence.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            let ownWindowOpen = NSApp.windows.contains { $0.isVisible && $0.styleMask.contains(.titled) }
            if NSApp.isActive, !ownWindowOpen, app != .current { app?.activate() }
        }
    }
}
