import Foundation

/// A receiver ID identifies the USB family. It does not identify the transmitter behind it.
public enum DJIMicSource: String, CaseIterable, Sendable {
    case miniUSB, mic3USB, mic2Bluetooth

    package var modelName: String {
        switch self {
        case .miniUSB: "Mic Mini"
        case .mic3USB: "Mic 3"
        case .mic2Bluetooth: "Mic 2"
        }
    }

    public var title: String {
        "DJI \(modelName) · \(self == .mic2Bluetooth ? "Bluetooth" : "USB")"
    }

    public static let vendorID = 0x2CA3
    public static let consumerPage = 0x0C
    public static let consumerControl = 0x01
    public static let buttonUsages = [0xE9, 0xEA]

    public var productIDs: [Int] {
        switch self {
        case .miniUSB: [0x4011]
        case .mic3USB: [0x4015, 0x4115]
        case .mic2Bluetooth: []
        }
    }
}

/// Seconds on the host uptime clock. A USB press can span a change from testing to live.
public struct DJITap: Equatable, Sendable {
    public let began: TimeInterval
    public let ended: TimeInterval

    public static func isFresh(_ time: TimeInterval, at now: TimeInterval) -> Bool {
        now >= time && now < time + 0.2
    }
}

public struct DJIReceiverButton: Sendable {
    private var active: Set<Int> = []
    private var down: TimeInterval?
    private var lastEvent: TimeInterval = 0

    public init() {}

    /// Only a complete short press counts. Some receivers report both volume usages for one button.
    public mutating func receive(page: Int, usage: Int, value: Int, at time: TimeInterval) -> DJITap? {
        guard page == DJIMicSource.consumerPage, DJIMicSource.buttonUsages.contains(usage) else { return nil }
        guard time.isFinite, time > 0, time >= lastEvent, value == 0 || value == 1 else {
            down = nil
            return nil
        }
        lastEvent = time
        if value == 1 {
            if active.isEmpty { down = time }
            active.insert(usage)
            return nil
        }
        guard active.remove(usage) != nil, active.isEmpty else { return nil }
        defer { down = nil }
        guard let down, time < down + 0.7 else { return nil }
        return DJITap(began: down, ended: time)
    }
}

/// A new instance belongs to one connection and starts in test mode.
public struct DJIMicSession: Sendable {
    public enum Result: Equatable, Sendable { case tested, sendShortcut }

    public private(set) var testCount = 0
    public var isEnabled: Bool { enabledAt != nil }
    private var connectedAt: TimeInterval
    private let minimumInterval: TimeInterval
    private var enabledAt: TimeInterval?
    private var lastTap: TimeInterval?

    public init(connectedAt: TimeInterval, multipleTaps: Bool = false) {
        self.connectedAt = connectedAt
        minimumInterval = multipleTaps ? 0.18 : 0.4
    }

    public mutating func enable(at time: TimeInterval) {
        enable(at: time, reusingTest: false)
    }

    package mutating func enable(at time: TimeInterval, reusingTest: Bool) {
        guard time >= connectedAt, time >= (lastTap ?? connectedAt), testCount > 0 || reusingTest else { return }
        enabledAt = time
    }

    package mutating func pause(at time: TimeInterval) {
        connectedAt = time
        enabledAt = nil
    }

    public mutating func receive(_ tap: DJITap, now: TimeInterval) -> Result? {
        guard tap.began >= connectedAt, tap.ended >= tap.began,
              DJITap.isFresh(tap.ended, at: now) else { return nil }
        if let lastTap, tap.began < lastTap + minimumInterval { return nil }
        lastTap = tap.ended
        if let enabledAt {
            return tap.began > enabledAt ? .sendShortcut : nil
        }
        testCount += 1
        return .tested
    }
}
