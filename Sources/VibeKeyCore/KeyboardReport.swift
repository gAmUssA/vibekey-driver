/// Side-agnostic modifier set, so config can say "ctrl" without caring which Ctrl key the device uses.
public struct ModifierSet: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let control = ModifierSet(rawValue: 1 << 0)
    public static let shift = ModifierSet(rawValue: 1 << 1)
    public static let option = ModifierSet(rawValue: 1 << 2)
    public static let command = ModifierSet(rawValue: 1 << 3)
    /// Fn / Globe. Only synthesized keystrokes carry it; the HID keyboard page has no Fn key.
    public static let function = ModifierSet(rawValue: 1 << 4)

    /// Folds the HID boot-keyboard modifier byte (left bits 0–3, right bits 4–7) into one set.
    public init(hidByte: UInt8) {
        self.init(rawValue: (hidByte & 0x0F) | (hidByte >> 4))
    }

    public init(names: [String]) throws {
        var set = ModifierSet()
        for name in names {
            switch name.lowercased() {
            case "ctrl", "control": set.insert(.control)
            case "shift": set.insert(.shift)
            case "opt", "option", "alt": set.insert(.option)
            case "cmd", "command": set.insert(.command)
            default: throw ConfigError.unknownModifier(name)
            }
        }
        self = set
    }
}

/// Report ID 3 on the VibeKey's HID interface: `03 <modifiers> 00 <key1> … <key6>`.
public struct KeyboardReport: Equatable, Sendable {
    public static let reportID: UInt8 = 3

    public let modifiers: ModifierSet
    public let keys: [UInt8]

    public init?(bytes: [UInt8]) {
        guard bytes.count >= 9, bytes[0] == Self.reportID else { return nil }
        modifiers = ModifierSet(hidByte: bytes[1])
        keys = bytes[3..<9].filter { $0 != 0 }
    }
}

public struct KeyEvent: Equatable, Sendable {
    public enum Phase: Sendable { case down, up }

    public let usage: UInt8
    /// Modifiers held when the key went down; the release keeps them so chords match on both edges.
    public let modifiers: ModifierSet
    public let phase: Phase

    public init(usage: UInt8, modifiers: ModifierSet, phase: Phase) {
        self.usage = usage
        self.modifiers = modifiers
        self.phase = phase
    }
}

/// Turns successive keyboard reports into key down/up edges.
public struct ReportDecoder: Sendable {
    private var pressed: [UInt8: ModifierSet] = [:]

    public init() {}

    /// The drawing tracks both edges. Wake-dependent work runs once per report with a new press.
    package mutating func observe(_ bytes: [UInt8], onEvent: (KeyEvent) -> Void, onPress: () -> Void) {
        guard let report = KeyboardReport(bytes: bytes) else { return }
        let events = decode(report)
        events.forEach(onEvent)
        if events.contains(where: { $0.phase == .down }) { onPress() }
    }

    public mutating func decode(_ report: KeyboardReport) -> [KeyEvent] {
        var events: [KeyEvent] = []
        for usage in pressed.keys.sorted() where !report.keys.contains(usage) {
            events.append(KeyEvent(usage: usage, modifiers: pressed[usage]!, phase: .up))
            pressed[usage] = nil
        }
        for usage in report.keys where pressed[usage] == nil {
            pressed[usage] = report.modifiers
            events.append(KeyEvent(usage: usage, modifiers: report.modifiers, phase: .down))
        }
        return events
    }
}
