import AppKit

/// Fügt Text per Zwischenablage und Cmd+V ein und stellt den alten Inhalt danach wieder her.
@MainActor
final class Paster {
    private static let restoreDelay: Duration = .seconds(1)

    private struct Pending {
        let items: [NSPasteboardItem]
        let changeCount: Int
        let task: Task<Void, Never>
    }

    private let pasteboard = NSPasteboard.general
    private var pending: Pending?

    /// Liefert false, wenn nicht eingefügt werden konnte. Der Text bleibt dann in der Zwischenablage.
    func paste(_ text: String) -> Bool {
        guard AXIsProcessTrusted(), let (down, up) = Self.commandV() else {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            return false
        }

        let previous: [NSPasteboardItem]
        if let pending, pending.changeCount == pasteboard.changeCount {
            // Zwei Diktate kurz hintereinander: Der eigentliche Inhalt ist noch der gemerkte.
            previous = pending.items
        } else {
            previous = snapshot()
        }
        pending?.task.cancel()

        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        // Konvention, damit Zwischenablage-Manager den Eintrag nicht speichern.
        item.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
        pasteboard.clearContents()
        pasteboard.writeObjects([item])

        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)

        let changeCount = pasteboard.changeCount
        let task = Task { [weak self] in
            try? await Task.sleep(for: Self.restoreDelay)
            guard !Task.isCancelled, let self else { return }
            self.pending = nil
            // Hat inzwischen jemand kopiert, gewinnt der neue Inhalt.
            guard self.pasteboard.changeCount == changeCount, !previous.isEmpty else { return }
            self.pasteboard.clearContents()
            self.pasteboard.writeObjects(previous)
        }
        pending = Pending(items: previous, changeCount: changeCount, task: task)
        return true
    }

    /// Kopiert alle Formate, denn die Originalobjekte werden beim Überschreiben ungültig.
    private func snapshot() -> [NSPasteboardItem] {
        (pasteboard.pasteboardItems ?? []).map { original in
            let copy = NSPasteboardItem()
            for type in original.types {
                if let data = original.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }

    private static func commandV() -> (CGEvent, CGEvent)? {
        let source = CGEventSource(stateID: .privateState)
        source?.userData = HotkeyMonitor.syntheticMarker
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: false)
        else { return nil }
        for event in [down, up] {
            event.flags = .maskCommand
            event.setIntegerValueField(.eventSourceUserData, value: HotkeyMonitor.syntheticMarker)
        }
        return (down, up)
    }
}
