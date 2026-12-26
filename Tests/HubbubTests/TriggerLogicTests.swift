import Testing
@testable import Hubbub

struct TriggerLogicTests {
    @Test func holdRecordsUntilRelease() {
        var t = TriggerLogic()
        #expect(t.triggerDown(at: 0) == .start)
        #expect(t.triggerUp(at: 2) == .finish)
        #expect(!t.isRecording)
    }

    @Test func tapTogglesHandsFree() {
        var t = TriggerLogic()
        #expect(t.triggerDown(at: 0) == .start)
        #expect(t.triggerUp(at: 0.1) == nil)
        #expect(t.isRecording)
        #expect(t.triggerDown(at: 5) == nil)
        #expect(t.triggerUp(at: 5.1) == .finish)
    }

    @Test func shortcutDiscardsRecordingItStarted() {
        var t = TriggerLogic()
        _ = t.triggerDown(at: 0)
        #expect(t.otherInput(at: 0.2, isClick: false) == .cancel)
        #expect(t.triggerUp(at: 1) == nil)
        _ = t.triggerDown(at: 2)
        #expect(t.otherInput(at: 2.2, isClick: true) == .cancel)
    }

    @Test func clickDuringLongHoldKeepsRecording() {
        var t = TriggerLogic()
        _ = t.triggerDown(at: 0)
        #expect(t.otherInput(at: 30, isClick: true) == nil)
        #expect(t.isRecording)
        #expect(t.triggerUp(at: 31) == .finish)
    }

    @Test func shortcutDuringHandsFreeKeepsRecording() {
        var t = TriggerLogic()
        _ = t.triggerDown(at: 0)
        _ = t.triggerUp(at: 0.1)
        _ = t.triggerDown(at: 3)
        #expect(t.otherInput(at: 3.1, isClick: false) == nil)
        #expect(t.triggerUp(at: 3.2) == nil)
        #expect(t.isRecording)
    }

    @Test func escapeNeedsConfirmation() {
        var t = TriggerLogic()
        #expect(t.escape(at: 0) == nil)
        _ = t.triggerDown(at: 0)
        _ = t.triggerUp(at: 0.1)
        #expect(t.escape(at: 1) == .askToConfirmCancel)
        #expect(t.escape(at: 4) == .askToConfirmCancel)
        #expect(t.escape(at: 4.5) == .cancel)
        #expect(!t.isRecording)
    }

    @Test func recoversFromMissedKeyUp() {
        var t = TriggerLogic()
        _ = t.triggerDown(at: 0)
        #expect(t.triggerDown(at: 9) == nil)
        #expect(t.triggerUp(at: 9.1) == .finish)
    }
}
