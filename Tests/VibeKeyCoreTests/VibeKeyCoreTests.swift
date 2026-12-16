import Foundation
import Testing
@testable import VibeKeyCore

/// Reports captured from the device on 2026-12-15 (see PROTOCOL.md).
enum Captured {
    static let idle: [UInt8] = [0x03, 0, 0, 0, 0, 0, 0, 0, 0]
    static let dialLeft: [UInt8] = [0x03, 0, 0, 0x46, 0, 0, 0, 0, 0]
    static let dialRight: [UInt8] = [0x03, 0, 0, 0x47, 0, 0, 0, 0, 0]
    static let dialClick: [UInt8] = [0x03, 0, 0, 0x48, 0, 0, 0, 0, 0]
    static let check: [UInt8] = [0x03, 0, 0, 0x28, 0, 0, 0, 0, 0]
    /// Mic button: Ctrl, then Ctrl+Option, then Space; released in the reverse order.
    static let mic: [[UInt8]] = [
        [0x03, 0x01, 0, 0, 0, 0, 0, 0, 0],
        [0x03, 0x05, 0, 0, 0, 0, 0, 0, 0],
        [0x03, 0x05, 0, 0x2C, 0, 0, 0, 0, 0],
        [0x03, 0x04, 0, 0x2C, 0, 0, 0, 0, 0],
        [0x03, 0x00, 0, 0x2C, 0, 0, 0, 0, 0],
        [0x03, 0x00, 0, 0, 0, 0, 0, 0, 0],
    ]
}

struct ReportTests {
    @Test func parsesKeyboardReport() {
        let report = KeyboardReport(bytes: Captured.mic[2])
        #expect(report?.modifiers == [.control, .option])
        #expect(report?.keys == [0x2C])
    }

    @Test func rejectsOtherReportIDsAndShortReports() {
        #expect(KeyboardReport(bytes: [0x01, 0, 0, 0, 0, 0, 0, 0, 0]) == nil)
        #expect(KeyboardReport(bytes: [0x03, 0, 0]) == nil)
    }

    @Test func micChordDecodesToOneDownAndOneUp() {
        var decoder = ReportDecoder()
        let events = Captured.mic.flatMap { decoder.decode(KeyboardReport(bytes: $0)!) }
        #expect(events == [
            KeyEvent(usage: 0x2C, modifiers: [.control, .option], phase: .down),
            KeyEvent(usage: 0x2C, modifiers: [.control, .option], phase: .up),
        ])
    }
}

struct GestureTests {
    let timing = GestureTiming(holdThreshold: 0.4, doubleTapWindow: 0.3)

    @Test func tapOnlyFiresOnPress() {
        var recognizer = GestureRecognizer(enabled: [.tap], timing: timing)
        #expect(recognizer.press(at: 0) == [.tap])
        #expect(recognizer.release(at: 0.005) == [])
        #expect(recognizer.deadline == nil)
    }

    @Test func singleTapWaitsOutDoubleTapWindow() {
        var recognizer = GestureRecognizer(enabled: [.tap, .doubleTap], timing: timing)
        #expect(recognizer.press(at: 0) == [])
        #expect(recognizer.release(at: 0.1) == [])
        #expect(recognizer.tick(at: 0.3) == [])
        #expect(recognizer.tick(at: 0.41) == [.tap])
    }

    @Test func doubleTap() {
        var recognizer = GestureRecognizer(enabled: [.tap, .doubleTap], timing: timing)
        _ = recognizer.press(at: 0)
        _ = recognizer.release(at: 0.1)
        #expect(recognizer.press(at: 0.25) == [])
        #expect(recognizer.release(at: 0.3) == [.doubleTap])
        #expect(recognizer.tick(at: 2) == [])
    }

    @Test func holdFiresWhileStillPressed() {
        var recognizer = GestureRecognizer(enabled: [.tap, .hold], timing: timing)
        _ = recognizer.press(at: 0)
        #expect(recognizer.deadline == 0.4)
        #expect(recognizer.tick(at: 0.4) == [.hold])
        #expect(recognizer.release(at: 1.0) == [])
    }

    @Test func shortPressWithHoldEnabledIsTap() {
        var recognizer = GestureRecognizer(enabled: [.tap, .hold], timing: timing)
        _ = recognizer.press(at: 0)
        #expect(recognizer.release(at: 0.13) == [.tap])
    }
}

