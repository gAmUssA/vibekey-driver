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
        #expect(engine.reset() == [])
    }

    @Test func resetReleasesAHeldKeyOnceAndAcceptsTheNextPress() throws {
        var engine = Engine(config: try Config(json: Self.talk))
        _ = engine.handle(report: Captured.check, at: 0)
        #expect(engine.reset().map(\.phase) == [.up])
        #expect(engine.reset() == [])
        #expect(engine.handle(report: Captured.idle, at: 1) == [])
        #expect(engine.handle(report: Captured.check, at: 2).map(\.phase) == [.down])
    }

    @Test func resetDropsAPendingGesture() throws {
        var engine = Engine(config: try Config(json: Self.config(#"{"tap": {"shell": "a"}, "hold": {"shell": "b"}}"#)))
        _ = engine.handle(report: Captured.check, at: 0)
        #expect(engine.deadline != nil)
        #expect(engine.reset() == [])
        #expect(engine.deadline == nil)
    }

    @Test func ordinaryActionsHaveNoReleaseFiring() throws {
        var engine = Engine(config: try Config(json: Self.config(#"{"tap": {"keystroke": "up"}}"#)))
        #expect(engine.handle(report: Captured.check, at: 0).count == 1)
        #expect(engine.handle(report: Captured.idle, at: 1) == [])
    }

    @Test(arguments: [
        #"{"hold": {"holdKeystroke": "fn"}}"#,
        #"{"tap": {"holdKeystroke": "fn"}, "doubleTap": {"shell": "x"}}"#,
    ])
    func configRejectsHoldKeystrokeSharingAControl(actions: String) {
        #expect(throws: ConfigError.holdKeystrokeNotAlone(control: "approve")) {
            try Config(json: Self.config(actions))
        }
    }

    @Test func editorReplacesOtherGesturesAndRoundTrips() throws {
        let before = Self.config(#"{"tap": {"shell": "a"}, "hold": {"shell": "b"}}"#)
        let action = Action.holdKeystroke(try Keystroke(parse: "fn+space"))
        guard case let .updated(data) = try ConfigEditor.setAction(json: before, control: "approve", gesture: .tap, action: action)
        else { return #expect(Bool(false), "expected an edit") }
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
}
