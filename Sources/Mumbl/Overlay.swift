import AppKit
import SwiftUI

@MainActor
@Observable
final class OverlayModel {
    enum Phase: Equatable { case recording, transcribing, message(String) }

    static let barCount = 24
    var phase: Phase = .recording
    var hint: String?
    var preview = ""
    var levels = [Float](repeating: 0, count: barCount)

    func push(_ rms: Float) {
        // -50 dB bis -10 dB auf 0 bis 1.
        let db = 20 * log10(max(rms, 0.00001))
        levels.removeFirst()
        levels.append(min(1, max(0, (db + 50) / 40)))
    }
}

struct OverlayView: View {
    let model: OverlayModel

    /// Nur das Ende des Textes, an einer Wortgrenze gekürzt.
    private var previewTail: String {
        let limit = 120
        guard model.preview.count > limit else { return model.preview }
        return "… " + model.preview.suffix(limit).drop { $0 != " " }.dropFirst()
    }

    var body: some View {
        VStack(spacing: 8) {
            if case .message = model.phase {} else if !model.preview.isEmpty {
                Text(previewTail).lineLimit(3).frame(width: 460, alignment: .leading)
            }
            status
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minHeight: 38)
        .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 19))
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    private var status: some View {
        HStack(spacing: 10) {
            switch model.phase {
            case .recording:
                Circle().fill(.red).frame(width: 8, height: 8)
                if let hint = model.hint {
                    Text(hint)
                } else {
                    HStack(spacing: 2) {
                        ForEach(model.levels.indices, id: \.self) { i in
                            Capsule().fill(.white).frame(width: 3, height: 3 + CGFloat(model.levels[i]) * 19)
                        }
                    }
                    .animation(.linear(duration: 0.08), value: model.levels)
                }
            case .transcribing:
                ProgressView().controlSize(.small)
                Text("Transcribing…")
            case .message(let text):
                Text(text)
            }
        }
        .frame(height: 22)
    }
}

/// Kleine Anzeige am unteren Bildschirmrand. Nimmt nie den Fokus und keine Klicks an.
@MainActor
final class Overlay {
    let model = OverlayModel()
    private var hideTask: Task<Void, Never>?

    private lazy var panel: NSPanel = {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 130),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.contentView = NSHostingView(rootView: OverlayView(model: model))
        return panel
    }()

    func showRecording() {
        model.levels = [Float](repeating: 0, count: OverlayModel.barCount)
        model.hint = nil
        model.preview = ""
        show(.recording)
    }

    func showTranscribing() { show(.transcribing) }

    func showMessage(_ text: String) {
        show(.message(text))
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { self?.hide() }
        }
    }

    func hide() {
        hideTask?.cancel()
        panel.orderOut(nil)
    }

    private func show(_ phase: OverlayModel.Phase) {
        hideTask?.cancel()
        model.phase = phase
        if !panel.isVisible {
            let mouse = NSEvent.mouseLocation
            let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
            if let area = screen?.visibleFrame {
                panel.setFrameOrigin(NSPoint(x: area.midX - panel.frame.width / 2, y: area.minY + 24))
            }
        }
        panel.orderFrontRegardless()
    }
}
