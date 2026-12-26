import AVFoundation
import SwiftUI

struct GeneralPage: View {
    let status: AppStatus
    @Bindable var updater: Updater
    @AppStorage(Settings.microphoneID) private var microphoneID = ""
    @AppStorage(Settings.sounds) private var sounds = true
    @AppStorage(Settings.livePreview) private var livePreview = true
    @AppStorage(Settings.paragraphs) private var paragraphs = true
    @AppStorage(Settings.removeFillers) private var removeFillers = true
    @AppStorage(Settings.trailingSpace) private var trailingSpace = true
    @AppStorage(Settings.learn) private var learn = true
    @AppStorage(Settings.saveHistory) private var saveHistory = true
    @State private var microphones = Microphone.all()

    var body: some View {
        Page(title: "General", subtitle: "Speak anywhere. Everything stays on this Mac.") {
            permissions
            KeyCard()
            CardSection(title: "Recording") {
                Row(icon: "mic.fill", title: "Microphone", detail: Microphone.inUse) { microphonePicker }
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
                LoginItemRow()
                RowDivider()
                ToggleRow(
                    icon: "arrow.down.circle.fill", title: "Check for updates",
                    detail: "Asks GitHub once a day", isOn: $updater.checksAutomatically)
                RowDivider()
                Row(icon: "info", title: "Version \(Updater.version)") {
                    Button("Check Now", action: updater.check).buttonStyle(BrandButtonStyle())
                }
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
                        Button("Allow…") { Task { await status.requestMicrophone() } }.buttonStyle(BrandButtonStyle())
                    }
                }
                if !status.microphoneAllowed, !status.hotkeyActive { RowDivider() }
                if !status.hotkeyActive {
                    Row(icon: "keyboard.fill", title: "Accessibility", detail: "To notice the key and insert text") {
                        Button("Allow…") { status.allowAccessibility() }.buttonStyle(BrandButtonStyle())
                    }
                }
            }
        }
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
}
