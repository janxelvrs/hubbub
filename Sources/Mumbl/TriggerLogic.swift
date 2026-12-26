import Foundation

/// Entscheidet, was die Aufnahmetaste und Escape bewirken. Reine Logik ohne Systemzugriff.
///
/// Kurz tippen: Aufnahme läuft weiter, bis erneut getippt wird.
/// Gedrückt halten: Aufnahme endet beim Loslassen.
/// Taste als Teil eines Kürzels (z. B. rechte Command + C): zählt nicht als Diktat.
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

    /// Andere Taste oder Mausklick, während die Aufnahmetaste unten ist.
    mutating func otherInput() -> Action? {
        defer { press = nil }
        if case .starting = press { return end(.cancel) }
        return nil
    }

    mutating func escape(at time: TimeInterval) -> Action? {
        guard isRecording else { return nil }
        if let first = firstEscape, time - first <= Self.escapeWindow { return end(.cancel) }
        firstEscape = time
        return .askToConfirmCancel
    }

    /// Aufnahme wurde von außen beendet, z. B. durch einen Mikrofonfehler.
    mutating func reset() { _ = end(.cancel) }

    private mutating func end(_ action: Action) -> Action {
        isRecording = false
        press = nil
        firstEscape = nil
        return action
    }
}
