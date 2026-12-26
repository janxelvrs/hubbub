import AppKit

/// Inserts text through the clipboard and Cmd+V, then restores the previous clipboard contents.
@MainActor
final class Paster {
    private static let restoreDelay: Duration = .seconds(2)

    private struct Pending {
        let items: [NSPasteboardItem]
        let changeCount: Int
        let task: Task<Void, Never>
    }

    private let pasteboard = NSPasteboard.general
    private var pending: Pending?

    /// Returns false if the text could not be inserted. It then stays on the clipboard.
    func paste(_ text: String) -> Bool {
        guard AXIsProcessTrusted(), let (down, up) = Self.commandV() else {
            copy(text)
            return false
        }

        let previous: [NSPasteboardItem]
        if let pending, pending.changeCount == pasteboard.changeCount {
            // Two dictations in quick succession: the real contents are still the ones we saved.
            previous = pending.items
        } else {
            previous = snapshot()
        }
        pending?.task.cancel()

        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        // Convention that tells clipboard managers not to store this entry.
        item.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
        clear()
        pasteboard.writeObjects([item])

        // Before posting: whatever is copied from here on belongs to someone else.
        let changeCount = pasteboard.changeCount

        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)

        let task = Task { [weak self] in
            try? await Task.sleep(for: Self.restoreDelay)
            guard !Task.isCancelled, let self else { return }
            self.pending = nil
            // If something was copied in the meantime, the new contents win.
            guard self.pasteboard.changeCount == changeCount else { return }
            self.clear()
            if !previous.isEmpty { self.pasteboard.writeObjects(previous) }
        }
        pending = Pending(items: previous, changeCount: changeCount, task: task)
        return true
    }

    /// Leaves the text on the clipboard for good.
    func copy(_ text: String) {
        pending?.task.cancel()
        pending = nil
        clear()
        pasteboard.setString(text, forType: .string)
    }

    /// Without this option, macOS offers the clipboard to the user's other devices (Universal Clipboard).
    private func clear() { pasteboard.prepareForNewContents(with: .currentHostOnly) }

    /// Copies every format, because the original items become invalid once the clipboard is overwritten.
    private func snapshot() -> [NSPasteboardItem] {
        let items = pasteboard.pasteboardItems ?? []
        // Password managers clear their entry after a while. A restored copy would stay forever.
        guard !items.contains(where: { $0.types.contains(.init("org.nspasteboard.ConcealedType")) }) else { return [] }
        return items.map { original in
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
