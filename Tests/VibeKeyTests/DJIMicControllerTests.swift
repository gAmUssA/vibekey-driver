import CoreGraphics
import Foundation
import Testing
@testable import VibeKey
@testable import VibeKeyCore

@MainActor
struct DJIMicControllerTests {
    private final class Input: DJIMicInput {
        private(set) var stopped = false
        private var callback: ((DJIMicEvent) -> Void)?

        func start(_ receive: @escaping (DJIMicEvent) -> Void) { callback = receive }
        func stop() { stopped = true }
        func progress(_ text: String) { callback?(.progress(text)) }
        func ready() { callback?(.ready) }
        func disconnect() { callback?(.failed("Disconnected")) }
        func tap(_ time: TimeInterval) { callback?(.tap(DJITap(began: time, ended: time))) }
    }

    @MainActor
    private final class Rig {
        let name = "VibeKeyTests." + UUID().uuidString
        let defaults: UserDefaults
        let input = Input()
        var now = 1.0
        var trusted = true
        var canSend = true
        var posted: [Keystroke] = []
        lazy var mic = DJIMicController(
            defaults: defaults,
            clock: { [unowned self] in now },
            trusted: { [unowned self] in trusted },
            post: { [unowned self] key in
                posted.append(key)
                return canSend
            })

        init() throws {
            defaults = try #require(UserDefaults(suiteName: name))
        }

        deinit { UserDefaults.standard.removePersistentDomain(forName: name) }

        func practice() {
            mic.start(input)
            input.ready()
            now = 2
            input.tap(now)
        }
    }

    @Test func onlyALiveTapPostsTheConfiguredShortcut() throws {
        let rig = try Rig()
        let mic = rig.mic
        #expect(!mic.listening)
        #expect(mic.shortcut == "ctrl+option+space")
        mic.setShortcut("cmd+shift+d")
        mic.start(rig.input)
        rig.input.tap(rig.now)
        mic.enable()
        #expect(!mic.enabled)
        #expect(mic.testCount == 0)
        rig.input.ready()
        rig.now = 2
        rig.input.tap(rig.now)
        #expect(mic.testCount == 1)
        #expect(rig.posted.isEmpty)
        mic.enable()
        rig.now = 3
        rig.input.tap(rig.now)
        #expect(rig.posted == [try Keystroke(parse: "cmd+shift+d")])
        #expect(mic.sentCount == 1)
        mic.stop()
        rig.now = 4
        rig.input.tap(rig.now)
        #expect(rig.input.stopped)
        #expect(rig.posted.count == 1)
    }

    @Test func defaultShortcutBuildsOneControlOptionSpacePair() throws {
        let key = try Keystroke(parse: DJIMicController.defaultShortcut)
        let events = try #require(ActionRunner.keyboardEvents(for: key))
        #expect(events.map(\.type) == [.keyDown, .keyUp])
        for event in events {
            #expect(event.getIntegerValueField(.keyboardEventKeycode) == 0x31)
            #expect(event.flags == [.maskControl, .maskAlternate])
        }
    }

    @Test func disconnectAndCallbacksFromAnOldInputCannotArmTheNextOne() throws {
        let rig = try Rig()
        rig.practice()
        rig.mic.enable()
        rig.input.disconnect()
        #expect(!rig.mic.listening)
        #expect(rig.mic.message == "Disconnected")
        let next = Input()
        rig.mic.start(next)
        next.ready()
        rig.now = 3
        rig.input.tap(rig.now)
        rig.input.disconnect()
        #expect(rig.mic.listening)
        #expect(!rig.mic.enabled)
        #expect(rig.mic.testCount == 0)
        next.tap(rig.now)
        #expect(rig.mic.testCount == 1)
        #expect(rig.posted.isEmpty)
    }

    @Test func connectionProgressNeverCountsAsAButtonTest() throws {
        let rig = try Rig()
        rig.practice()
        rig.mic.enable()
        rig.input.progress("Waiting for Mic 2 reports…")
        rig.now = 3
        rig.input.tap(rig.now)
        rig.mic.enable()
        #expect(rig.mic.listening)
        #expect(!rig.mic.enabled)
        #expect(rig.mic.testCount == 0)
        #expect(rig.mic.message == "Waiting for Mic 2 reports…")
        rig.input.ready()
        #expect(rig.mic.message == nil)
        rig.now = 4
        rig.input.tap(rig.now)
        #expect(rig.mic.testCount == 1)
        #expect(rig.posted.isEmpty)
    }

    @Test func losingAccessibilityOrFailingToPostStopsListening() throws {
        for trusted in [true, false] {
            let rig = try Rig()
            rig.trusted = false
            rig.practice()
            rig.mic.enable()
            #expect(!rig.mic.enabled)
            #expect(rig.mic.message?.contains("Accessibility") == true)
            rig.trusted = true
            rig.mic.enable()
            #expect(rig.mic.enabled)
            rig.trusted = trusted
            rig.canSend = false
            rig.now = 3
            rig.input.tap(rig.now)
            #expect(!rig.mic.listening)
            #expect(rig.input.stopped)
            #expect(rig.posted.count == (trusted ? 1 : 0))
            #expect(rig.mic.message != nil)
        }
    }

    @Test func changingSettingsStopsListeningAndOnlyTheSettingsPersist() throws {
        let rig = try Rig()
        rig.practice()
        rig.mic.enable()
        rig.mic.select(.mic2Bluetooth)
        #expect(rig.input.stopped)
        #expect(!rig.mic.enabled)
        rig.mic.setShortcut("f18")
        rig.practice()
        rig.mic.enable()
        let relaunched = DJIMicController(defaults: rig.defaults)
        #expect(relaunched.source == .mic2Bluetooth)
        #expect(relaunched.shortcut == "f18")
        #expect(!relaunched.listening)
        #expect(!relaunched.enabled)
        for invalid in ["return", "shift+a", "f", "unknown", "ctrl++d", "f18+", "cmd+f21"] {
            rig.mic.setShortcut(invalid)
            #expect(!rig.mic.listening)
            #expect(rig.mic.shortcut == "f18")
            #expect(rig.mic.message != nil)
        }
    }

    @Test func typedShortcutsUseTheSameSpellingAsRecordedKeys() throws {
        let rig = try Rig()
        rig.defaults.set("unknown", forKey: "djiSource")
        rig.defaults.set("return", forKey: "djiShortcut")
        #expect(rig.mic.source == .miniUSB)
        #expect(rig.mic.shortcut == "ctrl+option+space")
        rig.mic.setShortcut("Alt + Control + D")
        #expect(rig.mic.shortcut == "ctrl+option+d")
        #expect(rig.defaults.string(forKey: "djiShortcut") == "ctrl+option+d")
        rig.mic.setShortcut("Shift+F20")
        #expect(rig.mic.shortcut == "shift+f20")
    }
}
