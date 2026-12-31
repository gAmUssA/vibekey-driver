import Foundation
import Testing
@testable import VibeKeyCore

struct KeyNamingTests {
    @Test func namesRecordedChords() {
        #expect(Keystroke.describe(keyCode: 0x31, modifiers: [.control, .option]) == "ctrl+option+space")
        #expect(Keystroke.describe(keyCode: 0x6A, modifiers: []) == "f16")
        #expect(Keystroke.describe(keyCode: 0x24, modifiers: []) == "return")
        #expect(Keystroke.describe(keyCode: 0xFF, modifiers: []) == nil)
    }

    @Test func everyRecordableKeyCanBeWrittenToTheDevice() throws {
        // Fn has no HID keyboard usage; the recorder refuses it for device bindings.
        for (code, _) in Keystroke.canonicalNames where code != Keystroke.fnKeyCode {
            let name = try #require(Keystroke.describe(keyCode: code, modifiers: [.command, .shift]))
            _ = try DeviceBinding(parse: name)
        }
    }
}

struct ConfigEditorTests {
    let config = Data("""
    {"schema_version": 1, "controls": [
      {"name": "approve", "usage": "0x28", "actions": {"tap": {"agent": "approve"}}},
      {"name": "mic", "usage": "0x2c", "modifiers": ["ctrl", "option"], "actions": {}}
    ]}
    """.utf8)

    @Test func pointsControlAtNewUsageAndKeepsActions() throws {
        guard case let .updated(data) = try ConfigEditor.update(json: config, control: "approve", binding: DeviceBinding(modifiers: 0, usage: 0x6B))
        else { Issue.record("expected an update"); return }
        let approve = try #require(try Config(json: data).controls.first { $0.name == "approve" })
        #expect(approve.usage == 0x6B)
        #expect(approve.modifiers == [])
        #expect(approve.actions[.tap] == .agent(.approve))
    }

    @Test func writesModifiersAndDropsThemWhenCleared() throws {
        guard case let .updated(data) = try ConfigEditor.update(json: config, control: "mic", binding: DeviceBinding(modifiers: 0, usage: 0x6D))
        else { Issue.record("expected an update"); return }
        #expect(try Config(json: data).controls.first { $0.name == "mic" }?.modifiers == [])
    }

    @Test func reportsUnchangedAndAddsMissingControls() throws {
        #expect(try ConfigEditor.update(json: config, control: "mic", binding: DeviceBinding(modifiers: 0x05, usage: 0x2C)) == .unchanged)
        guard case let .updated(data) = try ConfigEditor.update(json: config, control: "dial-left", binding: DeviceBinding(modifiers: 0, usage: 0x68))
        else { Issue.record("expected the control to be added"); return }
        #expect(try Config(json: data).controls.first { $0.name == "dial-left" }?.usage == 0x68)
    }

    @Test func setsReplacesAndClearsActions() throws {
        guard case let .updated(withHold) = try ConfigEditor.setAction(json: config, control: "approve", gesture: .hold, action: .agent(.focus))
        else { Issue.record("expected an update"); return }
        let approve = try #require(try Config(json: withHold).controls.first { $0.name == "approve" })
        #expect(approve.actions[.hold] == .agent(.focus))
        #expect(approve.actions[.tap] == .agent(.approve))

        guard case let .updated(withKeys) = try ConfigEditor.setAction(json: withHold, control: "approve", gesture: .hold,
                                                                         action: .keystroke(try Keystroke(parse: "cmd+shift+a")))
        else { Issue.record("expected an update"); return }
        #expect(try Config(json: withKeys).controls.first { $0.name == "approve" }?.actions[.hold]
            == .keystroke(try Keystroke(parse: "cmd+shift+a")))

        guard case let .updated(cleared) = try ConfigEditor.setAction(json: withKeys, control: "approve", gesture: .hold, action: nil)
        else { Issue.record("expected an update"); return }
        #expect(try Config(json: cleared).controls.first { $0.name == "approve" }?.actions[.hold] == nil)
        #expect(try ConfigEditor.setAction(json: cleared, control: "approve", gesture: .tap, action: .agent(.approve)) == .unchanged)
    }
}

struct PresentationTests {
    @Test func keycapLabels() {
        #expect(KeyLabel.symbols("ctrl+option+space") == "⌃⌥ Space")
        #expect(KeyLabel.symbols("f16") == "F16")
        #expect(KeyLabel.symbols("printscreen") == "PrtSc")
    }

    @Test func bindingRoundTripsThroughText() throws {
        #expect(DeviceBinding(modifiers: 0x05, usage: 0x2C).text == "ctrl+option+space")
        #expect(DeviceBinding(modifiers: 0, usage: 0x6B).text == "f16")
        #expect(DeviceBinding(modifiers: 0, usage: 0x28).text == "return")
        #expect(DeviceBinding(modifiers: 0, usage: 0x46).text == "printscreen")
        for usage in DeviceBinding.usages.values {
            let text = try #require(DeviceBinding(modifiers: 0x0F, usage: usage).text)
            #expect(try DeviceBinding(parse: text) == DeviceBinding(modifiers: 0x0F, usage: usage))
        }
    }

    @Test func actionSummaries() throws {
        #expect(ActionSummary.text(.agent(.approve)) == "Approve the waiting agent")
        #expect(ActionSummary.text(.keystroke(try Keystroke(parse: "up"))) == "Press ↑")
        #expect(ActionSummary.text(.shell("rex focus next")) == "Run rex focus next")
    }

    @Test func controlsMapToConfigNamesAndGestures() {
        #expect(DeviceControl(configName: "approve") == .check)
        #expect(DeviceControl(configName: "nope") == nil)
        #expect(DeviceControl.dialLeft.gestures == [.tap])
        #expect(DeviceControl.mic.gestures == [.tap, .doubleTap, .hold])
    }
}
