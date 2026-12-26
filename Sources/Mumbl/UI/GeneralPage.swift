import AVFoundation
import ServiceManagement
import SwiftUI

struct GeneralPage: View {
    let status: AppStatus
    @AppStorage(Settings.trigger) private var trigger = TriggerKey.rightCommand
    @AppStorage(Settings.microphoneID) private var microphoneID = ""
    @AppStorage(Settings.sounds) private var sounds = true
    @AppStorage(Settings.livePreview) private var livePreview = true
    @AppStorage(Settings.paragraphs) private var paragraphs = true
    @AppStorage(Settings.removeFillers) private var removeFillers = true
    @AppStorage(Settings.trailingSpace) private var trailingSpace = true
    @AppStorage(Settings.learn) private var learn = true
    @AppStorage(Settings.saveHistory) private var saveHistory = true
    @State private var loginItem = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var microphones = Microphone.all()

    var body: some View {
        Page(title: "General", subtitle: "Speak anywhere. Everything stays on this Mac.") {
            permissions
            keyCard
            CardSection(title: "Recording") {
                Row(icon: "mic.fill", title: "Microphone", detail: microphoneInUse) { microphonePicker }
                RowDivider()
                ToggleRow(
                    icon: "text.bubble.fill", title: "Live preview", detail: "Show the text while you speak",
                    isOn: $livePreview)
                RowDivider()
                ToggleRow(icon: "speaker.wave.2.fill", title: "Start and stop sounds", isOn: $sounds)
            }
            CardSection(title: "Text") {
                ToggleRow(
                    icon: "paragraphsign", title: "Paragraphs", detail: "Break up long dictations", isOn: $paragraphs)
                RowDivider()
                ToggleRow(
                    icon: "scissors", title: "Remove filler words", detail: "Drops “uhm”, “hmm” and “ähm”",
                    isOn: $removeFillers)
                RowDivider()
                ToggleRow(
                    icon: "space", title: "Trailing space", detail: "So you can keep typing right away",
                    isOn: $trailingSpace)
                RowDivider()
                ToggleRow(
                    icon: "sparkles", title: "Learn from corrections",
                    detail: "Adds a replacement when you fix the same name or term repeatedly", isOn: $learn)
            }
            CardSection(title: "App") {
                ToggleRow(
                    icon: "clock.fill", title: "Save history",
                    detail: "Text only, never audio. Keeps the last \(HistoryStore.limit)", isOn: $saveHistory)
                RowDivider()
                ToggleRow(
                    icon: "power", title: "Launch at login", detail: loginError,
                    isOn: Binding(get: { loginItem }, set: setLoginItem))
            }
        }
        .onAppear { microphones = Microphone.all() }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasConnectedNotification)) { _ in
            microphones = Microphone.all()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasDisconnectedNotification)) { _ in
            microphones = Microphone.all()
        }
    }

    @ViewBuilder private var permissions: some View {
        if !status.microphoneAllowed || !status.hotkeyActive {
            CardSection(title: "Needed before you can dictate") {
                if !status.microphoneAllowed {
                    Row(icon: "mic.slash.fill", title: "Microphone", detail: "To hear you") {
                        Button("Allow…") { status.openMicrophoneSettings() }.buttonStyle(BrandButtonStyle())
                    }
                }
                if !status.microphoneAllowed, !status.hotkeyActive { RowDivider() }
                if !status.hotkeyActive {
                    Row(icon: "keyboard.fill", title: "Accessibility", detail: "To notice the key and insert text") {
                        Button("Allow…") { status.openAccessibilitySettings() }.buttonStyle(BrandButtonStyle())
                    }
                }
            }
        }
    }

    private var keyCard: some View {
        HStack(spacing: 20) {
            Text(trigger.symbol)
                .font(.system(size: 28, weight: .semibold, design: .rounded))
                .frame(width: 68, height: 68)
                .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.35)))
            VStack(alignment: .leading, spacing: 5) {
                Text(trigger.title).font(.system(size: 18, weight: .bold))
                Text("Tap to start, tap again to stop.\nOr hold while you talk. Esc twice cancels.")
                    .font(.system(size: 12, weight: .medium)).lineSpacing(2)
            }
            Spacer(minLength: 0)
            Menu {
                Picker("Key", selection: $trigger) {
                    ForEach(TriggerKey.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                Text("Change")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(.white.opacity(0.2), in: Capsule())
                    .contentShape(Capsule())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Change recording key")
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(Color.brandGradient, in: RoundedRectangle(cornerRadius: 18))
    }

    private var microphoneInUse: String {
        Microphone.selected().map { "Now using \($0.localizedName)" } ?? "No usable microphone connected"
    }

    private var microphonePicker: some View {
        Picker("Microphone", selection: $microphoneID) {
            Text("Automatic").tag("")
            ForEach(microphones, id: \.uniqueID) { Text($0.localizedName).tag($0.uniqueID) }
            if !microphoneID.isEmpty, !microphones.contains(where: { $0.uniqueID == microphoneID }) {
                Text("Not connected").tag(microphoneID)
            }
        }
        .labelsHidden()
        .frame(maxWidth: 220, alignment: .trailing)
    }

    private func setLoginItem(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        loginItem = SMAppService.mainApp.status == .enabled
    }
}
