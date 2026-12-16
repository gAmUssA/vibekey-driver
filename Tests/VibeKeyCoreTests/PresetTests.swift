import Foundation
import Testing
@testable import VibeKeyCore

/// `program_status` replies captured from Codex 0.177.4 in Rex on 2026-12-16.
enum CodexReplies {
    static let commandApproval = #"{"records":[{"state":"blocked","kind":"permission","app":"codex","effective_app":"codex","updated_at":"2026-12-16T01:37:38.942818-05:00","owner":{"pid":55574,"name":"codex"}}]}"#
    static let trustFolder = #"{"records":[{"id":"startup/trust","state":"blocked","kind":"permission","app":"codex","effective_app":"codex","updated_at":"2026-12-16T01:36:37.105664-05:00","owner":{"pid":55574,"name":"codex"}}]}"#
}

struct CodexAgentTests {
    @Test func codexCommandApprovalIsAToolApproval() throws {
        let status = try #require(RexReplies.status("block:c", CodexReplies.commandApproval).first)
        #expect(status.isToolApproval)
        #expect(AgentPicker.step(for: .approve, statuses: [status]) == .sendKeys(blockID: "block:c", keys: ["1"]))
        #expect(AgentPicker.step(for: .approveAlways, statuses: [status]) == .sendKeys(blockID: "block:c", keys: ["2"]))
        #expect(AgentPicker.step(for: .deny, statuses: [status]) == .sendKeys(blockID: "block:c", keys: ["escape"]))
    }

    @Test func codexStartupPromptsAreNeverAnsweredBlind() throws {
        let status = try #require(RexReplies.status("block:c", CodexReplies.trustFolder).first)
        #expect(status.id == "startup/trust")
        #expect(!status.isToolApproval)
        #expect(AgentPicker.step(for: .approve, statuses: [status]) == .focus(blockID: "block:c"))
    }

    @Test func appScopeSkipsOtherAgents() {
        // Claude Code (23:50) has waited longer than Codex (01:37), but a Codex-only action targets Codex.
        let statuses = RexReplies.status("block:claude", RexReplies.toolApproval)
            + RexReplies.status("block:codex", CodexReplies.commandApproval)
        #expect(AgentPicker.step(for: .approve, statuses: statuses) == .sendKeys(blockID: "block:claude", keys: ["1"]))
        #expect(AgentPicker.step(for: .approve, statuses: statuses, app: "codex") == .sendKeys(blockID: "block:codex", keys: ["1"]))
        #expect(AgentPicker.step(for: .approve, statuses: statuses, app: "gemini") == nil)
    }

    @Test func configReadsAndWritesAgentScope() throws {
        let json = #"{"schema_version": 1, "controls": [{"name": "approve", "usage": "0x6b", "actions": {"tap": {"agent": "approveAlways", "app": "codex"}}}]}"#
        let config = try Config(json: Data(json.utf8))
        #expect(config.controls.first?.actions[.tap] == .agent(.approveAlways, app: "codex"))
        guard case let .updated(data) = try ConfigEditor.setAction(json: Data(json.utf8), control: "approve", gesture: .hold,
                                                                     action: .agent(.deny, app: "claude-code"))
        else { Issue.record("expected an update"); return }
        let approve = try #require(try Config(json: data).controls.first)
        #expect(approve.actions[.tap] == .agent(.approveAlways, app: "codex"))
        #expect(approve.actions[.hold] == .agent(.deny, app: "claude-code"))
    }
}

struct PresetTests {
    let existing = Data("""
    {"schema_version": 1, "hold_ms": 550, "controls": [
      {"name": "approve", "usage": "0x28", "actions": {}},
      {"name": "my-extra", "usage": "0x3a", "actions": {"tap": {"shell": "say hi"}}}
    ]}
    """.utf8)

    @Test func applyingAPresetSetsAllSixControlsAndKeepsTheRest() throws {
        let config = try Config(json: ConfigEditor.apply(Presets.codex, to: existing))
        #expect(config.preset == "codex")
        #expect(config.timing.holdThreshold == 0.55)
        #expect(config.controls.contains { $0.name == "my-extra" && $0.actions[.tap] == .shell("say hi") })
        let byName = Dictionary(uniqueKeysWithValues: config.controls.map { ($0.name, $0) })
        #expect(byName["approve"]?.usage == 0x6B)
        #expect(byName["approve"]?.actions[.tap] == .agent(.approve, app: "codex"))
        #expect(byName["approve"]?.actions[.doubleTap] == .agent(.approveAlways, app: "codex"))
        #expect(byName["deny"]?.usage == 0x6C)
        #expect(byName["mic"]?.usage == 0x2C)
        #expect(byName["mic"]?.modifiers == [.control, .option])
        #expect(byName["dial-left"]?.usage == 0x6F)
        #expect(byName["dial-left"]?.actions[.tap] == .keystroke(try Keystroke(parse: "up")))
        #expect(config.controls.filter { DeviceControl(configName: $0.name) != nil }.count == 6)
    }

    @Test func presetsDifferOnlyWhereTheAgentsDiffer() throws {
        #expect(Presets.claudeCode.actions[.dialClick]?[.doubleTap] == .keystroke(try Keystroke(parse: "shift+tab")))
        #expect(Presets.codex.actions[.dialClick]?[.doubleTap] == nil)
        #expect(Presets.both.actions[.check]?[.tap] == .agent(.approve, app: nil))
        #expect(Presets.claudeCode.bindings == Presets.codex.bindings)
    }

    @Test func everyPresetIsAValidConfigAndDeviceSetup() throws {
        for preset in Presets.all {
            _ = try Config(json: ConfigEditor.apply(preset, to: existing))
            for control in DeviceControl.allCases {
                _ = try DeviceBinding(parse: try #require(preset.bindings[control]))
            }
        }
    }

    @Test func handEditClearsThePresetMark() throws {
        let applied = try ConfigEditor.apply(Presets.claudeCode, to: existing)
        guard case let .updated(edited) = try ConfigEditor.setAction(json: applied, control: "mic", gesture: .hold, action: .agent(.focus))
        else { Issue.record("expected an update"); return }
        #expect(try Config(json: edited).preset == nil)
    }
}
