import Foundation

package struct DJIMicProfile: Codable, Equatable, Sendable {
    package static let defaultShortcut = "ctrl+option+space"
    package fileprivate(set) var name: String
    fileprivate var single: String
    fileprivate var double = ""
    fileprivate var triple = ""

    fileprivate var send = "return"
    fileprivate var undo = "cmd+z"
    package fileprivate(set) var mode: DJIMicMode = .dictationOnly
    package fileprivate(set) var selector = DJISelectorSettings()

    package var hasMultipleTaps: Bool { mode == .multiTap && (!double.isEmpty || !triple.isEmpty) }

    package var actions: [DJIAction] {
        switch mode {
        case .dictationOnly: [.single]
        case .multiTap: [.single, .double, .triple]
        case .timedSelector: selector.order.actions
        }
    }

    package func title(for action: DJIAction) -> String {
        action == .single && mode == .multiTap ? "Single tap" : action.title
    }

    package subscript(_ gesture: DJIAction) -> String {
        switch gesture {
        case .single: single
        case .double: double
        case .triple: triple
        case .send: send
        case .undo: undo
        }
    }

    package static func shortcut(_ text: String, for action: DJIAction = .single) -> String? {
        guard !text.components(separatedBy: "+").contains(where: \.isEmpty),
              let key = try? Keystroke(parse: text),
              key.keyCode != Keystroke.fnKeyCode, !key.modifiers.contains(.function) else { return nil }
        let name = Keystroke.describe(keyCode: key.keyCode, modifiers: []) ?? ""
        if action == .send, key.modifiers.isEmpty, name == "return" { return name }
        let functionKey = name.hasPrefix("f") && Int(name.dropFirst()) != nil
        guard functionKey || !key.modifiers.isDisjoint(with: [.control, .option, .command]) else { return nil }
        return Keystroke.describe(keyCode: key.keyCode, modifiers: key.modifiers)
    }

    fileprivate var isValid: Bool {
        Self.shortcut(single) == single &&
            (double.isEmpty || Self.shortcut(double) == double) &&
            (triple.isEmpty || Self.shortcut(triple) == triple) &&
            Self.shortcut(send, for: .send) == send && Self.shortcut(undo) == undo
    }
}

/// Each mic remembers its own profiles and selection. A connection is never persisted.
package struct DJIMicProfiles: Codable, Equatable, Sendable {
    private var schemaVersion = 2

    private struct Legacy: Decodable {
        let name: String
        let single: String
        let double: String
        let triple: String

        var profile: DJIMicProfile {
            DJIMicProfile(name: name, single: single, double: double, triple: triple,
                          mode: double.isEmpty && triple.isEmpty ? .dictationOnly : .multiTap)
        }
    }
    package private(set) var items: [DJIMicProfile]
    private var selected = 0

    private enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case items, selected
    }

    package init(shortcut: String) {
        let key = DJIMicProfile.shortcut(shortcut) ?? DJIMicProfile.defaultShortcut
        items = [
            DJIMicProfile(name: "Dictation", single: key),
            DJIMicProfile(name: "Dictate & Edit", single: key, double: "cmd+z", triple: "shift+cmd+z", mode: .multiTap)
        ]
    }

    package init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let version = try values.decode(Int.self, forKey: .schemaVersion)
        selected = try values.decode(Int.self, forKey: .selected)
        switch version {
        case 1: items = try values.decode([Legacy].self, forKey: .items).map(\.profile)
        case 2: items = try values.decode([DJIMicProfile].self, forKey: .items)
        default:
            throw DecodingError.dataCorruptedError(forKey: .schemaVersion, in: values,
                                                   debugDescription: "Unknown DJI profile version")
        }
        guard items.indices.contains(selected),
              items.allSatisfy({ $0.isValid && Self.clean($0.name) == $0.name }),
              Set(items.map { $0.name.lowercased() }).count == items.count else {
            throw DecodingError.dataCorruptedError(forKey: .items, in: values,
                                                   debugDescription: "Invalid DJI mic profiles")
        }
    }

    package var current: DJIMicProfile { items[selected] }

    package func needsNewTest(comparedTo previous: Self) -> Bool {
        let old = previous.current
        guard selected == previous.selected, items.count == previous.items.count,
              current.mode == old.mode, current.actions == old.actions else { return true }
        if current.mode == .timedSelector && current.selector.pace != old.selector.pace { return true }
        return current.actions.contains { current[$0] != old[$0] }
    }

    package mutating func select(_ name: String) {
        if let index = items.firstIndex(where: { $0.name == name }) { selected = index }
    }

    package mutating func setMode(_ mode: DJIMicMode) {
        items[selected].mode = mode
    }

    package mutating func configureSelector(_ edit: (inout DJISelectorSettings) -> Void) {
        edit(&items[selected].selector)
    }

    package mutating func set(_ text: String, for gesture: DJIAction) {
        let value = DJIMicProfile.shortcut(text, for: gesture)
        guard let key = text.isEmpty && gesture.optional ? "" : value else { return }
        if current.mode == .dictationOnly && gesture.optional && !key.isEmpty { setMode(.multiTap) }
        switch gesture {
        case .single: items[selected].single = key
        case .double: items[selected].double = key
        case .triple: items[selected].triple = key
        case .send: items[selected].send = key
        case .undo: items[selected].undo = key
        }
    }

    private static func clean(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...40).contains(trimmed.count), trimmed.rangeOfCharacter(from: .controlCharacters) == nil else {
            return nil
        }
        return trimmed
    }

    package func canUseName(_ name: String) -> Bool {
        guard let name = Self.clean(name) else { return false }
        return !items.contains { $0.name.lowercased() == name.lowercased() }
    }

    package mutating func duplicate(as name: String) {
        guard canUseName(name), let name = Self.clean(name) else { return }
        var copy = current
        copy.name = name
        items.append(copy)
        selected = items.count - 1
    }

    package mutating func rename(to name: String) {
        guard canUseName(name), let name = Self.clean(name) else { return }
        items[selected].name = name
    }

    package mutating func deleteCurrent() {
        guard items.count > 1 else { return }
        items.remove(at: selected)
        selected = 0
    }
}

/// A tap-only profile bypasses this delay. Count complete pulses since the last quiet interval.
package struct DJITapSequence: Sendable {
    package static let interval = 0.8
    package private(set) var deadline: TimeInterval?
    package private(set) var count = 0

    package init() {}

    package mutating func tap(at time: TimeInterval) -> DJIAction? {
        if let deadline, time >= deadline { count = 0 }
        count += 1
        if count == 3 {
            self = Self()
            return .triple
        }
        deadline = time + Self.interval
        return nil
    }

    package mutating func finish(at time: TimeInterval) -> DJIAction? {
        guard let deadline, time >= deadline else { return nil }
        defer { self = Self() }
        guard DJITap.isFresh(deadline, at: time) else { return nil }
        return count == 2 ? .double : .single
    }
}
