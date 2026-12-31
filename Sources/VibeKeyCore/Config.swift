import Foundation

public enum ConfigError: Error, Equatable, CustomStringConvertible {
    case unknownModifier(String)
    case unknownKey(String)
    case badUsage(String)
    case unsupportedSchema(Int)
    case emptyAction(control: String, gesture: Gesture)
    case unknownAgentCommand(String)
    case holdKeystrokeNotAlone(control: String)

    public var description: String {
        switch self {
        case let .unknownModifier(name):
            "Unknown modifier \"\(name)\" — use ctrl, shift, option or cmd."
        case let .unknownKey(name):
            "Unknown key \"\(name)\" in keystroke — see README for key names (e.g. return, up, f13, a)."
        case let .badUsage(value):
            "Bad usage \"\(value)\" — give the HID usage as a number or hex string such as \"0x46\"."
        case let .unsupportedSchema(version):
            "Config schema_version \(version) is not supported — set \"schema_version\": 1."
        case let .emptyAction(control, gesture):
            "Control \"\(control)\" gesture \(gesture.rawValue) needs exactly one of " +
                "\"shell\", \"keystroke\", \"holdKeystroke\" or \"agent\"."
        case let .unknownAgentCommand(name):
            "Unknown agent command \"\(name)\" — use approve, approveAlways, deny or focus."
        case let .holdKeystrokeNotAlone(control):
            "Control \"\(control)\": \"holdKeystroke\" follows the key down and up, " +
                "so it must be the only action and under \"tap\"."
        }
    }
}

public enum Action: Equatable, Sendable {
    case shell(String)
    case keystroke(Keystroke)
    /// Down when the control goes down, up when it is released: hold-to-talk.
    case holdKeystroke(Keystroke)
    /// `app` limits the action to one agent app (`claude-code`, `codex`); nil acts on any.
    case agent(AgentCommand, app: String? = nil)
}

public struct Control: Equatable, Sendable {
    public let name: String
    public let usage: UInt8
    public let modifiers: ModifierSet
    public let actions: [Gesture: Action]
}

/// Operator-authored config, read from ~/.config/vibekey/config.json. Schema: README.md "Config".
public struct Config: Equatable, Sendable {
    public static let schemaVersion = 1

    public let timing: GestureTiming
    public let controls: [Control]
    /// Id of the preset last applied (`claude-code`, `codex`, `agents`); nil for hand-made configs.
    public let preset: String?

    public init(json: Data) throws {
        let raw = try JSONDecoder().decode(RawConfig.self, from: json)
        guard raw.schema_version == Self.schemaVersion else {
            throw ConfigError.unsupportedSchema(raw.schema_version)
        }
        var timing = GestureTiming()
        if let ms = raw.hold_ms { timing.holdThreshold = Double(ms) / 1000 }
        if let ms = raw.double_tap_ms { timing.doubleTapWindow = Double(ms) / 1000 }
        self.timing = timing
        controls = try raw.controls.map { try $0.resolved() }
        preset = raw.preset
    }
}

private struct RawConfig: Decodable {
    let schema_version: Int
    let hold_ms: Int?
    let double_tap_ms: Int?
    let preset: String?
    let controls: [RawControl]
}

private struct RawControl: Decodable {
    let name: String
    let usage: Usage
    let modifiers: [String]?
    let actions: [String: RawAction]?

    func resolved() throws -> Control {
        var actions: [Gesture: Action] = [:]
        for (key, raw) in self.actions ?? [:] {
            guard let gesture = Gesture(rawValue: key) else {
                throw ConfigError.badUsage("gesture \(key) — use tap, doubleTap or hold")
            }
            switch (raw.shell, raw.keystroke, raw.holdKeystroke, raw.agent) {
            case let (shell?, nil, nil, nil):
                actions[gesture] = .shell(shell)
            case let (nil, keys?, nil, nil):
                actions[gesture] = .keystroke(try Keystroke(parse: keys))
            case let (nil, nil, keys?, nil):
                actions[gesture] = .holdKeystroke(try Keystroke(parse: keys))
            case let (nil, nil, nil, command?):
                guard let parsed = AgentCommand(rawValue: command) else {
                    throw ConfigError.unknownAgentCommand(command)
                }
                actions[gesture] = .agent(parsed, app: raw.app)
            default:
                throw ConfigError.emptyAction(control: name, gesture: gesture)
            }
        }
        for (gesture, action) in actions {
            if case .holdKeystroke = action, gesture != .tap || actions.count > 1 {
                throw ConfigError.holdKeystrokeNotAlone(control: name)
            }
        }
        return Control(
            name: name,
            usage: usage.value,
            modifiers: try ModifierSet(names: modifiers ?? []),
            actions: actions
        )
    }
}

private struct RawAction: Decodable {
    let shell: String?
    let keystroke: String?
    let holdKeystroke: String?
    let agent: String?
    let app: String?
}

/// Accepts 70 or "0x46".
private struct Usage: Decodable {
    let value: UInt8

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(UInt8.self) {
            value = number
            return
        }
        let text = try container.decode(String.self)
        let digits = text.lowercased().hasPrefix("0x") ? String(text.dropFirst(2)) : text
        guard let parsed = UInt8(digits, radix: text.lowercased().hasPrefix("0x") ? 16 : 10) else {
            throw ConfigError.badUsage(text)
        }
        value = parsed
    }
}
