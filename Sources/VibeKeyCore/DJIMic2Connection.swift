import Foundation

/// A successful async open request can still time out without an open callback.
package struct DJIMic2Connection {
    package enum Phase { case opening, waitingForData, waitingForReports, ready }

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

    package func expired(at time: TimeInterval) -> Bool {
        let limit: TimeInterval = switch phase {
        case .opening, .waitingForData: 8
        case .waitingForReports: 12
        case .ready: DJIMic2Stream.reportTimeout
        }
        return !(0...limit).contains(time - since)
    }
}
