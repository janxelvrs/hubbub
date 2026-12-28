import AppKit
import ApplicationServices

/// Decides when an edited text is worth evaluating: once the user pauses, and at the end.
struct EditProgress {
    static let pause: Duration = .seconds(4)

    private var latest: String
    private var reported: String
    private var changedAt: ContinuousClock.Instant

    init(original: String, at now: ContinuousClock.Instant) {
        (latest, reported, changedAt) = (original, original, now)
    }

    /// Returns the text if it changed since the last report and has been stable for a while.
    mutating func update(_ text: String, at now: ContinuousClock.Instant) -> String? {
        if text != latest { (latest, changedAt) = (text, now) }
        return now - changedAt >= Self.pause ? finish() : nil
    }

    /// Returns the last state if it was not reported yet.
    mutating func finish() -> String? {
        guard latest != reported else { return nil }
        reported = latest
        return latest
    }
}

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
        // Can be called several times for the same text while the user keeps editing.
        await finish()
        let original = CorrectionFinder.normalized(pasted)
        watch = Task {
            await Self.follow(original, in: field.value, of: app) { await onEdit(original, $0) }
        }
    }

    /// Reports the edited text after each pause, and its last state before the field was cleared,
    /// disappeared, or time ran out.
    private static func follow(
        _ original: String, in captured: Field?, of app: pid_t, report: (String) async -> Void
    ) async {
        // The app needs a moment to show the pasted text.
        var field: (element: AXUIElement, before: String, after: String)?
        for _ in 0..<5 where field == nil {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            guard let candidate = captured ?? focusedField(in: app), let value = text(of: candidate.element),
                let range = value.range(of: original)
            else { continue }
            // With the same text twice, we cannot tell which one was just pasted.
            guard value.range(of: original, options: .backwards) == range else { return }
            field = (candidate.element, String(value[..<range.lowerBound]), String(value[range.upperBound...]))
        }
        guard let field else { return }

        let clock = ContinuousClock()
        var progress = EditProgress(original: original, at: clock.now)
        let end = clock.now + duration
        while clock.now < end {
            try? await Task.sleep(for: interval)
            guard Settings.isOn(Settings.learn) else { return }
            guard let value = text(of: field.element),
                let region = CorrectionFinder.editedRegion(in: value, before: field.before, after: field.after)
            else { break }
            // An empty field usually means the message was sent. The state before that counts.
            guard !region.trimmingCharacters(in: .whitespaces).isEmpty else { break }
            if let edited = progress.update(region, at: clock.now) { await report(edited) }
            if Task.isCancelled { break }
        }
        if let edited = progress.finish() { await report(edited) }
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
