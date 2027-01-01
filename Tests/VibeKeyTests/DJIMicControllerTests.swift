import CoreGraphics
import Foundation
import Testing
@testable import VibeKey
@testable import VibeKeyCore

@MainActor
struct DJIMicControllerTests {
    final class Input: DJIMicInput {
        var connectionID: String?
        private(set) var stopped = false
        private var callback: ((DJIMicEvent) -> Void)?

        func start(_ receive: @escaping (DJIMicEvent) -> Void) { callback = receive }
        func stop() { stopped = true }
        func progress(_ text: String) { callback?(.progress(text)) }
        func ready() { callback?(.ready) }
        func pause() { callback?(.paused("Waiting for audio", settings: .sound)) }
        func disconnect() { callback?(.failed("Disconnected")) }
        func fail(_ pane: SystemSettingsPane?) { callback?(.failed("No button reports", settings: pane)) }
        func tap(_ time: TimeInterval, began: TimeInterval? = nil) {
            callback?(.tap(DJITap(began: began ?? time, ended: time)))
        }
    }

    @MainActor
    final class Rig {
        let name = "VibeKeyTests." + UUID().uuidString
        let defaults: UserDefaults
        let input = Input()
        var now = 1.0
        var trusted = true
        var canSend = true
        var foreground: Int32? = 42
        var visible = true
        var posted: [Keystroke] = []
        lazy var mic = DJIMicController(
            defaults: defaults,
            clock: { [unowned self] in now },
            canPost: { [unowned self] in trusted },
            foreground: { [unowned self] in foreground },
            selectorVisible: { [unowned self] in visible },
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

        func tap(at time: TimeInterval) {
            now = time
            input.tap(time)
        }

        func finish(at time: TimeInterval) {
            now = time
            mic.finishTaps()
        }

        func testSelector() {
            mic.editProfiles { $0.setMode(.timedSelector) }
            practice()
            finish(at: 2.6)
            tap(at: 2.9)
            mic.enable()
        }

        func testMultiTapProfile() {
            mic.editProfiles { $0.select("Dictate & Edit") }
            practice()
            finish(at: 2.85)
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
        let pair = try #require(ActionRunner.keyboardEvents(for: key))
        let events = [pair.down, pair.up]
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

    @Test func losingPostAccessOrFailingToPostStopsListening() throws {
        for trusted in [true, false] {
            let rig = try Rig()
            rig.trusted = false
            rig.practice()
            rig.mic.enable()
            #expect(!rig.mic.enabled)
            #expect(rig.mic.message?.contains(ShortcutAccess.paneName) == true)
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

extension DJIMicControllerTests {
    @Test func eachMicRemembersItsKeysAndSelectedProfileAcrossLaunches() throws {
        let rig = try Rig()
        rig.defaults.set("f15", forKey: "djiShortcut")
        #expect(rig.mic.shortcut == "f15")
        rig.mic.editProfiles { $0.duplicate(as: "Notes") }
        rig.mic.setShortcut("f16")
        rig.mic.setShortcut("cmd+z", for: .double)
        rig.mic.setShortcut("cmd+shift+z", for: .triple)
        rig.mic.select(.mic2Bluetooth)
        #expect(rig.mic.shortcut == "f15")
        #expect(!rig.mic.profile.hasMultipleTaps)
        rig.mic.setShortcut("f17")
        let relaunched = DJIMicController(defaults: rig.defaults)
        #expect(relaunched.shortcut == "f17")
        relaunched.select(.miniUSB)
        #expect(relaunched.profile.name == "Notes")
        #expect(relaunched.shortcut == "f16")
        #expect(relaunched.profile[.double] == "cmd+z")
        #expect(relaunched.profile[.triple] == "shift+cmd+z")
        relaunched.select(.mic3USB)
        #expect(relaunched.shortcut == "f15")
        #expect(!relaunched.listening)
    }

    @Test func groupedTapsSendExactlyOneShortcutAndTestsNeverPost() throws {
        let rig = try Rig()
        rig.testMultiTapProfile()
        #expect(rig.mic.lastGesture == .single)
        rig.tap(at: 3)
        rig.tap(at: 3.5)
        rig.mic.enable()
        #expect(!rig.mic.enabled)
        rig.finish(at: 4.35)
        #expect(rig.mic.lastGesture == .double)
        #expect(rig.mic.testCount == 3)
        #expect(rig.posted.isEmpty)
        rig.mic.enable()
        rig.tap(at: 5)
        #expect(rig.posted.isEmpty)
        rig.finish(at: 5.85)
        rig.tap(at: 6)
        rig.tap(at: 6.5)
        rig.finish(at: 7.35)
        rig.tap(at: 8)
        rig.tap(at: 8.5)
        rig.tap(at: 9)
        rig.finish(at: 10)
        let expected = try ["ctrl+option+space", "cmd+z", "shift+cmd+z"].map { try Keystroke(parse: $0) }
        #expect(rig.posted == expected)
        #expect(rig.mic.sentCount == 3)
    }

    @Test func pendingTapsCannotSurviveDisconnectProfileChangeOrLossOfAccess() throws {
        for reason in ["disconnect", "edit", "switch", "trust", "stop", "late"] {
            let rig = try Rig()
            rig.testMultiTapProfile()
            rig.mic.enable()
            rig.tap(at: 4)
            switch reason {
            case "disconnect": rig.input.disconnect()
            case "edit": rig.mic.setShortcut("f19", for: .double)
            case "switch": rig.mic.editProfiles { $0.select("Dictation") }
            case "trust": rig.trusted = false
            case "stop": rig.mic.stop()
            default: break
            }
            rig.finish(at: reason == "late" ? 6 : 4.85)
            #expect(rig.posted.isEmpty)
            if reason != "late" { #expect(!rig.mic.listening) }
        }
    }

    @Test func unassignedGestureCannotEnableOrFallThroughToTheSingleKey() throws {
        let rig = try Rig()
        rig.mic.setShortcut("f19", for: .triple)
        rig.practice()
        rig.tap(at: 2.5)
        rig.finish(at: 3.35)
        #expect(rig.mic.lastGesture == .double)
        #expect(!rig.mic.canEnable)
        rig.tap(at: 4)
        rig.finish(at: 4.85)
        rig.mic.enable()
        #expect(rig.mic.enabled)
        rig.tap(at: 5.5)
        rig.tap(at: 6)
        rig.finish(at: 6.85)
        #expect(rig.posted.isEmpty)
        rig.mic.setShortcut("", for: .triple)
        #expect(!rig.mic.profile.hasMultipleTaps)
        #expect(!rig.mic.listening)
    }
}
