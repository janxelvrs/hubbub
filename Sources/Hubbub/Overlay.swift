import AppKit
import SwiftUI

@MainActor
@Observable
final class OverlayModel {
    enum Phase: Equatable { case recording, transcribing, message(String), lesson(Lesson, more: Int) }

    static let barCount = 24
    var phase: Phase = .recording
    var hint: String?
    var preview = ""
    var levels = [Float](repeating: 0, count: barCount)

    func push(_ rms: Float) {
        // -50 dB to -10 dB mapped to 0 to 1.
        let db = 20 * log10(max(rms, 0.00001))
        levels.removeFirst()
        levels.append(min(1, max(0, (db + 50) / 40)))
    }
}

struct OverlayView: View {
    let model: OverlayModel

    /// Only the end of the text, shortened at a word boundary.
    private var previewTail: String {
        let limit = 120
        guard model.preview.count > limit else { return model.preview }
        let tail = model.preview.suffix(limit)
        let words = tail.drop { $0 != " " }.dropFirst()
        return "… " + (words.isEmpty ? tail : words)
    }

    private var showsPreview: Bool {
        switch model.phase {
        case .recording, .transcribing: !model.preview.isEmpty
        case .message, .lesson: false
        }
    }

    var body: some View {
        Group {
            if case .lesson(let lesson, let more) = model.phase { LessonView(lesson: lesson, more: more) } else { content }
        }
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 2)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsPreview {
                Text(previewTail).lineSpacing(2).lineLimit(3).frame(width: 440, alignment: .leading)
            }
            status
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .padding(.leading, showsPreview ? 16 : 9)
        .padding(.trailing, 16)
        .padding(.vertical, showsPreview ? 13 : 8)
        .background(Color(white: 0.09).opacity(0.94), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.12)))
    }

    private var status: some View {
        HStack(spacing: 11) {
            badge
            switch model.phase {
            case .recording:
                if let hint = model.hint { Text(hint) } else { levels }
            case .transcribing:
                Text("Transcribing…").foregroundStyle(.white.opacity(0.75))
            case .message(let text):
                Text(text)
            case .lesson:
                EmptyView()
            }
        }
        .frame(height: 24)
    }

    /// The app logo. It pulses while the text is being created.
    private var badge: some View {
        Logo().fill(.white).frame(width: 13, height: 11)
            .frame(width: 24, height: 24)
            .background(Color.brandGradient, in: RoundedRectangle(cornerRadius: 7))
            .phaseAnimator(model.phase == .transcribing ? [1, 0.45] : [1]) { view, opacity in
                view.opacity(opacity)
            } animation: { _ in .easeInOut(duration: 0.5) }
    }

    private var levels: some View {
        HStack(spacing: 2.5) {
            ForEach(model.levels.indices, id: \.self) { i in
                Capsule().frame(width: 3, height: 3 + CGFloat(model.levels[i]) * 19)
            }
        }
        .frame(height: 22)
        .foregroundStyle(Color.brandGradient)
        .animation(.linear(duration: 0.08), value: model.levels)
    }
}

/// Tiny note that the dictionary changed. Smaller than everything else, because nobody has to act on it.
struct LessonView: View {
    let lesson: Lesson
    /// How many further changes this note stands for.
    var more = 0

    private var parts: (icon: String, title: String, correction: Correction) {
        switch lesson {
        case .learned(let correction): ("sparkles", "Learned", correction)
        case .forgot(let correction): ("arrow.uturn.backward", "Forgot", correction)
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: parts.icon).font(.system(size: 9, weight: .bold)).foregroundStyle(Color.brandGradient)
            Text(parts.title).foregroundStyle(.white.opacity(0.6))
            Text("\(parts.correction.heard) → \(parts.correction.corrected)").foregroundStyle(.white)
            if more > 0 { Text("and \(more) more").foregroundStyle(.white.opacity(0.6)) }
        }
        .font(.system(size: 11, weight: .medium))
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(Color(white: 0.09).opacity(0.94), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
        .padding(.horizontal, 20)
    }
}

/// Small indicator at the bottom of the screen. Never takes focus or clicks.
@MainActor
final class Overlay {
    let model = OverlayModel()
    private var hideTask: Task<Void, Never>?
    /// Corrections are often evaluated when the next recording starts. They wait until the overlay is free.
    private var waitingLessons: [Lesson] = []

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
        hideLater()
    }

    /// Shows one note for all of them, right away or as soon as the overlay is no longer needed for something else.
    func showLessons(_ lessons: [Lesson]) {
        for lesson in lessons {
            // Learned and taken back before anyone saw it: nothing to report.
            if case .forgot(let correction) = lesson, let index = waitingLessons.firstIndex(of: .learned(correction)) {
                waitingLessons.remove(at: index)
            } else {
                waitingLessons.append(lesson)
            }
        }
        if !panel.isVisible, !waitingLessons.isEmpty { hide() }
    }

    /// Makes room for the waiting notes, as a single one, or disappears.
    func hide() {
        hideTask?.cancel()
        guard !waitingLessons.isEmpty else { return panel.orderOut(nil) }
        show(.lesson(waitingLessons[0], more: waitingLessons.count - 1))
        waitingLessons = []
        hideLater()
    }

    private func hideLater() {
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { self?.hide() }
        }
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
