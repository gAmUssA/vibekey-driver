/// The pad's charge, from a battery reply or an unprompted status notice. Layouts: PROTOCOL.md "Battery".
public struct BatteryStatus: Equatable, Sendable {
    public let percent: Int
    public let charging: Bool

    public init(percent: Int, charging: Bool) {
        self.percent = percent
        self.charging = charging
    }

    /// Asks the pad for its charge. Changes no setting; a sleeping pad does not answer.
    public static let request: [UInt8] = [0x01, 0x01, 0x02, 0x01]

    /// Nil for any other message, and for readings the pad marks as not ready.
    public init?(message: [UInt8]) {
        // `VendorProtocol.message` trims trailing zeros, so absent bytes are zeros.
        let bytes = message + [UInt8](repeating: 0, count: max(0, 12 - message.count))
        let value: Int, isCharging: Bool, voltage: Int
        if bytes[0] == 0x0B, bytes[1] == 0x7B {
            voltage = Int(bytes[2]) | Int(bytes[3]) << 8
            value = Int(bytes[5])
            isCharging = bytes[4] & 0x08 != 0
        } else if bytes[0] == 0x81, bytes[1] == 0x01, bytes[2] == 0x02, bytes[3] & 0x10 != 0 {
            voltage = Int(bytes[4]) | Int(bytes[5]) << 8
            value = Int(bytes[6]) | Int(bytes[7]) << 8
            isCharging = bytes[10] != 0
        } else {
            return nil
        }
        guard voltage != 0, voltage != 0xFFFF, (0...100).contains(value) else { return nil }
        self.init(percent: value, charging: isCharging)
    }

    public var text: String { "\(percent)%" + (charging ? ", charging" : "") }

    public var symbolName: String {
        if charging { return "battery.100percent.bolt" }
        switch percent {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}
