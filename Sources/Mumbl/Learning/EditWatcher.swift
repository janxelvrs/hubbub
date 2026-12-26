import AppKit
import ApplicationServices

/// Watches the text field briefly after pasting and reports what became of the text.
/// The field contents stay in memory and are discarded afterwards.
actor EditWatcher {
    private static let duration: Duration = .seconds(90)
    private static let interval: Duration = .milliseconds(700)
    private static let maxLength = 50_000

    /// A text field in another app. Accessibility elements may be used from any thread.
    struct Field: @unchecked Sendable {
        let element: AXUIElement
    }

    private var watch: Task<Void, Never>?

    /// Remembers the focused field in the background, before the text is pasted.
    nonisolated func captureField(in app: pid_t) -> Task<Field?, Never> {
        Task.detached { Self.focusedField(in: app) }
    }

    /// Ends a running observation and evaluates it right away.
    func finish() async {
        watch?.cancel()
        await watch?.value
        watch = nil
    }

    func start(pasted: String, app: pid_t, field: Task<Field?, Never>, onEdit: @escaping @MainActor (_ original: String, _ edited: String) -> Void) async {
        await finish()
        let original = CorrectionFinder.normalized(pasted)
        watch = Task {
            guard let edited = await Self.follow(original, in: field.value, of: app), edited != original else { return }
            await onEdit(original, edited)
        }
    }

    /// Last state of the pasted text before the field was cleared, disappeared, or time ran out.
    private static func follow(_ original: String, in captured: Field?, of app: pid_t) async -> String? {
        // The app needs a moment to show the pasted text.
        var field: (element: AXUIElement, before: String, after: String)?
        for _ in 0..<5 where field == nil {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return nil }
            guard let candidate = captured ?? focusedField(in: app), let value = text(of: candidate.element),
                let range = value.range(of: original)
            else { continue }
            // With the same text twice, we cannot tell which one was just pasted.
            guard value.range(of: original, options: .backwards) == range else { return nil }
            field = (candidate.element, String(value[..<range.lowerBound]), String(value[range.upperBound...]))
        }
        guard let field else { return nil }

        var latest = original
        let clock = ContinuousClock()
        let end = clock.now + duration
        while clock.now < end {
            try? await Task.sleep(for: interval)
            guard Settings.isOn(Settings.learn) else { return nil }
            guard let value = text(of: field.element),
                let region = CorrectionFinder.editedRegion(in: value, before: field.before, after: field.after)
            else { break }
            // An empty field usually means the message was sent. The state before that counts.
            guard !region.trimmingCharacters(in: .whitespaces).isEmpty else { break }
            latest = region
            if Task.isCancelled { break }
        }
        return latest
    }

    private static func focusedField(in app: pid_t) -> Field? {
        let application = AXUIElementCreateApplication(app)
        AXUIElementSetMessagingTimeout(application, 0.3)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
            let focused, CFGetTypeID(focused) == AXUIElementGetTypeID()
        else {
            // Electron apps such as Slack expose their text fields only after this request.
            AXUIElementSetAttributeValue(application, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            return nil
        }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.3)
        guard string(element, kAXSubroleAttribute) != kAXSecureTextFieldSubrole as String else { return nil }
        return Field(element: element)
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
