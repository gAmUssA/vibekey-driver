import Foundation

/// Edits ~/.config/vibekey/config.json in place for the control editor and `--bind`.
/// Controls are matched by name; a missing control is added.
public enum ConfigEditor {
    public enum Outcome: Equatable, Sendable {
        case updated(Data)
        case unchanged
    }

    /// Points a control at what the device now types.
    public static func update(json: Data, control name: String, binding: DeviceBinding) throws -> Outcome {
        try edit(json: json, control: name) { control in
            let modifiers = modifierNames(binding.modifiers)
            let same = (control["usage"].flatMap(usageValue) == binding.usage)
                && Set((control["modifiers"] as? [String]) ?? []) == Set(modifiers)
            if same { return false }
            control["usage"] = String(format: "0x%02x", binding.usage)
            if modifiers.isEmpty { control.removeValue(forKey: "modifiers") } else { control["modifiers"] = modifiers }
            return true
        }
    }

    /// Sets or clears (`nil`) the action a gesture runs.
    public static func setAction(json: Data, control name: String, gesture: Gesture, action: Action?) throws -> Outcome {
        try edit(json: json, control: name) { control in
            var actions = (control["actions"] as? [String: Any]) ?? [:]
            let before = (actions[gesture.rawValue] as? [String: String])
            let after = action.map(encode)
            if before == after { return false }
            // Hold-to-talk owns the whole press, so it cannot share a control with other gestures.
            if case .holdKeystroke = action { actions.removeAll() }
            actions[gesture.rawValue] = after
            control["actions"] = actions
            return true
        }
    }

    static func encode(_ action: Action) -> [String: String] {
        switch action {
        case let .shell(command): ["shell": command]
        case let .agent(command, app):
            app.map { ["agent": command.rawValue, "app": $0] } ?? ["agent": command.rawValue]
        case let .keystroke(keystroke):
            ["keystroke": Keystroke.describe(keyCode: keystroke.keyCode, modifiers: keystroke.modifiers) ?? ""]
        case let .holdKeystroke(keystroke):
            ["holdKeystroke": Keystroke.describe(keyCode: keystroke.keyCode, modifiers: keystroke.modifiers) ?? ""]
        }
    }

    private static func edit(json: Data, control name: String, change: (inout [String: Any]) -> Bool) throws -> Outcome {
        guard var root = try JSONSerialization.jsonObject(with: json) as? [String: Any],
              var controls = root["controls"] as? [[String: Any]]
        else { throw ConfigError.badUsage("config has no \"controls\" array") }
        let index = controls.firstIndex { $0["name"] as? String == name }
        var control = index.map { controls[$0] } ?? ["name": name, "usage": "0x00", "actions": [String: Any]()]
        guard change(&control) else { return .unchanged }
        if let index { controls[index] = control } else { controls.append(control) }
        root["controls"] = controls
        // A hand edit means the config no longer matches the preset it came from.
        root.removeValue(forKey: "preset")
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        _ = try Config(json: data)
        return .updated(data)
    }

    private static func modifierNames(_ bits: UInt8) -> [String] {
        [(0x01, "ctrl"), (0x04, "option"), (0x02, "shift"), (0x08, "cmd")].filter { bits & $0.0 != 0 }.map(\.1)
    }

    private static func usageValue(_ value: Any) -> UInt8? {
        if let number = value as? Int { return UInt8(exactly: number) }
        guard let text = value as? String else { return nil }
        return text.lowercased().hasPrefix("0x") ? UInt8(text.dropFirst(2), radix: 16) : UInt8(text)
    }
}
