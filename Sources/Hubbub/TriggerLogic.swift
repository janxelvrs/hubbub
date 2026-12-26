import Foundation

/// Decides what the recording key and Escape do. Pure logic without system access.
///
/// Tap: recording continues until the next tap.
/// Hold: recording ends on release.
/// Key used in a shortcut (such as right Command + C): not a dictation.
struct TriggerLogic {
    enum Action: Equatable { case start, finish, cancel, askToConfirmCancel }

    static let holdThreshold: TimeInterval = 0.5
    static let escapeWindow: TimeInterval = 1.5

    private enum Press { case starting(TimeInterval), stopping }

    private(set) var isRecording = false
    private var press: Press?
    private var firstEscape: TimeInterval?

    mutating func triggerDown(at time: TimeInterval) -> Action? {
        if isRecording {
            press = .stopping
            return nil
        }
        press = .starting(time)
        firstEscape = nil
        isRecording = true
        return .start
    }

    mutating func triggerUp(at time: TimeInterval) -> Action? {
        defer { press = nil }
        switch press {
        case .starting(let began) where time - began >= Self.holdThreshold: return end(.finish)
        case .stopping: return end(.finish)
        default: return nil
        }
    }

    /// Another key or a mouse click while the recording key is down.
    /// Clicking into a text field during a long hold is not a shortcut, and must not discard the dictation.
    mutating func otherInput(at time: TimeInterval, isClick: Bool) -> Action? {
        if case .starting(let began) = press {
            if isClick, time - began >= Self.holdThreshold { return nil }
            return end(.cancel)
        }
        press = nil
        return nil
    }

    mutating func escape(at time: TimeInterval) -> Action? {
        guard isRecording else { return nil }
        if let first = firstEscape, time - first <= Self.escapeWindow { return end(.cancel) }
        firstEscape = time
        return .askToConfirmCancel
    }

    /// The recording was ended from outside, for example by a microphone error.
    mutating func reset() { _ = end(.cancel) }

    private mutating func end(_ action: Action) -> Action {
        isRecording = false
        press = nil
        firstEscape = nil
        return action
    }
}
