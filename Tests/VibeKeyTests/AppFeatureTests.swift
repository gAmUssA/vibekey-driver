import AppKit
import Testing
@testable import VibeKey
@testable import VibeKeyCore

struct AppFeatureTests {
    @Test func fnAloneIsAFlagChangePair() throws {
        let events = try #require(ActionRunner.keyboardEvents(for: try Keystroke(parse: "fn")))
        #expect(events.map(\.type) == [.flagsChanged, .flagsChanged])
        #expect(events.map { $0.getIntegerValueField(.keyboardEventKeycode) } == [0x3F, 0x3F])
        #expect(events.map { $0.flags.contains(.maskSecondaryFn) } == [true, false])
    }

    @Test func fnChordCarriesTheFnFlagOnBothEdges() throws {
        let events = try #require(ActionRunner.keyboardEvents(for: try Keystroke(parse: "fn+cmd+a")))
        #expect(events.map(\.type) == [.keyDown, .keyUp])
        for event in events { #expect(event.flags.isSuperset(of: [.maskSecondaryFn, .maskCommand])) }
    }

    @Test func recorderTakesFnOnlyWhenPressedAlone() {
        var fn = FnTracker()
        #expect(fn.flagsChanged(keyCode: 0x3F, fnFlag: true) == false)
        #expect(fn.flagsChanged(keyCode: 0x3F, fnFlag: false) == true)

        #expect(fn.flagsChanged(keyCode: 0x3F, fnFlag: true) == false)
        #expect(fn.keyDown(0x00) == true)
        #expect(fn.flagsChanged(keyCode: 0x3F, fnFlag: false) == false)

        #expect(fn.flagsChanged(keyCode: 0x3F, fnFlag: true) == false)
        #expect(fn.flagsChanged(keyCode: 0x3B, fnFlag: true) == false)
        #expect(fn.flagsChanged(keyCode: 0x3F, fnFlag: false) == false)
    }

    @Test func recorderIgnoresTheFnFlagOnArrowsAndTranslatedKeys() {
        var fn = FnTracker()
        #expect(fn.keyDown(0x7E) == false)
        _ = fn.flagsChanged(keyCode: 0x3F, fnFlag: true)
        #expect(fn.keyDown(0x73) == false)
        #expect(fn.keyDown(0x60) == false)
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
