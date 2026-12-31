import ApplicationServices
import Foundation
import Observation
import VibeKeyCore

enum DJIMicEvent {
    case progress(String)
    case ready
    case tap(DJITap)
    case failed(String)
}

@MainActor
protocol DJIMicInput: AnyObject {
    func start(_ receive: @escaping (DJIMicEvent) -> Void)
    func stop()
}

/// Preferences survive a relaunch. Listening and permission to send shortcuts belong to one connection.
@Observable @MainActor
final class DJIMicController {
    static let defaultShortcut = DJIMicProfile.defaultShortcut
    private let preferences: DJIMicPreferences
    private let clock: () -> TimeInterval
    private let trusted: () -> Bool
    private let post: (Keystroke) -> Bool
    private var input: (any DJIMicInput)?
    private var session: DJIMicSession?
    private var burst = DJITapSequence()
    private var tapTimer: Timer?
    private(set) var source: DJIMicSource
    private(set) var profiles: DJIMicProfiles
    private(set) var message: String?
    private(set) var sentCount = 0
    private(set) var lastGesture: DJITapGesture?
    private(set) var tapPulse = 0

    var profile: DJIMicProfile { profiles.current }
    var shortcut: String { profile[.single] }
    var listening: Bool { input != nil }
    var enabled: Bool { session?.isEnabled == true }
    var testCount: Int { session?.testCount ?? 0 }
    var pendingTaps: Int { burst.count }
    var canEnable: Bool { testCount > 0 && !enabled && pendingTaps == 0 && hasTestedShortcut }
    private var hasTestedShortcut = false

    init(defaults: UserDefaults = .standard,
         clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         trusted: @escaping () -> Bool = AXIsProcessTrusted,
         post: @escaping (Keystroke) -> Bool = ActionRunner.post) {
        let preferences = DJIMicPreferences(defaults: defaults)
        self.preferences = preferences
        self.clock = clock
        self.trusted = trusted
        self.post = post
        source = preferences.source
        profiles = preferences.profiles(for: preferences.source)
    }

    func select(_ source: DJIMicSource) {
        guard source != self.source else { return }
        stop()
        self.source = source
        profiles = preferences.profiles(for: source)
        preferences.defaults.set(source.rawValue, forKey: "djiSource")
    }

    func editProfiles(_ edit: (inout DJIMicProfiles) -> Void) {
        stop()
        var changed = profiles
        edit(&changed)
        guard changed != profiles else { return }
        do {
            try preferences.save(changed, for: source)
            profiles = changed
        } catch {
            message = "Couldn’t save the mic profile. Your previous settings are still in use."
        }
    }

    func setShortcut(_ text: String, for gesture: DJITapGesture = .single) {
        guard (text.isEmpty && gesture != .single) || DJIMicProfile.shortcut(text) != nil else {
            stop()
            message = "Use Control, Option or Command with a key, or use a function key."
            return
        }
        editProfiles { $0.set(text, for: gesture) }
    }

    func startTesting() {
        switch source {
        case .miniUSB, .mic3USB: start(DJIUSBListener(source: source))
        case .mic2Bluetooth: start(DJIMic2Listener())
        }
    }

    func start(_ input: any DJIMicInput) {
        stop()
        self.input = input
        message = "Connecting…"
        input.start { [weak self, weak input] event in
            guard let self, let input, self.input === input else { return }
            self.handle(event)
        }
    }

    func stop() {
        let previous = input
        input = nil
        resetSession()
        previous?.stop()
    }

    private func resetSession() {
        tapTimer?.invalidate()
        tapTimer = nil
        burst = DJITapSequence()
        hasTestedShortcut = false
        lastGesture = nil
        session = nil
        sentCount = 0
        message = nil
    }

    func enable() {
        guard canEnable else { return }
        guard trusted() else {
            message = Self.accessMessage
            return
        }
        session?.enable(at: clock())
        lastGesture = nil
        message = nil
    }

    private static let accessMessage = "Choose Grant Accessibility… in the VibeKey menu, then try again."

    private func handle(_ event: DJIMicEvent) {
        let now = clock()
        switch event {
        case let .progress(text):
            resetSession()
            message = text
        case .ready:
            resetSession()
            session = DJIMicSession(connectedAt: now, multipleTaps: profile.hasMultipleTaps)
        case let .failed(reason):
            stop()
            message = reason
        case let .tap(tap):
            guard session?.receive(tap, now: now) != nil else { return }
            tapPulse &+= 1
            guard profile.hasMultipleTaps else { return perform(.single) }
            if let deadline = burst.deadline, tap.ended >= deadline { finishTaps() }
            guard listening else { return }
            tapTimer?.invalidate()
            if let gesture = burst.tap(at: tap.ended) {
                perform(gesture)
            } else {
                scheduleTaps()
            }
        }
    }

    private func scheduleTaps() {
        guard let deadline = burst.deadline else { return }
        let timer = Timer(timeInterval: max(0, deadline - clock()), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.finishTaps() }
        }
        tapTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func finishTaps() {
        tapTimer?.invalidate()
        tapTimer = nil
        if let gesture = burst.finish(at: clock()) { perform(gesture) }
        if burst.deadline != nil { scheduleTaps() }
    }

    private func perform(_ gesture: DJITapGesture) {
        lastGesture = gesture
        let text = profile[gesture]
        guard !text.isEmpty else { return }
        guard enabled else {
            hasTestedShortcut = true
            return
        }
        guard trusted() else {
            stop()
            message = Self.accessMessage
            return
        }
        guard let key = try? Keystroke(parse: text), post(key) else {
            stop()
            message = "Couldn’t send the shortcut. Check the shortcut and test again."
            return
        }
        sentCount += 1
    }
}