struct ConfigTests {
    @Test func decodesHexUsageModifiersAndActions() throws {
        let json = """
        {"schema_version": 1, "hold_ms": 500, "controls": [
          {"name": "mic", "usage": "0x2c", "modifiers": ["ctrl", "option"],
           "actions": {"hold": {"shell": "echo hi"}, "tap": {"keystroke": "cmd+shift+a"}}}
        ]}
        """
        let config = try Config(json: Data(json.utf8))
        #expect(config.timing.holdThreshold == 0.5)
        let mic = try #require(config.controls.first)
        #expect(mic.usage == 0x2C)
        #expect(mic.modifiers == [.control, .option])
        #expect(mic.actions[.hold] == .shell("echo hi"))
        #expect(mic.actions[.tap] == .keystroke(Keystroke(keyCode: 0x00, modifiers: [.command, .shift])))
    }

    @Test func rejectsUnknownSchemaVersion() {
        #expect(throws: ConfigError.unsupportedSchema(2)) {
            try Config(json: Data(#"{"schema_version": 2, "controls": []}"#.utf8))
        }
    }

    @Test func rejectsUnknownKeyName() {
        #expect(throws: ConfigError.unknownKey("ctrl+bogus")) { try Keystroke(parse: "ctrl+bogus") }
    }

    @Test func parsesFunctionAndArrowKeys() throws {
        #expect(try Keystroke(parse: "f13").keyCode == 0x69)
        #expect(try Keystroke(parse: "up").keyCode == 0x7E)
        #expect(try Keystroke(parse: "ctrl+option+space") == Keystroke(keyCode: 0x31, modifiers: [.control, .option]))
    }
}

struct EngineTests {
    let config = try! Config(json: Data("""
    {"schema_version": 1, "controls": [
      {"name": "dial-left", "usage": "0x46", "actions": {"tap": {"keystroke": "up"}}},
      {"name": "dial-click", "usage": "0x48", "actions": {"tap": {"shell": "next"}, "hold": {"shell": "prev"}}},
      {"name": "mic", "usage": "0x2c", "modifiers": ["ctrl", "option"], "actions": {"hold": {"shell": "pick"}}}
    ]}
    """.utf8))

    @Test func dialDetentsFireImmediately() {
        var engine = Engine(config: config)
        #expect(engine.handle(report: Captured.dialLeft, at: 0).map(\.control) == ["dial-left"])
        #expect(engine.handle(report: Captured.idle, at: 0.005) == [])
        #expect(engine.handle(report: Captured.dialLeft, at: 0.13).count == 1)
    }

    @Test func dialClickTapVersusHold() {
        var engine = Engine(config: config)
        _ = engine.handle(report: Captured.dialClick, at: 0)
        #expect(engine.handle(report: Captured.idle, at: 0.17).map(\.action) == [.shell("next")])

        _ = engine.handle(report: Captured.dialClick, at: 1)
        #expect(engine.deadline == 1.4)
        #expect(engine.tick(at: 1.4).map(\.action) == [.shell("prev")])
        #expect(engine.handle(report: Captured.idle, at: 2) == [])
    }

    @Test func micChordMatchesOnlyWithModifiers() {
        var engine = Engine(config: config)
        for (index, report) in Captured.mic.prefix(3).enumerated() {
            _ = engine.handle(report: report, at: Double(index) * 0.01)
        }
        #expect(engine.tick(at: 0.5).map(\.action) == [.shell("pick")])
    }

    @Test func unmappedKeysProduceNothing() {
        var engine = Engine(config: config)
        #expect(engine.handle(report: Captured.check, at: 0) == [])
        #expect(engine.handle(report: Captured.dialRight, at: 0.1) == [])
    }
}

/// `rex block call program_status` replies captured from Claude Code 2.1.348 on 2026-12-15.
enum RexReplies {
    static let toolApproval = #"{"records":[{"state":"blocked","kind":"permission","app":"claude-code","effective_app":"claude-code","msg":"approve Bash: touch vibekey-probe.txt","updated_at":"2026-12-15T23:50:45.69023-05:00","owner":{"pid":79742,"name":"2.1.348"}}]}"#
    static let trustFolder = #"{"records":[{"state":"blocked","kind":"permission","app":"claude-code","effective_app":"claude-code","msg":"trust this folder","updated_at":"2026-12-15T23:49:30.795465-05:00","owner":{"pid":79742,"name":"2.1.348"}}]}"#
    static let working = #"{"records":[{"state":"working","app":"claude-code","effective_app":"claude-code","msg":"Running rex block inspect","updated_at":"2026-12-15T23:49:12.870646-05:00","owner":{"pid":75926,"name":"2.1.348"}}]}"#
    static let idle = #"{"records":[{"state":"idle","app":"claude-code","effective_app":"claude-code","updated_at":"2026-12-15T23:50:57.490215-05:00","owner":{"pid":79742,"name":"2.1.348"}}]}"#
    static let none = #"{"records":[]}"#

