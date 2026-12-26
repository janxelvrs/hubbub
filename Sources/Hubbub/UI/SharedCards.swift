import ServiceManagement
import SwiftUI

/// Shows the recording key, explains it, and lets you change it.
struct KeyCard: View {
    @AppStorage(Settings.trigger) private var trigger = TriggerKey.rightCommand

    var body: some View {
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
                    .fixedSize(horizontal: false, vertical: true)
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
}

struct LoginItemRow: View {
    @State private var isOn = SMAppService.mainApp.status == .enabled
    @State private var error: String?

    var body: some View {
        ToggleRow(icon: "power", title: "Launch at login", detail: error, isOn: Binding(get: { isOn }, set: set))
    }

    private func set(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        isOn = SMAppService.mainApp.status == .enabled
    }
}
