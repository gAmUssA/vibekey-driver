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
        for (code, _) in Keystroke.canonicalNames {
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

    @Test func reportsUnchangedAndMissingControls() throws {
        #expect(try ConfigEditor.update(json: config, control: "mic", binding: DeviceBinding(modifiers: 0x05, usage: 0x2C)) == .unchanged)
        #expect(try ConfigEditor.update(json: config, control: "dial-left", binding: DeviceBinding(modifiers: 0, usage: 0x68)) == .noSuchControl)
    }
}
