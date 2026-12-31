import AppKit
import Testing
@testable import VibeKey
@testable import VibeKeyCore

struct AppFeatureTests {
    @Test func fnAloneIsAFlagChangePair() throws {
        let pair = try #require(ActionRunner.keyboardEvents(for: try Keystroke(parse: "ctrl+fn")))
        let events = [pair.down, pair.up]
        #expect(events.map(\.type) == [.flagsChanged, .flagsChanged])
        #expect(events.map { $0.getIntegerValueField(.keyboardEventKeycode) } == [0x3F, 0x3F])
        #expect(events.map { $0.flags.contains(.maskSecondaryFn) } == [true, false])
        // Nothing may stay held after the release, Control included.
        #expect(pair.up.flags.isDisjoint(with: [.maskControl, .maskSecondaryFn]))
    }

    @Test func fnChordCarriesTheFnFlagOnBothEdges() throws {
        let pair = try #require(ActionRunner.keyboardEvents(for: try Keystroke(parse: "fn+cmd+a")))
        let events = [pair.down, pair.up]
        #expect(events.map(\.type) == [.keyDown, .keyUp])
        for event in events { #expect(event.flags.isSuperset(of: [.maskSecondaryFn, .maskCommand])) }
    }

    @MainActor
    struct Recorder {
        let model = ControlCenterModel(config: URL(fileURLWithPath: "/dev/null"), onConfigChanged: {})
        func flags(_ code: UInt16, _ flags: NSEvent.ModifierFlags) {
            _ = model.recorded(isFlags: true, keyCode: code, flags: flags)
        }
        func key(_ code: UInt16, _ flags: NSEvent.ModifierFlags) {
            _ = model.recorded(isFlags: false, keyCode: code, flags: flags)
        }
    }

    /// The pad cannot store Fn, so recording it must not quietly keep the rest of the chord.
    @MainActor
    @Test func deviceRecordingRefusesFnAndKeepsTheDraft() {
        for useKey in [true, false] {
            let recorder = Recorder()
            recorder.model.drafts[.check] = "f16"
            recorder.model.recording = .binding(.check)
            recorder.flags(0x3F, .function)
            if useKey { recorder.key(0x00, [.function, .command]) } else { recorder.flags(0x3F, []) }
            #expect(recorder.model.drafts[.check] == "f16")
            #expect(recorder.model.recording == nil)
            guard case .failed = recorder.model.writeStates[.check] else {
                Issue.record("expected an explanation")
                continue
            }
        }
    }

    @MainActor
    @Test func deviceRecordingStillTakesArrowsAndFunctionKeys() {
        for (code, name) in [(UInt16(0x7E), "up"), (0x60, "f5")] {
            let recorder = Recorder()
            recorder.model.recording = .binding(.check)
            recorder.key(code, .function)
            #expect(recorder.model.drafts[.check] == name)
        }
    }

    @MainActor
    @Test func djiRecorderRejectsFnInsteadOfSavingAShorterShortcut() throws {
        for sequence in ["globe", "fn-with-key", "already-held"] {
            let suite = "VibeKeyTests." + UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
            let mic = DJIMicController(defaults: defaults)
            let model = ControlCenterModel(dji: mic, config: URL(fileURLWithPath: "/dev/null"), onConfigChanged: {})
            model.recording = .djiShortcut(.single)
            if sequence != "already-held" {
                _ = model.recorded(isFlags: true, keyCode: 0x3F, flags: .function)
            }
            if sequence == "globe" {
                _ = model.recorded(isFlags: true, keyCode: 0x3F, flags: [])
            } else {
                _ = model.recorded(isFlags: false, keyCode: 0x00, flags: [.function, .command])
            }
            #expect(mic.shortcut == "ctrl+option+space")
            #expect(mic.message?.contains("Fn") == true)
            #expect(model.recording == nil)
            #expect(defaults.object(forKey: "djiShortcut") == nil)
        }
    }

    @MainActor
    @Test func pressThatStartsWithFnAlreadyDownCannotReplaceTheDeviceDraft() {
        let recorder = Recorder()
        recorder.model.drafts[.check] = "f16"
        recorder.model.recording = .binding(.check)
        recorder.key(0x00, [.function, .command])
        #expect(recorder.model.drafts[.check] == "f16")
        #expect(recorder.model.recording == nil)
    }

    @Test func fnChordsOfModifiersRecordInEitherOrder() {
        var tracker = FnTracker()
        let plain = Keystroke(keyCode: 0x3F, modifiers: [])
        let chord = Keystroke(keyCode: 0x3F, modifiers: .control)
        #expect(tracker.flagsChanged(keyCode: 0x3F, fnFlag: true, modifiers: []) == nil)
        #expect(tracker.flagsChanged(keyCode: 0x3F, fnFlag: false, modifiers: []) == plain)

        #expect(tracker.flagsChanged(keyCode: 0x3B, fnFlag: false, modifiers: .control) == nil)
        #expect(tracker.flagsChanged(keyCode: 0x3F, fnFlag: true, modifiers: .control) == nil)
        #expect(tracker.flagsChanged(keyCode: 0x3F, fnFlag: false, modifiers: .control) == chord)

        #expect(tracker.flagsChanged(keyCode: 0x3F, fnFlag: true, modifiers: []) == nil)
        #expect(tracker.flagsChanged(keyCode: 0x3B, fnFlag: true, modifiers: .control) == nil)
        #expect(tracker.flagsChanged(keyCode: 0x3F, fnFlag: false, modifiers: .control) == chord)
    }

    @Test func fnUsedWithAKeyIsNotAlsoRecordedAlone() {
        var tracker = FnTracker()
        _ = tracker.flagsChanged(keyCode: 0x3F, fnFlag: true, modifiers: [])
        #expect(tracker.keyDown(0x00) == true)
        #expect(tracker.flagsChanged(keyCode: 0x3F, fnFlag: false, modifiers: []) == nil)
    }

    @Test func recorderIgnoresTheFnFlagOnArrowsAndTranslatedKeys() {
        var tracker = FnTracker()
        #expect(tracker.keyDown(0x7E) == false)
        _ = tracker.flagsChanged(keyCode: 0x3F, fnFlag: true, modifiers: [])
        #expect(tracker.keyDown(0x73) == false)
        #expect(tracker.keyDown(0x60) == false)
    }

    @MainActor
    @Test func unplugClearsKeysDrawnAsPressed() {
        let model = Recorder().model
        model.connected = true
        model.pressed = [.check]
        model.connected = false
        #expect(model.pressed.isEmpty)
    }

    @MainActor
    @Test func aHeldKeyIsReleasedWithoutBuildingAnotherEvent() throws {
        var builds = 0, posted: [CGEventType] = []
        let held = HeldKeys(events: { builds += 1; return builds == 1 ? ActionRunner.keyboardEvents(for: $0) : nil },
                            post: { posted.append($0.type) })
        let key = try Keystroke(parse: "cmd+d")
        held.press(key, for: "mic")
        held.release("mic")
        held.release("mic")
        #expect(posted == [.keyDown, .keyUp])
        held.press(key, for: "mic")
        held.release("mic")
        #expect(posted == [.keyDown, .keyUp])
    }

    @MainActor
    @Test func batteryRequestsWaitForAStaleReading() {
        #expect(BatteryMonitor.isDue(now: 100, lastReading: nil, lastRequest: nil))
        #expect(!BatteryMonitor.isDue(now: 100, lastReading: nil, lastRequest: 98))
        #expect(BatteryMonitor.isDue(now: 100, lastReading: nil, lastRequest: 95))
        #expect(!BatteryMonitor.isDue(now: 399, lastReading: 100, lastRequest: 100))
        #expect(BatteryMonitor.isDue(now: 400, lastReading: 100, lastRequest: 100))
    }

    @Test func loginItemNeedingApprovalIsNotShownAsOn() {
        #expect(LoginItem.menuState(for: .enabled) == .on)
        #expect(LoginItem.menuState(for: .requiresApproval) == .mixed)
        #expect(LoginItem.menuState(for: .notRegistered) == .off)
        #expect(LoginItem.menuState(for: .notFound) == .off)
    }

    @Test func padMicrophoneIsNamed() {
        #expect(AudioInputs.title("AU05") == "VibeKey (AU05)")
        #expect(AudioInputs.title("MacBook Pro Microphone") == "MacBook Pro Microphone")
    }

    @Test func currentInputIsListed() {
        if let current = AudioInputs.current() {
            #expect(AudioInputs.all().contains { $0.id == current })
        }
    }
}
