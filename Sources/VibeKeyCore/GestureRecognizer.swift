public enum Gesture: String, Codable, CaseIterable, Sendable {
    case tap, doubleTap, hold
}

public struct GestureTiming: Equatable, Sendable {
    public var holdThreshold: Double
    public var doubleTapWindow: Double

    public init(holdThreshold: Double = 0.4, doubleTapWindow: Double = 0.3) {
        self.holdThreshold = holdThreshold
        self.doubleTapWindow = doubleTapWindow
    }
}

/// Classifies one control's presses into tap / double-tap / hold.
/// Time is passed in (seconds, monotonic), so the recognizer never reads a clock itself.
/// With only `tap` enabled it fires on key-down, which keeps the dial responsive.
public struct GestureRecognizer: Sendable {
    private enum State: Sendable {
        case idle
        case down(at: Double, isSecondTap: Bool)
        case awaitingSecondTap(since: Double)
        case holdFired
    }

    public let enabled: Set<Gesture>
    public let timing: GestureTiming
    private var state: State = .idle

    public init(enabled: Set<Gesture>, timing: GestureTiming) {
        self.enabled = enabled
        self.timing = timing
    }

    private var tapOnly: Bool { !enabled.contains(.hold) && !enabled.contains(.doubleTap) }

    /// The next time `tick(at:)` may emit a gesture, or nil when nothing is pending.
    public var deadline: Double? {
        switch state {
        case let .down(at, isSecondTap) where enabled.contains(.hold) && !isSecondTap:
            return at + timing.holdThreshold
        case let .awaitingSecondTap(since):
            return since + timing.doubleTapWindow
        default:
            return nil
        }
    }

    public mutating func press(at time: Double) -> [Gesture] {
        if tapOnly { return enabled.contains(.tap) ? [.tap] : [] }
        if case let .awaitingSecondTap(since) = state, time < since + timing.doubleTapWindow {
            state = .down(at: time, isSecondTap: true)
            return []
        }
        // A press after an expired window first settles the pending single tap.
        let pending = tick(at: time)
        state = .down(at: time, isSecondTap: false)
        return pending
    }

    public mutating func release(at time: Double) -> [Gesture] {
        if tapOnly { return [] }
        switch state {
        case .holdFired:
            state = .idle
            return []
        case let .down(at, isSecondTap):
            if isSecondTap {
                state = .idle
                return [.doubleTap]
            }
            if enabled.contains(.hold), time >= at + timing.holdThreshold {
                state = .idle
                return [.hold]
            }
            if enabled.contains(.doubleTap) {
                state = .awaitingSecondTap(since: time)
                return []
            }
            state = .idle
            return enabled.contains(.tap) ? [.tap] : []
        case .idle, .awaitingSecondTap:
            return []
        }
    }

    public mutating func tick(at time: Double) -> [Gesture] {
        switch state {
        case let .down(at, isSecondTap) where enabled.contains(.hold) && !isSecondTap:
            guard time >= at + timing.holdThreshold else { return [] }
            state = .holdFired
            return [.hold]
        case let .awaitingSecondTap(since):
            guard time >= since + timing.doubleTapWindow else { return [] }
            state = .idle
            return enabled.contains(.tap) ? [.tap] : []
        default:
            return []
        }
    }
}
