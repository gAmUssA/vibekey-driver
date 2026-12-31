import VibeKeyCore

/// Tells a held Fn key from the Fn flag macOS adds to arrows and F-keys, and spots Fn pressed on its own.
struct FnTracker {
    private(set) var isDown = false
    private var usedWithOtherKey = false

    /// Feed every flag change. True when Fn was pressed and released with nothing else.
    mutating func flagsChanged(keyCode: UInt16, fnFlag: Bool) -> Bool {
        guard keyCode == Keystroke.fnKeyCode else {
            usedWithOtherKey = true
            return false
        }
        if fnFlag {
            isDown = true
            usedWithOtherKey = false
            return false
        }
        defer { isDown = false }
        return isDown && !usedWithOtherKey
    }

    /// Whether this key press is an Fn chord. Fn+arrow already arrives as Home or End, and Fn+F5 as F5.
    mutating func keyDown(_ keyCode: UInt16) -> Bool {
        usedWithOtherKey = true
        guard isDown, let name = Keystroke.describe(keyCode: keyCode, modifiers: []) else { return false }
        let translated: Set<String> = ["home", "end", "pageup", "pagedown", "forwarddelete"]
        let isFunctionKey = name.hasPrefix("f") && Int(name.dropFirst()) != nil
        return !translated.contains(name) && !isFunctionKey
    }
}
