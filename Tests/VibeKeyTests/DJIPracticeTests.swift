import CoreGraphics
import Foundation
import Testing
@testable import VibeKey
@testable import VibeKeyCore

extension DJIMicControllerTests {
    @Test func clickingThePictureNeverVerifiesAReceiverOrPostsKeys() throws {
        let rig = try Rig()
        let mic = rig.mic
        mic.previewTap()
        #expect(mic.lastGesture == .single)
        #expect(mic.showingPreview)
        #expect(!mic.listening)
        mic.start(rig.input)
        rig.input.ready()
        mic.previewTap()
        #expect(!mic.canEnable)
        #expect(mic.testCount == 0)
        mic.enable()
        #expect(!mic.enabled)
        rig.tap(at: 2)
        #expect(!mic.showingPreview)
        mic.enable()
        #expect(mic.enabled)
        mic.previewTap()
        #expect(rig.posted.isEmpty)
        mic.pauseForPractice()
        #expect(!mic.enabled)
        #expect(mic.canEnable)
        rig.tap(at: 4)
        #expect(rig.posted.isEmpty)
    }

    @Test func previewAndPhysicalGesturesCannotCompleteOneAnother() throws {
        let rig = try Rig()
        rig.mic.editProfiles { $0.select("Dictate & Edit") }
        rig.mic.start(rig.input)
        rig.input.ready()
        rig.mic.previewTap()
        rig.tap(at: 1.5)
        rig.mic.previewTap()
        rig.finish(at: 2.35)
        #expect(rig.mic.lastGesture == .single)
        #expect(rig.mic.testCount == 1)
        #expect(rig.posted.isEmpty)
        rig.mic.stop()
        rig.mic.previewTap()
        rig.now = 2.85
        rig.mic.previewTap()
        rig.finish(at: 3.7)
        #expect(rig.mic.lastGesture == .double)
        #expect(!rig.mic.canEnable)
    }

    @Test func timedPracticeRequiresVisibleConfirmationAndCancelsOnTimeout() throws {
        let rig = try Rig()
        let mic = rig.mic
        mic.editProfiles { $0.setMode(.timedSelector) }
        mic.previewTap()
        #expect(mic.gesture.phase == .preparing)
        rig.finish(at: 1.75)
        #expect(mic.gesture.phase == .highlight(.single))
        mic.previewTap()
        #expect(mic.lastGesture == .single)
        #expect(mic.gesture.expectsStop)
        rig.now = 2.5
        mic.previewTap()
        #expect(!mic.gesture.expectsStop)
        #expect(mic.gesture.phase == nil)
        mic.previewTap()
        rig.finish(at: 6)
        #expect(mic.gesture.cancelled)
        #expect(mic.lastGesture == nil)
        #expect(!mic.canEnable)
        #expect(rig.posted.isEmpty)
    }

    @Test func liveSelectorShowsAllBeatsAndOnlySendsTheConfirmedAction() throws {
        let rig = try Rig()
        var phases: [DJISelector.Phase?] = []
        rig.mic.showSelector = { _, phase in phases.append(phase) }
        rig.testSelector()
        #expect(rig.mic.enabled)
        #expect(phases.isEmpty)
        rig.tap(at: 4)
        rig.finish(at: 4.6)
        rig.finish(at: 5.5)
        #expect(rig.posted.isEmpty)
        rig.tap(at: 5.7)
        #expect(phases == [.preparing, .highlight(.single), .highlight(.send), nil])
        #expect(rig.posted == [try Keystroke(parse: "return")])
        rig.tap(at: 7)
        rig.finish(at: 9.4)
        rig.tap(at: 9.6)
        #expect(rig.posted.last == (try Keystroke(parse: "cmd+z")))
        rig.tap(at: 11)
        rig.finish(at: 11.6)
        rig.tap(at: 11.8)
        #expect(rig.mic.gesture.expectsStop)
        rig.tap(at: 13)
        #expect(!rig.mic.gesture.expectsStop)
        #expect(rig.posted.suffix(2) == Array(repeating: try Keystroke(parse: rig.mic.shortcut), count: 2)[...])
        #expect(rig.mic.sentCount == 4)
    }

