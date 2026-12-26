import AppKit

/// Globaler Event-Tap für die Aufnahmetaste und Escape. Braucht die Bedienungshilfen-Freigabe.
@MainActor
final class HotkeyMonitor {
    /// Markiert von uns selbst erzeugte Tastendrücke, damit der Tap sie ignoriert.
    nonisolated static let syntheticMarker: Int64 = 0x4D554D42

    var onAction: ((TriggerLogic.Action) -> Void)?

    private static let escapeKeyCode: Int64 = 53

    private var logic = TriggerLogic()
    private var tap: CFMachPort?

    func start() -> Bool {
        guard tap == nil else { return true }
        let types: [CGEventType] = [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1.rawValue)) }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, context in
                let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(context!).takeUnretainedValue()
                // Der Tap hängt an der Main-Runloop, der Callback läuft also auf dem Main-Thread.
                let swallow = MainActor.assumeIsolated { monitor.handle(type, event) }
                return swallow ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }

        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        return true
    }

    func reset() { logic.reset() }

    /// Liefert true, wenn das Ereignis nicht an die aktive App weitergehen soll.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        if event.getIntegerValueField(.eventSourceUserData) == Self.syntheticMarker { return false }

        let now = ProcessInfo.processInfo.systemUptime
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let trigger = Settings.triggerKey

        switch type {
        case .flagsChanged where keyCode == trigger.keyCode:
            let isDown = event.flags.rawValue & trigger.flag != 0
            emit(isDown ? logic.triggerDown(at: now) : logic.triggerUp(at: now))
        case .keyDown where keyCode == Self.escapeKeyCode && logic.isRecording:
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 { emit(logic.escape(at: now)) }
            return true
        case .flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown:
            emit(logic.otherInput())
        default:
            break
        }
        return false
    }

    private func emit(_ action: TriggerLogic.Action?) {
        guard let action else { return }
        // Entkoppelt vom Tap: Ein langsamer Callback würde die Tastatur systemweit verzögern.
        DispatchQueue.main.async { self.onAction?(action) }
    }
}
