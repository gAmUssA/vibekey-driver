import Foundation

/// Opening SPP while macOS has a headset stream can leave it stuck in control-only mode.
package struct DJIMic2Gate {
    package enum Audio { case absent, routed, busy, idle }
    package enum Step { case waitForProfile, reconnect, restoreAudio, stopAudio, settle, open }

    private var previous: Audio?
    private var since: TimeInterval = 0

    package init() {}

    package mutating func next(_ audio: Audio, at time: TimeInterval) -> Step {
        if audio != previous || time < since {
            previous = audio
            since = time
        }
        switch audio {
        case .absent: return time - since < 12 ? .waitForProfile : .reconnect
        case .routed: return .restoreAudio
        case .busy: return .stopAudio
        // The headset link persisted for up to 3.5 seconds after Core Audio changed defaults.
        case .idle: return time - since < 5 ? .settle : .open
        }
    }
}

/// A successful async open request can still time out without an open callback.
package struct DJIMic2Connection {
    package enum Phase { case opening, waitingForData, waitingForReports, ready, paused }
    package enum Watchdog { case none, openingFailed, pause }

    package private(set) var phase = Phase.opening
    private var since: TimeInterval

    package init(started: TimeInterval) {
        since = started
    }

    package mutating func opened(at time: TimeInterval) {
        guard phase == .opening else { return }
        phase = .waitingForData
        since = time
    }

    package mutating func receivedData(at time: TimeInterval) {
        guard phase == .opening || phase == .waitingForData else { return }
        phase = .waitingForReports
        since = time
    }

    package mutating func report(at time: TimeInterval) -> Bool {
        guard !expired(at: time) else { return false }
        phase = .ready
        since = time
        return true
    }

    /// Closing an established channel can tear down the transmitter's whole Bluetooth connection.
    package mutating func watchdog(at time: TimeInterval) -> Watchdog {
        guard phase != .paused, expired(at: time) else { return .none }
        guard phase != .opening else { return .openingFailed }
        pause(at: time)
        return .pause
    }

    package mutating func pause(at time: TimeInterval) {
        phase = .paused
        since = time
    }

    package func expired(at time: TimeInterval) -> Bool {
        let limit: TimeInterval = switch phase {
        case .opening, .waitingForData: 8
        case .waitingForReports: 12
        case .ready: DJIMic2Stream.reportTimeout
        case .paused: .infinity
        }
        return !(0...limit).contains(time - since)
    }
}
