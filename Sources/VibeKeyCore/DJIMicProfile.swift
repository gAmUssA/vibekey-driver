import Foundation

package enum DJITapGesture: CaseIterable, Sendable {
    case single, double, triple

    package var title: String {
        switch self {
        case .single: "Single tap"
        case .double: "Double tap"
        case .triple: "Triple tap"
        }
    }
}

package struct DJIMicProfile: Codable, Equatable, Sendable {
    package static let defaultShortcut = "ctrl+option+space"
    package fileprivate(set) var name: String
    fileprivate var single: String
    fileprivate var double = ""
    fileprivate var triple = ""

    package var hasMultipleTaps: Bool { !double.isEmpty || !triple.isEmpty }

    package subscript(_ gesture: DJITapGesture) -> String {
        switch gesture {
        case .single: single
        case .double: double
        case .triple: triple
        }
    }

    package static func shortcut(_ text: String) -> String? {
        guard !text.components(separatedBy: "+").contains(where: \.isEmpty),
              let key = try? Keystroke(parse: text) else { return nil }
        let name = Keystroke.describe(keyCode: key.keyCode, modifiers: []) ?? ""
        let functionKey = name.hasPrefix("f") && Int(name.dropFirst()) != nil
        guard functionKey || !key.modifiers.isDisjoint(with: [.control, .option, .command]) else { return nil }
        return Keystroke.describe(keyCode: key.keyCode, modifiers: key.modifiers)
    }

    fileprivate var isValid: Bool {
        Self.shortcut(single) == single &&
            (double.isEmpty || Self.shortcut(double) == double) &&
            (triple.isEmpty || Self.shortcut(triple) == triple)
    }
}

/// Each mic remembers its own profiles and selection. A connection is never persisted.
package struct DJIMicProfiles: Codable, Equatable, Sendable {
    private var schemaVersion = 1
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
            DJIMicProfile(name: "Dictate & Edit", single: key, double: "cmd+z", triple: "shift+cmd+z")
        ]
    }

    package init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try values.decode(Int.self, forKey: .schemaVersion)
        selected = try values.decode(Int.self, forKey: .selected)
        items = try values.decode([DJIMicProfile].self, forKey: .items)
        guard schemaVersion == 1, items.indices.contains(selected),
              items.allSatisfy({ $0.isValid && Self.clean($0.name) == $0.name }),
              Set(items.map { $0.name.lowercased() }).count == items.count else {
            throw DecodingError.dataCorruptedError(forKey: .items, in: values,
                                                   debugDescription: "Invalid DJI mic profiles")
        }
    }

    package var current: DJIMicProfile { items[selected] }

    package mutating func select(_ name: String) {
        if let index = items.firstIndex(where: { $0.name == name }) { selected = index }
    }

    package mutating func set(_ text: String, for gesture: DJITapGesture) {
        guard let key = text.isEmpty && gesture != .single ? "" : DJIMicProfile.shortcut(text) else { return }
        switch gesture {
        case .single: items[selected].single = key
        case .double: items[selected].double = key
        case .triple: items[selected].triple = key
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

    package mutating func tap(at time: TimeInterval) -> DJITapGesture? {
        if let deadline, time >= deadline { count = 0 }
        count += 1
        if count == 3 {
            self = Self()
            return .triple
        }
        deadline = time + Self.interval
        return nil
    }

    package mutating func finish(at time: TimeInterval) -> DJITapGesture? {
        guard let deadline, time >= deadline else { return nil }
        defer { self = Self() }
        guard DJITap.isFresh(deadline, at: time) else { return nil }
        return count == 2 ? .double : .single
    }
}
