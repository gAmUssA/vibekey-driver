import Foundation

/// A whole-device setup: what each control sends and what VibeKey does with it.
public struct Preset: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let summary: String
    public let bindings: [DeviceControl: String]
    public let actions: [DeviceControl: [Gesture: Action]]
}

public enum Presets {
    /// Keys that type nothing on their own, so only VibeKey reacts; the mic keeps the dictation chord.
    static let inertBindings: [DeviceControl: String] = [
        .mic: "ctrl+option+space", .check: "f16", .cancel: "f17",
        .dialClick: "f18", .dialRight: "f19", .dialLeft: "f20",
    ]

    public static let claudeCode = make(
        id: "claude-code", title: "Claude Code", app: AgentApps.claudeCode,
        summary: "Check approves, double-tap approves and stops asking, X denies or interrupts. The dial walks prompt options; double-press cycles permission mode.",
        dialDoubleTap: .keystroke(Keystroke(keyCode: 0x30, modifiers: .shift))
    )

    public static let codex = make(
        id: "codex", title: "Codex", app: AgentApps.codex,
        summary: "Check approves, double-tap approves and stops asking for that command, X denies or interrupts. The dial walks approval options.",
        dialDoubleTap: nil
    )

    public static let both = make(
        id: "agents", title: "Claude Code + Codex", app: nil,
        summary: "Same layout, acting on whichever agent has waited longest, Claude Code or Codex.",
        dialDoubleTap: nil
    )

    public static let all = [claudeCode, codex, both]

    public static func named(_ id: String) -> Preset? { all.first { $0.id == id } }

    private static func make(id: String, title: String, app: String?, summary: String, dialDoubleTap: Action?) -> Preset {
        var dialClick: [Gesture: Action] = [
            .tap: .agent(.focus, app: app),
            .hold: .shell("rex focus next --wrap"),
        ]
        dialClick[.doubleTap] = dialDoubleTap
        return Preset(
            id: id, title: title, summary: summary, bindings: inertBindings,
            actions: [
                .mic: [:],
                .check: [.tap: .agent(.approve, app: app), .doubleTap: .agent(.approveAlways, app: app),
                         .hold: .agent(.focus, app: app)],
                // Escape interrupts the agent in the focused terminal.
                .cancel: [.tap: .agent(.deny, app: app), .hold: .keystroke(Keystroke(keyCode: 0x35, modifiers: []))],
                .dialClick: dialClick,
                .dialLeft: [.tap: .keystroke(Keystroke(keyCode: 0x7E, modifiers: []))],
                .dialRight: [.tap: .keystroke(Keystroke(keyCode: 0x7D, modifiers: []))],
            ]
        )
    }
}

extension ConfigEditor {
    /// Rewrites the six device controls to the preset; other controls and settings are kept.
    public static func apply(_ preset: Preset, to json: Data) throws -> Data {
        guard var root = try JSONSerialization.jsonObject(with: json) as? [String: Any],
              let controls = root["controls"] as? [[String: Any]]
        else { throw ConfigError.badUsage("config has no \"controls\" array") }
        let managed = Set(DeviceControl.allCases.map(\.configName))
        var result = controls.filter { !managed.contains($0["name"] as? String ?? "") }
        for control in DeviceControl.allCases {
            let binding = try DeviceBinding(parse: preset.bindings[control] ?? "")
            var entry: [String: Any] = [
                "name": control.configName,
                "usage": String(format: "0x%02x", binding.usage),
                "actions": (preset.actions[control] ?? [:]).reduce(into: [String: Any]()) { $0[$1.key.rawValue] = encode($1.value) },
            ]
            let modifiers = [(0x01, "ctrl"), (0x04, "option"), (0x02, "shift"), (0x08, "cmd")]
                .filter { binding.modifiers & UInt8($0.0) != 0 }.map(\.1)
            if !modifiers.isEmpty { entry["modifiers"] = modifiers }
            result.append(entry)
        }
        root["controls"] = result
        root["preset"] = preset.id
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        _ = try Config(json: data)
        return data
    }
}
