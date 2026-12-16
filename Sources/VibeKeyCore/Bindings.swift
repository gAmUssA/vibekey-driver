import Foundation

/// The device's physical controls, by the slot number the vendor protocol uses for them.
public enum DeviceControl: Int, CaseIterable, Sendable {
    case mic = 0, check = 1, cancel = 2, dialClick = 3, dialRight = 4, dialLeft = 5

    public init?(name: String) {
        switch name.lowercased() {
        case "mic": self = .mic
        case "check", "approve": self = .check
        case "x", "cancel", "deny": self = .cancel
        case "dial-click", "click": self = .dialClick
        case "dial-right", "right": self = .dialRight
        case "dial-left", "left": self = .dialLeft
        default: return nil
        }
    }

    /// Name of the matching control in the default config.json.
    public var configName: String {
        switch self {
        case .mic: "mic"
        case .check: "approve"
        case .cancel: "deny"
        case .dialClick: "dial-click"
        case .dialRight: "dial-right"
        case .dialLeft: "dial-left"
        }
    }

    public var title: String {
        switch self {
        case .mic: "Mic"
        case .check: "Check"
        case .cancel: "X"
        case .dialClick: "Dial click"
        case .dialRight: "Dial right"
        case .dialLeft: "Dial left"
        }
    }
}

/// What the device types for a control in standalone mode: HID modifier bits plus one keyboard usage.
public struct DeviceBinding: Equatable, Sendable {
    /// HID boot-keyboard modifier bits (left-hand keys): ctrl 0x01, shift 0x02, option 0x04, cmd 0x08.
    public let modifiers: UInt8
    public let usage: UInt8

    public init(modifiers: UInt8, usage: UInt8) {
        self.modifiers = modifiers
        self.usage = usage
    }

    /// Parses "ctrl+option+space" or "f16" into HID codes.
    public init(parse text: String) throws {
        let parts = text.lowercased().split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let keyName = parts.last, let usage = Self.usages[keyName] else { throw ConfigError.unknownKey(text) }
        var bits: UInt8 = 0
        for name in parts.dropLast() {
            switch name {
            case "ctrl", "control": bits |= 0x01
            case "shift": bits |= 0x02
            case "opt", "option", "alt": bits |= 0x04
            case "cmd", "command": bits |= 0x08
            default: throw ConfigError.unknownModifier(name)
            }
        }
        modifiers = bits
        self.usage = usage
    }

    static let usages: [String: UInt8] = {
        var map: [String: UInt8] = [
            "return": 0x28, "enter": 0x28, "escape": 0x29, "esc": 0x29, "delete": 0x2A, "backspace": 0x2A,
            "tab": 0x2B, "space": 0x2C, "home": 0x4A, "pageup": 0x4B, "forwarddelete": 0x4C, "end": 0x4D,
            "pagedown": 0x4E, "right": 0x4F, "left": 0x50, "down": 0x51, "up": 0x52,
            // PC-block keys Ulanzi Studio's picker labels F13–F16; macOS treats the first three as F13–F15.
            "printscreen": 0x46, "scrolllock": 0x47, "pause": 0x48, "insert": 0x49,
        ]
        for (offset, letter) in "abcdefghijklmnopqrstuvwxyz".enumerated() { map[String(letter)] = UInt8(0x04 + offset) }
        for (offset, digit) in "1234567890".enumerated() { map[String(digit)] = UInt8(0x1E + offset) }
        for n in 1...12 { map["f\(n)"] = UInt8(0x3A + n - 1) }
        for n in 13...24 { map["f\(n)"] = UInt8(0x68 + n - 13) }
        return map
    }()
}

/// Messages of the vendor protocol (plaintext, before `VendorProtocol.report`).
public enum DeviceMessage {
    /// Commits bindings written with `setBinding`; the device answers `81 0b 89 10`.
    public static let commit: [UInt8] = [0x01, 0x0B, 0x89, 0x04]

    /// `01 06 50 04 <slot> 01 <count> (<kind> <code>)…` — kind 0x03 is one modifier bit, kind 0x02 the key usage.
    public static func setBinding(_ control: DeviceControl, _ binding: DeviceBinding) -> [UInt8] {
        var entries: [UInt8] = []
        for bit in [0x01, 0x02, 0x04, 0x08] as [UInt8] where binding.modifiers & bit != 0 {
            entries += [0x03, bit]
        }
        entries += [0x02, binding.usage]
        return [0x01, 0x06, 0x50, 0x04, UInt8(control.rawValue), 0x01, UInt8(entries.count / 2)] + entries
    }

    /// The device acknowledges a write by echoing it with route 0x01→0x81 and flags 0x04→0x14 (or 0x10 for commit).
    public static func isAcknowledgement(_ reply: [UInt8], of request: [UInt8]) -> Bool {
        guard request.count >= 4, reply.count >= 4, reply[0] == request[0] | 0x80,
              reply[1] == request[1], reply[2] == request[2], reply[3] & 0x10 != 0
        else { return false }
        let echoedPayload = reply.dropFirst(4)
        return echoedPayload.isEmpty || Array(echoedPayload) == Array(request.dropFirst(4))
    }
}