    static func status(_ block: String, _ reply: String) -> [AgentStatus] {
        try! AgentStatusParser.parse(blockID: block, json: Data(reply.utf8))
    }
}

struct AgentTests {
    @Test func parsesBlockedToolApproval() throws {
        let status = try #require(RexReplies.status("block:a", RexReplies.toolApproval).first)
        #expect(status.isWaiting)
        #expect(status.isToolApproval)
        #expect(status.message == "approve Bash: touch vibekey-probe.txt")
        #expect(status.updatedAt != nil)
    }

    @Test func trustPromptIsWaitingButNotAToolApproval() throws {
        let status = try #require(RexReplies.status("block:a", RexReplies.trustFolder).first)
        #expect(status.isWaiting)
        #expect(!status.isToolApproval)
    }

    @Test func blockWithoutRecordsHasNoStatus() {
        #expect(RexReplies.status("block:a", RexReplies.none).isEmpty)
    }

    @Test func noWaitingAgentMeansNoStep() {
        let statuses = RexReplies.status("block:a", RexReplies.working) + RexReplies.status("block:b", RexReplies.idle)
        #expect(AgentPicker.step(for: .approve, statuses: statuses) == nil)
    }

    @Test func approveSendsOneToToolApproval() {
        let statuses = RexReplies.status("block:a", RexReplies.toolApproval)
        #expect(AgentPicker.step(for: .approve, statuses: statuses) == .sendKeys(blockID: "block:a", keys: ["1"]))
        #expect(AgentPicker.step(for: .deny, statuses: statuses) == .sendKeys(blockID: "block:a", keys: ["escape"]))
    }

    @Test func approveNeverAnswersTrustPromptBlind() {
        let statuses = RexReplies.status("block:t", RexReplies.trustFolder)
        #expect(AgentPicker.step(for: .approve, statuses: statuses) == .focus(blockID: "block:t"))
        #expect(AgentPicker.step(for: .deny, statuses: statuses) == .focus(blockID: "block:t"))
    }

    @Test func longestWaitingAgentGoesFirst() {
        // trustFolder is 23:49:30, toolApproval 23:50:45 — the older one is the target.
        let statuses = RexReplies.status("block:new", RexReplies.toolApproval)
            + RexReplies.status("block:old", RexReplies.trustFolder)
        #expect(AgentPicker.waiting(statuses).map(\.blockID) == ["block:old", "block:new"])
        #expect(AgentPicker.step(for: .focus, statuses: statuses) == .focus(blockID: "block:old"))
    }

    @Test func configAcceptsAgentActionsAndRejectsUnknownOnes() throws {
        let ok = #"{"schema_version": 1, "controls": [{"name": "approve", "usage": "0x6b", "actions": {"tap": {"agent": "approve"}}}]}"#
        #expect(try Config(json: Data(ok.utf8)).controls.first?.actions[.tap] == .agent(.approve))
        let bad = #"{"schema_version": 1, "controls": [{"name": "x", "usage": 1, "actions": {"tap": {"agent": "yolo"}}}]}"#
        #expect(throws: ConfigError.unknownAgentCommand("yolo")) { try Config(json: Data(bad.utf8)) }
    }

    @Test func engineRecordsUnmappedKeyDowns() {
        var engine = Engine(config: try! Config(json: Data(#"{"schema_version": 1, "controls": []}"#.utf8)))
        _ = engine.handle(report: Captured.check, at: 0)
        _ = engine.handle(report: Captured.idle, at: 0.1)
        _ = engine.handle(report: Captured.check, at: 0.2)
        #expect(engine.lastUnmapped == KeyEvent(usage: 0x28, modifiers: [], phase: .down))
        #expect(engine.unmappedPresses == 2)
    }
}
