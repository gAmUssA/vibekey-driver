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
