import CoreGraphics
import Foundation
import VibeKeyCore

/// Shortcuts held down for the user. The release is built before the press is posted,
/// so a key that went down can always come back up.
@MainActor
final class HeldKeys {
    typealias Pair = (down: CGEvent, up: CGEvent)

    private let events: (Keystroke) -> Pair?
    private let post: (CGEvent) -> Void
    private var releases: [String: CGEvent] = [:]

    init(events: @escaping (Keystroke) -> Pair? = ActionRunner.keyboardEvents,
         post: @escaping (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }) {
        self.events = events
        self.post = post
    }

    func press(_ keystroke: Keystroke, for control: String) {
        release(control)
        guard let pair = events(keystroke) else { return }
        releases[control] = pair.up
        post(pair.down)
    }

    func release(_ control: String) {
        guard let release = releases.removeValue(forKey: control) else { return }
        // Built at press time; stamp it with the moment of release.
        release.timestamp = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        post(release)
    }
}