    @Test func noTimedActionSurvivesFocusChangeStaleDisplayOrInterruption() throws {
        for reason in ["focus", "unknown", "late", "pause", "disconnect", "stop", "trust"] {
            let rig = try Rig()
            rig.testSelector()
            rig.tap(at: 4)
            rig.finish(at: 4.6)
            switch reason {
            case "focus": rig.foreground = 7
            case "unknown": rig.foreground = nil
            case "pause": rig.mic.pauseForPractice()
            case "disconnect": rig.input.disconnect()
            case "stop": rig.mic.stop()
            case "trust": rig.trusted = false
            default: break
            }
            if reason != "late" { rig.finish(at: 5.55) }
            rig.tap(at: 5.7)
            #expect(rig.posted.isEmpty)
        }
    }

    @Test func anExpiredSelectionAndStaleInputNeverSendKeys() throws {
        let rig = try Rig()
        rig.testSelector()
        rig.tap(at: 4)
        rig.finish(at: 4.6)
        rig.now = 5.52
        rig.input.tap(5.1)
        rig.finish(at: 7.2)
        #expect(rig.mic.gesture.cancelled)
        #expect(rig.posted.isEmpty)
    }

    @Test func onlyTheSameEnabledDeviceCanReuseItsTestAndItStillNeedsExplicitEnable() throws {
        let rig = try Rig()
        rig.input.connectionID = "first"
        rig.practice()
        rig.mic.enable()
        rig.input.disconnect()
        let next = Input()
        next.connectionID = "first"
        rig.mic.start(next)
        next.ready()
        #expect(rig.mic.canEnable)
        #expect(!rig.mic.enabled)
        #expect(rig.mic.testCount == 0)
        rig.mic.enable()
        #expect(rig.mic.enabled)
        next.disconnect()
        next.connectionID = "second"
        rig.mic.start(next)
        next.ready()
        rig.mic.enable()
        #expect(!rig.mic.enabled)
        rig.mic.setShortcut("f19")
        rig.mic.start(rig.input)
        rig.input.ready()
        #expect(!rig.mic.canEnable)
        #expect(rig.posted.isEmpty)
    }
}

extension DJIMicControllerTests {
    @Test func aPressSpanningTwoHighlightsCannotConfirmSend() throws {
        let rig = try Rig()
        rig.testSelector()
        rig.tap(at: 4)
        rig.finish(at: 4.6)
        rig.finish(at: 5.45)
        #expect(rig.mic.gesture.phase == .highlight(.send))
        rig.now = 5.55
        rig.input.tap(rig.now, began: 5.25)
        #expect(rig.mic.gesture.cancelled)
        #expect(rig.posted.isEmpty)
    }

    @Test func aHiddenPanelOrSwitchingAwayAndBackCancelsSelection() throws {
        for hidePanel in [true, false] {
            let rig = try Rig()
            rig.testSelector()
            rig.tap(at: 4)
            rig.finish(at: 5.5)
            if hidePanel {
                rig.visible = false
            } else {
                rig.foreground = 5
                rig.mic.focusChanged()
                rig.foreground = 42
            }
            rig.tap(at: 5.7)
            #expect(rig.posted.isEmpty)
        }
    }

    @Test func aCosmeticChangeKeepsTheTestWhileATimingChangeRequiresAnotherPress() throws {
        let rig = try Rig()
        rig.testSelector()
        rig.mic.pauseForPractice()
        rig.mic.editProfiles { $0.configureSelector { $0.tint = .orange } }
        #expect(rig.mic.canEnable)
        rig.mic.editProfiles { $0.rename(to: "Hands free") }
        #expect(rig.mic.canEnable)
        rig.mic.editProfiles { $0.configureSelector { $0.pace = .quick } }
        #expect(!rig.mic.canEnable)
        #expect(rig.mic.ready)
    }

