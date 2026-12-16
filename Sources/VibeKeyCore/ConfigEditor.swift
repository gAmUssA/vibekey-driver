import Foundation

/// Points one config control at what the device now types, after a successful `--bind` or Bind Keys write.
public enum ConfigEditor {
    public enum Outcome: Equatable, Sendable {
        case updated(Data)
        case unchanged
        case noSuchControl
    }

    public static func update(json: Data, control name: String, binding: DeviceBinding) throws -> Outcome {
        guard var root = try JSONSerialization.jsonObject(with: json) as? [String: Any],
              var controls = root["controls"] as? [[String: Any]]
        else { throw ConfigError.badUsage("config has no \"controls\" array") }
        guard let index = controls.firstIndex(where: { $0["name"] as? String == name }) else { return .noSuchControl }

        let usage = String(format: "0x%02x", binding.usage)
        var modifiers: [String] = []
        if binding.modifiers & 0x01 != 0 { modifiers.append("ctrl") }
        if binding.modifiers & 0x04 != 0 { modifiers.append("option") }
        if binding.modifiers & 0x02 != 0 { modifiers.append("shift") }
        if binding.modifiers & 0x08 != 0 { modifiers.append("cmd") }

        var control = controls[index]
        let currentModifiers = (control["modifiers"] as? [String]) ?? []
        let currentUsage = try Config(json: json).controls.first { $0.name == name }?.usage
        if currentUsage == binding.usage, Set(currentModifiers) == Set(modifiers) { return .unchanged }

        control["usage"] = usage
        if modifiers.isEmpty { control.removeValue(forKey: "modifiers") } else { control["modifiers"] = modifiers }
        controls[index] = control
        root["controls"] = controls
        return .updated(try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]))
    }
}
