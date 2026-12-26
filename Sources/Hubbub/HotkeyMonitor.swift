import AppKit

/// Global event tap for the recording key and Escape. Needs the Accessibility permission.
@MainActor
final class HotkeyMonitor {
    /// Marks key presses we generate ourselves, so that the tap ignores them.
    nonisolated static let syntheticMarker: Int64 = 0x4D554D42

    var onAction: ((TriggerLogic.Action) -> Void)?
    /// When the user last pressed any key. Only the time, never which key.
    private(set) var lastKeyPress: TimeInterval = 0

    private static let escapeKeyCode: Int64 = 53

    private var logic = TriggerLogic()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    func start() -> Bool {
        guard tap == nil else { return true }
        let types: [CGEventType] = [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1.rawValue)) }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, context in
                let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(context!).takeUnretainedValue()
                // The tap runs on the main run loop, so this callback is on the main thread.
                let swallow = MainActor.assumeIsolated { monitor.handle(type, event) }
                return swallow ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }

        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        return true
    }

    /// Needed when the permission is withdrawn: the old tap never works again.
    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        (tap, source) = (nil, nil)
        reset()
    }

    func reset() { logic.reset() }

    /// Returns true if the event should not reach the active app.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            // The release may have been missed meanwhile. Without this, the recording would go on unnoticed.
            if !CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(Settings.triggerKey.keyCode)) {
                emit(logic.triggerUp(at: ProcessInfo.processInfo.systemUptime))
            }
            return false
        }
        if event.getIntegerValueField(.eventSourceUserData) == Self.syntheticMarker { return false }

        let now = ProcessInfo.processInfo.systemUptime
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let trigger = Settings.triggerKey
        if type == .keyDown { lastKeyPress = now }

        switch type {
        case .flagsChanged where keyCode == trigger.keyCode:
            let isDown = event.flags.rawValue & trigger.flag != 0
            emit(isDown ? logic.triggerDown(at: now) : logic.triggerUp(at: now))
        case .keyDown where keyCode == Self.escapeKeyCode && logic.isRecording:
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 { emit(logic.escape(at: now)) }
            return true
        case .flagsChanged, .keyDown:
            emit(logic.otherInput(at: now, isClick: false))
        case .leftMouseDown, .rightMouseDown:
            emit(logic.otherInput(at: now, isClick: true))
        default:
            break
        }
        return false
    }

    private func emit(_ action: TriggerLogic.Action?) {
        guard let action else { return }
        // Decoupled from the tap: a slow callback would delay the keyboard system-wide.
        DispatchQueue.main.async { self.onAction?(action) }
    }
}
