import Foundation
import Testing
@testable import VibeKeyCore

struct HoldKeystrokeTests {
    static func config(_ actions: String) -> Data {
        Data(#"{"schema_version": 1, "controls": [{"name": "approve", "usage": "0x28", "actions": \#(actions)}]}"#.utf8)
    }

    static let talk = config(#"{"tap": {"holdKeystroke": "fn"}}"#)

    @Test func keyFollowsTheControlDownAndUp() throws {
        var engine = Engine(config: try Config(json: Self.talk))
        let action = Action.holdKeystroke(try Keystroke(parse: "fn"))
        #expect(engine.handle(report: Captured.check, at: 0)
            == [Firing(control: "approve", gesture: .tap, action: action, phase: .down)])
        #expect(engine.deadline == nil)
        #expect(engine.handle(report: Captured.idle, at: 5)
            == [Firing(control: "approve", gesture: .tap, action: action, phase: .up)])
        #expect(engine.cancel() == [])
    }

    @Test func cancelReleasesAHeldKeyOnceAndAcceptsTheNextPress() throws {
        var engine = Engine(config: try Config(json: Self.talk))
        _ = engine.handle(report: Captured.check, at: 0)
        #expect(engine.cancel().map(\.phase) == [.up])
        #expect(engine.cancel() == [])
        #expect(engine.handle(report: Captured.idle, at: 1) == [])
        #expect(engine.handle(report: Captured.check, at: 2).map(\.phase) == [.down])
    }

    @Test func cancelDropsAPendingGesture() throws {
        var engine = Engine(config: try Config(json: Self.config(#"{"tap": {"shell": "a"}, "hold": {"shell": "b"}}"#)))
        _ = engine.handle(report: Captured.check, at: 0)
        #expect(engine.deadline != nil)
        #expect(engine.cancel() == [])
        #expect(engine.deadline == nil)
    }

    @Test func ordinaryActionsHaveNoReleaseFiring() throws {
        var engine = Engine(config: try Config(json: Self.config(#"{"tap": {"keystroke": "up"}}"#)))
        #expect(engine.handle(report: Captured.check, at: 0).count == 1)
        #expect(engine.handle(report: Captured.idle, at: 1) == [])
    }

    @Test(arguments: [
        #"{"hold": {"holdKeystroke": "fn"}}"#,
        #"{"tap": {"holdKeystroke": "fn"}, "doubleTap": {"shell": "x"}}"#
    ])
    func configRejectsHoldKeystrokeSharingAControl(actions: String) {
        #expect(throws: ConfigError.holdKeystrokeNotAlone(control: "approve")) {
            try Config(json: Self.config(actions))
        }
    }

    @Test func editorReplacesOtherGesturesAndRoundTrips() throws {
        let before = Self.config(#"{"tap": {"shell": "a"}, "hold": {"shell": "b"}}"#)
        let action = Action.holdKeystroke(try Keystroke(parse: "fn+space"))
        let edit = try ConfigEditor.setAction(json: before, control: "approve", gesture: .tap, action: action)
        guard case let .updated(data) = edit else { return #expect(Bool(false), "expected an edit") }
        #expect(try Config(json: data).controls[0].actions == [.tap: action])
        #expect(ActionSummary.text(action) == "Hold fn Space")
    }

    @Test func fnParsesAloneAndInChords() throws {
        #expect(try Keystroke(parse: "Globe") == Keystroke(keyCode: 0x3F, modifiers: []))
        let chord = try Keystroke(parse: "fn+ctrl+f")
        #expect(chord == Keystroke(keyCode: 0x03, modifiers: [.function, .control]))
        #expect(Keystroke.describe(keyCode: chord.keyCode, modifiers: chord.modifiers) == "fn+ctrl+f")
        #expect(KeyLabel.symbols("fn") == "fn")
    }

    @Test func fnIsRejectedWhereThePadWouldHaveToSendIt() {
        #expect(throws: ConfigError.unknownKey("fn")) { try DeviceBinding(parse: "fn") }
        #expect(throws: ConfigError.unknownModifier("fn")) { try ModifierSet(names: ["fn"]) }
    }

    /// Mic chord held as Fn, plus a control matching what is left of the chord once Ctrl is let go.
    static let chordConfig = Data(#"""
    {"schema_version": 1, "controls": [
      {"name": "mic", "usage": "0x2c", "modifiers": ["ctrl", "option"], "actions": {"tap": {"holdKeystroke": "fn"}}},
      {"name": "other", "usage": "0x2c", "modifiers": ["option"], "actions": {"tap": {"agent": "approve"}}}
    ]}
    """#.utf8)

    enum Interruption: CaseIterable { case pause, reload, sleep }

    @Test(arguments: Interruption.allCases)
    func interruptedChordNeverFiresAgain(_ interruption: Interruption) throws {
        let config = try Config(json: Self.chordConfig)
        var engine = Engine(config: config)
        let started = Captured.mic.prefix(3).flatMap { engine.handle(report: $0, at: 0) }
        #expect(started.map(\.phase) == [.down])
        let releases = switch interruption {
        case .pause: engine.setPaused(true) + engine.setPaused(false)
        case .reload: engine.reload(config)
        case .sleep: engine.cancel()
        }
        #expect(releases.map(\.phase) == [.up])
        #expect(Captured.mic.dropFirst(3).flatMap { engine.handle(report: $0, at: 1) } == [])
        let next = Captured.mic.flatMap { engine.handle(report: $0, at: 2) }
        #expect(next.map(\.phase) == [.down, .up])
        #expect(next.allSatisfy { $0.control == "mic" })
    }

    @Test func pressBegunWhilePausedDoesNothingAfterResume() throws {
        var engine = Engine(config: try Config(json: Self.chordConfig))
        _ = engine.setPaused(true)
        #expect(Captured.mic.prefix(3).flatMap { engine.handle(report: $0, at: 0) } == [])
        _ = engine.setPaused(false)
        #expect(Captured.mic.dropFirst(3).flatMap { engine.handle(report: $0, at: 1) } == [])
    }

    @Test func unplugStartsFresh() throws {
        var engine = Engine(config: try Config(json: Self.talk))
        _ = engine.handle(report: Captured.check, at: 0)
        #expect(engine.disconnect().map(\.phase) == [.up])
        #expect(engine.handle(report: Captured.check, at: 1).map(\.phase) == [.down])
    }

    @Test func djiShortcutsStillRefuseFn() {
        for text in ["fn", "ctrl+fn", "fn+cmd+a", "fn+f5"] { #expect(DJIMicProfile.shortcut(text) == nil) }
        #expect(DJIMicProfile.shortcut("shift+f20") == "shift+f20")
        #expect(DJIMicProfile.shortcut("ctrl+option+space") == "ctrl+option+space")
    }
}
