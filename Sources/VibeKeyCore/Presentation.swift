import Foundation

extension DeviceControl {
    public init?(configName: String) {
        guard let match = Self.allCases.first(where: { $0.configName == configName }) else { return nil }
        self = match
    }

    /// Dial detents are instant taps; double-tap and hold only make sense for push controls.
    public var gestures: [Gesture] {
        switch self {
        case .dialLeft, .dialRight: [.tap]
        default: [.tap, .doubleTap, .hold]
        }
    }
}

extension DeviceBinding {
    /// Name accepted by `DeviceBinding(parse:)` for this usage, preferring F-key names.
    public static func keyName(forUsage usage: UInt8) -> String? {
        let names = usages.filter { $0.value == usage }.map(\.key)
        let preference = ["return", "escape", "delete", "space"]
        return names.first(where: { preference.contains($0) || $0.hasPrefix("f") && $0.count <= 3 }) ?? names.sorted().first
    }

    /// Text form, e.g. "ctrl+option+space"; nil when the usage has no name.
    public var text: String? {
        guard let key = Self.keyName(forUsage: usage) else { return nil }
        var parts: [String] = []
        if modifiers & 0x01 != 0 { parts.append("ctrl") }
        if modifiers & 0x04 != 0 { parts.append("option") }
        if modifiers & 0x02 != 0 { parts.append("shift") }
        if modifiers & 0x08 != 0 { parts.append("cmd") }
        return (parts + [key]).joined(separator: "+")
    }
}

/// Keycap-style labels: "ctrl+option+space" → "⌃⌥ Space", "f16" → "F16".
public enum KeyLabel {
    public static func symbols(_ text: String) -> String {
        let parts = text.lowercased().split(separator: "+").map(String.init)
        guard let key = parts.last else { return text }
        let glyphs: [String: String] = ["ctrl": "⌃", "control": "⌃", "option": "⌥", "opt": "⌥", "alt": "⌥",
                                        "shift": "⇧", "fn": "fn", "globe": "fn", "cmd": "⌘", "command": "⌘"]
        let mods = parts.dropLast().compactMap { glyphs[$0] }.joined()
        let names: [String: String] = ["return": "Return", "enter": "Return", "escape": "Esc", "esc": "Esc",
                                       "space": "Space", "tab": "Tab", "delete": "Delete", "up": "↑", "down": "↓",
                                       "left": "←", "right": "→", "printscreen": "PrtSc",
                                       "scrolllock": "ScrLk", "pause": "Pause", "insert": "Ins",
                                       "fn": "fn", "globe": "fn"]
        let name = names[key] ?? key.uppercased()
        return mods.isEmpty ? name : mods + " " + name
    }
}

/// One-line, user-facing description of what an action does.
public enum ActionSummary {
    public static func text(_ action: Action) -> String {
        switch action {
        case let .agent(command, app):
            command.summary + (app.map { " (\(AgentApps.title($0)) only)" } ?? "")
        case let .keystroke(keystroke):
            "Press " + KeyLabel.symbols(Keystroke.describe(keyCode: keystroke.keyCode, modifiers: keystroke.modifiers) ?? "key")
        case let .holdKeystroke(keystroke):
            "Hold " + KeyLabel.symbols(
                Keystroke.describe(keyCode: keystroke.keyCode, modifiers: keystroke.modifiers) ?? "key"
            )
        case let .shell(command): "Run \(command)"
        }
    }
}

extension AgentCommand {
    public var summary: String {
        switch self {
        case .approve: "Approve the waiting agent"
        case .approveAlways: "Approve and don't ask again"
        case .deny: "Deny the waiting agent"
        case .focus: "Jump to the waiting agent"
        }
    }
}

/// Agent apps as they report themselves to Rex.
public enum AgentApps {
    public static let claudeCode = "claude-code"
    public static let codex = "codex"

    public static func title(_ app: String) -> String {
        switch app {
        case claudeCode: "Claude Code"
        case codex: "Codex"
        default: app
        }
    }
}
