import Foundation
import Observation
import VibeKeyCore

/// The on-screen mic and the physical Link button use separate instances. Only the latter has a sender.
@MainActor @Observable
final class DJIRecognizer {
    private let clock: () -> TimeInterval
    private var burst = DJITapSequence()
    private var selector: DJISelector?
    private var timer: Timer?
    private(set) var beatEnd: TimeInterval?
    private(set) var result: DJIAction?
    private(set) var expectsStop = false
    private(set) var cancelled = false
    private(set) var phase: DJISelector.Phase? {
        didSet { if oldValue != phase { highlight?(phase) } }
    }

    @ObservationIgnored var highlight: ((DJISelector.Phase?) -> Void)?
    @ObservationIgnored var recognize: ((DJIAction) -> Void)?

    var pendingTaps: Int { burst.count }
    var pending: Bool { selector != nil || pendingTaps > 0 }

    init(clock: @escaping () -> TimeInterval) { self.clock = clock }

    func reset() {
        cancel()
        cancelled = false
        expectsStop = false
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        result = nil
        beatEnd = nil
        phase = nil
        selector = nil
        burst = DJITapSequence()
        cancelled = true
    }

    func tap(at time: TimeInterval, profile: DJIMicProfile) {
        cancelled = false
        result = nil
        if profile.mode == .timedSelector {
            select(at: time, settings: profile.selector)
        } else if profile.hasMultipleTaps {
            if let deadline = burst.deadline, time >= deadline { advance() }
            result = nil
            if let action = burst.tap(at: time) {
                resolve(action)
            } else {
                schedule(burst.deadline)
            }
        } else {
            if profile.mode == .dictationOnly { expectsStop.toggle() }
            resolve(.single)
        }
    }

    private func select(at time: TimeInterval, settings: DJISelectorSettings) {
        if expectsStop {
            expectsStop = false
            return resolve(.single)
        }
        guard let selector else {
            self.selector = DJISelector(start: clock(), settings: settings)
            advance()
            return
        }

        // A late callback or delayed redraw must never select the next action by accident.
        guard case let .highlight(action) = phase,
              phase == selector.phase(at: time), phase == selector.phase(at: clock()) else {
            cancel()
            return
        }
        expectsStop = action == .single
        resolve(action)
    }

    func advance() {
        let now = clock()
        if let selector {
            let current = selector.phase(at: now)
            guard current != .expired else { return cancel() }
            beatEnd = selector.nextChange(after: now)
            phase = current
            schedule(beatEnd)
        } else if let action = burst.finish(at: now) {
            resolve(action)
        } else {
            schedule(burst.deadline)
        }
    }

    private func resolve(_ action: DJIAction) {
        timer?.invalidate()
        timer = nil
        selector = nil
        beatEnd = nil
        phase = nil
        result = action
        recognize?(action)
    }

    private func schedule(_ deadline: TimeInterval?) {
        timer?.invalidate()
        timer = nil
        guard let deadline else { return }
        let date = Date(timeIntervalSinceNow: max(0.001, deadline - clock()))
        let next = Timer(fire: date, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
        timer = next
        RunLoop.main.add(next, forMode: .common)
    }
}
