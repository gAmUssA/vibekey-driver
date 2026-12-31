import VibeKeyCore

/// Tells a held Fn key from the Fn flag macOS adds to arrows and F-keys, and spots Fn pressed without another key.
struct FnTracker {
    private(set) var isDown = false
    private var usedWithKey = false
    private var chord = ModifierSet()

    /// Feed every flag change with the other modifiers now held.
    /// Returns the chord once Fn is released and no ordinary key was pressed: Fn alone, or Ctrl+Fn in either order.
    mutating func flagsChanged(keyCode: UInt16, fnFlag: Bool, modifiers: ModifierSet) -> Keystroke? {
        guard keyCode == Keystroke.fnKeyCode else {
            if isDown { chord.formUnion(modifiers) }
            return nil
        }
        if fnFlag {
            isDown = true
            usedWithKey = false
            chord = modifiers
            return nil
        }
        defer { isDown = false }
        return isDown && !usedWithKey ? Keystroke(keyCode: Keystroke.fnKeyCode, modifiers: chord) : nil
    }

    /// Whether this key press is an Fn chord. Fn+arrow already arrives as Home or End, and Fn+F5 as F5.
    mutating func keyDown(_ keyCode: UInt16, fnFlag: Bool = false) -> Bool {
        usedWithKey = true
        guard isDown || fnFlag, let name = Keystroke.describe(keyCode: keyCode, modifiers: []) else { return false }
        // Arrow keys carry the function flag even when the user never pressed Fn.
        if !isDown && ["up", "down", "left", "right"].contains(name) { return false }
        let translated: Set<String> = ["home", "end", "pageup", "pagedown", "forwarddelete"]
        let isFunctionKey = name.hasPrefix("f") && Int(name.dropFirst()) != nil
        return !translated.contains(name) && !isFunctionKey
    }
}
