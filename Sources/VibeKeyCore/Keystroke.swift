import Foundation


/// A key chord to synthesize, e.g. "ctrl+option+space". Key codes are macOS virtual key codes (ANSI layout).
public struct Keystroke: Equatable, Sendable {
    public let keyCode: UInt16
    public let modifiers: ModifierSet

    public init(keyCode: UInt16, modifiers: ModifierSet) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public init(parse text: String) throws {
        let parts: [String] = text.lowercased().split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let keyName = parts.last, let code = Self.keyCodes[keyName] else {
            throw ConfigError.unknownKey(text)
        }
        keyCode = code
        let fnNames: Set<String> = ["fn", "globe"]
        let names = Array(parts.dropLast())
        var modifiers = try ModifierSet(names: names.filter { !fnNames.contains($0) })
        if names.contains(where: fnNames.contains) { modifiers.insert(.function) }
        self.modifiers = modifiers
    }

    /// Fn / Globe pressed on its own.
    public static let fnKeyCode: UInt16 = 0x3F

    static let keyCodes: [String: UInt16] = {
        var map: [String: UInt16] = [
            "a": 0x00, "s": 0x01, "d": 0x02, "f": 0x03, "h": 0x04, "g": 0x05, "z": 0x06, "x": 0x07,
            "c": 0x08, "v": 0x09, "b": 0x0B, "q": 0x0C, "w": 0x0D, "e": 0x0E, "r": 0x0F, "y": 0x10,
            "t": 0x11, "1": 0x12, "2": 0x13, "3": 0x14, "4": 0x15, "6": 0x16, "5": 0x17, "9": 0x19,
            "7": 0x1A, "8": 0x1C, "0": 0x1D, "o": 0x1F, "u": 0x20, "i": 0x22, "p": 0x23, "l": 0x25,
            "j": 0x26, "k": 0x28, "n": 0x2D, "m": 0x2E,
            "return": 0x24, "enter": 0x24, "tab": 0x30, "space": 0x31, "delete": 0x33, "backspace": 0x33,
            "escape": 0x35, "esc": 0x35, "forwarddelete": 0x75, "home": 0x73, "end": 0x77,
            "pageup": 0x74, "pagedown": 0x79,
            "left": 0x7B, "right": 0x7C, "down": 0x7D, "up": 0x7E,
            "fn": fnKeyCode, "globe": fnKeyCode,
        ]
        let fKeys: [UInt16] = [
            0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D,
            0x67, 0x6F, 0x69, 0x6B, 0x71, 0x6A, 0x40, 0x4F, 0x50, 0x5A,
        ]
        for (index, code) in fKeys.enumerated() { map["f\(index + 1)"] = code }
        return map
    }()
}

extension Keystroke {
    /// Names a pressed key the way config and `--bind` spell it, e.g. "ctrl+option+space"; nil for unsupported keys.
    public static func describe(keyCode: UInt16, modifiers: ModifierSet) -> String? {
        guard let name = canonicalNames[keyCode] else { return nil }
        var parts: [String] = []
        if modifiers.contains(.function) { parts.append("fn") }
        if modifiers.contains(.control) { parts.append("ctrl") }
        if modifiers.contains(.option) { parts.append("option") }
        if modifiers.contains(.shift) { parts.append("shift") }
        if modifiers.contains(.command) { parts.append("cmd") }
        return (parts + [name]).joined(separator: "+")
    }

    /// One name per key code; aliases such as "enter" and "esc" give way to the primary name.
    static let canonicalNames: [UInt16: String] = {
        let aliases: Set<String> = ["enter", "esc", "backspace", "globe"]
        var map: [UInt16: String] = [:]
        for (name, code) in keyCodes where !aliases.contains(name) { map[code] = name }
        return map
    }()
}
