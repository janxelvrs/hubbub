import AppKit
import ApplicationServices

/// Beobachtet nach dem Einfügen kurz das Textfeld und meldet, was aus dem Text geworden ist.
/// Der Feldinhalt bleibt im Arbeitsspeicher und wird danach verworfen.
actor EditWatcher {
    private static let duration: Duration = .seconds(90)
    private static let interval: Duration = .milliseconds(700)
    private static let maxLength = 50_000

    private var watch: Task<Void, Never>?

    /// Beendet eine laufende Beobachtung und wertet sie sofort aus.
    func finish() async {
        watch?.cancel()
        await watch?.value
        watch = nil
    }

    func start(pasted: String, onEdit: @escaping @MainActor (_ original: String, _ edited: String) -> Void) async {
        await finish()
        let original = CorrectionFinder.normalized(pasted)
        watch = Task {
            guard let edited = await Self.follow(original), edited != original else { return }
            await onEdit(original, edited)
        }
    }

    /// Letzter Stand des eingefügten Textes, bevor das Feld geleert wurde, verschwand oder die Zeit um war.
    private static func follow(_ original: String) async -> String? {
        // Die App braucht einen Moment, bis sie den eingefügten Text anzeigt.
        var field: (element: AXUIElement, before: String, after: String)?
        for _ in 0..<5 where field == nil {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return nil }
            guard let element = focusedField(), let value = text(of: element),
                let range = value.range(of: original, options: .backwards)
            else { continue }
            field = (element, String(value[..<range.lowerBound]), String(value[range.upperBound...]))
        }
        guard let field else { return nil }

        var latest = original
        let clock = ContinuousClock()
        let end = clock.now + duration
        while clock.now < end {
            try? await Task.sleep(for: interval)
            guard let value = text(of: field.element),
                let region = CorrectionFinder.editedRegion(in: value, before: field.before, after: field.after)
            else { break }
            // Geleertes Feld heißt meist: Nachricht abgeschickt. Dann gilt der Stand davor.
            guard !region.trimmingCharacters(in: .whitespaces).isEmpty else { break }
            latest = region
            if Task.isCancelled { break }
        }
        return latest
    }

    private static func focusedField() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let application = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(application, 0.3)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
            let focused, CFGetTypeID(focused) == AXUIElementGetTypeID()
        else {
            // Electron-Apps wie Slack geben ihre Textfelder erst nach dieser Aufforderung frei.
            AXUIElementSetAttributeValue(application, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            return nil
        }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.3)
        guard string(element, kAXSubroleAttribute) != kAXSecureTextFieldSubrole as String else { return nil }
        return element
    }

    private static func text(of element: AXUIElement) -> String? {
        guard let value = string(element, kAXValueAttribute), value.utf16.count <= maxLength else { return nil }
        return CorrectionFinder.normalized(value)
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}