    @Test func migratingOneMicrophoneLeavesOtherCustomProfilesIntact() throws {
        let rig = try Rig()
        let original: [String: Any] = [
            "schema_version": 1, "selected": 0,
            "items": [["name": "Writer", "single": "f14", "double": "f15", "triple": ""]]
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: original, format: .binary, options: 0)
        rig.defaults.set(data, forKey: "djiProfiles.v1.mic2Bluetooth")
        rig.mic.setShortcut("cmd+d")
        rig.mic.select(.mic2Bluetooth)
        #expect(rig.mic.profile.name == "Writer")
        #expect(rig.mic.profile.mode == .multiTap)
        #expect(rig.mic.profile[.double] == "f15")
        rig.mic.editProfiles { $0.setMode(.timedSelector) }
        rig.mic.setShortcut("cmd+return", for: .send)
        let next = DJIMicController(defaults: rig.defaults)
        #expect(next.profile.mode == .timedSelector)
        #expect(next.profile[.send] == "cmd+return")
        #expect(next.shortcut == "f14")
        #expect(!next.canEnable)
        #expect(rig.defaults.data(forKey: "djiProfiles.v1.mic2Bluetooth") == data)
    }

    @Test func invalidOrMissingBatteryValuesStayHidden() {
        #expect(DJIMicStatus.percent(nil) == nil)
        #expect(DJIMicStatus.percent(-1) == nil)
        #expect(DJIMicStatus.percent(101) == nil)
        #expect(DJIMicStatus.percent(0) == 0)
        #expect(DJIMicStatus.percent(NSNumber(value: 65)) == 65)
    }
}

extension DJIMicControllerTests {
    @Test func aModeChangeStopsAPendingPreviewAndCannotReuseAPhysicalTap() throws {
        let rig = try Rig()
        rig.practice()
        #expect(rig.mic.canEnable)
        rig.mic.editProfiles { $0.setMode(.timedSelector) }
        rig.mic.previewTap()
        #expect(rig.mic.gesture.phase == .preparing)
        rig.mic.editProfiles { $0.setMode(.dictationOnly) }
        #expect(!rig.mic.gesture.pending)
        #expect(!rig.mic.canEnable)
        #expect(rig.mic.ready)
        rig.mic.previewTap()
        #expect(rig.mic.gesture.expectsStop)
        rig.mic.previewTap()
        #expect(!rig.mic.gesture.expectsStop)
        #expect(rig.posted.isEmpty)
    }

    @Test func aConfirmedTimedSelectionUsesTheNewOrderAndKey() throws {
        let rig = try Rig()
        rig.mic.editProfiles {
            $0.setMode(.timedSelector)
            $0.configureSelector {
                $0.order = .sendUndoDictate
                $0.pace = .relaxed
            }
            $0.set("cmd+return", for: .send)
        }
        rig.practice()
        rig.finish(at: 2.8)
        #expect(rig.mic.gesture.phase == .highlight(.send))
        #expect(rig.mic.gesture.beatEnd == 2 + DJISelector.leadIn + DJISelectorPace.relaxed.seconds)
        rig.tap(at: 3.0)
        rig.mic.enable()
        rig.tap(at: 4)
        rig.finish(at: 4.9)
        rig.tap(at: 5.55)
        #expect(rig.posted == [try Keystroke(parse: "cmd+return")])
        #expect(rig.mic.gesture.beatEnd == nil)
    }

    @Test func onlyAnEnabledConnectionCanBeRemembered() throws {
        let rig = try Rig()
        rig.input.connectionID = "receiver"
        rig.practice()
        rig.mic.stop()
        rig.mic.start(rig.input)
        rig.input.ready()
        #expect(!rig.mic.canEnable)
        rig.tap(at: 3)
        rig.mic.enable()
        rig.mic.stop()
        let next = DJIMicController(defaults: rig.defaults)
        next.start(rig.input)
        rig.input.ready()
        #expect(!next.canEnable)
        #expect(!next.enabled)
    }
}
