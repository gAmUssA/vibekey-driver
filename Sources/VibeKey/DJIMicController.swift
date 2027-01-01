import AppKit
import Observation
import VibeKeyCore

enum DJIMicEvent {
    case progress(String)
    case paused(String, settings: SystemSettingsPane?)
    case ready
    case tap(DJITap)
    case failed(String, settings: SystemSettingsPane? = nil)
}

@MainActor
protocol DJIMicInput: AnyObject {
    var connectionID: String? { get }
    func start(_ receive: @escaping (DJIMicEvent) -> Void)
    func stop()
}

/// Profiles persist. A successful test may be reused for this device until the setup changes or the app quits.
@Observable @MainActor
final class DJIMicController {
    static let defaultShortcut = DJIMicProfile.defaultShortcut
    private let preferences: DJIMicPreferences
    private let clock: () -> TimeInterval
    private let canPost: () -> Bool
    private let foreground: () -> Int32?
    private let post: (Keystroke) -> Bool
    private var input: (any DJIMicInput)?
    private var session: DJIMicSession?
    private let hardware: DJIRecognizer
    private let preview: DJIRecognizer
    private var target: Int32?
    private var verifiedDevice: String?
    private var hasTestedShortcut = false
    private(set) var showingPreview = false
    private(set) var source: DJIMicSource
    private(set) var profiles: DJIMicProfiles
    private(set) var message: String?
    private(set) var recoveryPane: SystemSettingsPane?
    private(set) var shortcutAccess = false
    private(set) var linkFailed = false
    private(set) var paused = false
    private(set) var sentCount = 0
    private(set) var tapPulse = 0
    @ObservationIgnored var selectorVisible: () -> Bool
    @ObservationIgnored var showSelector: ((DJIMicProfile, DJISelector.Phase?) -> Void)?

    var profile: DJIMicProfile { profiles.current }
    var shortcut: String { profile[.single] }
    var listening: Bool { input != nil }
    var ready: Bool { session != nil }
    var enabled: Bool { session?.isEnabled == true }
    var testCount: Int { session?.testCount ?? 0 }
    var gesture: DJIRecognizer { showingPreview ? preview : hardware }
    var lastGesture: DJIAction? { gesture.result }
    var pendingTaps: Int { gesture.pendingTaps }
    var canPreview: Bool { !enabled && !hardware.pending }
    var canEnable: Bool {
        ready && !enabled && !hardware.pending && !preview.pending && (hasTestedShortcut || reusingTest)
    }
    var needsShortcutAccess: Bool { canEnable && !shortcutAccess }
    private(set) var reusingTest = false

    init(defaults: UserDefaults = .standard,
         clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         canPost: @escaping () -> Bool = ShortcutAccess.canPost,
         foreground: @escaping () -> Int32? = {
             guard let id = NSWorkspace.shared.frontmostApplication?.processIdentifier, id != getpid() else {
                 return nil
             }
             return id
         },
         selectorVisible: @escaping () -> Bool = { false },
         post: @escaping (Keystroke) -> Bool = ActionRunner.post) {
        let preferences = DJIMicPreferences(defaults: defaults)
        self.preferences = preferences
        self.clock = clock
        self.canPost = canPost
        self.foreground = foreground
        self.selectorVisible = selectorVisible
        self.post = post
        source = preferences.source
        profiles = preferences.profiles(for: preferences.source)
        hardware = DJIRecognizer(clock: clock)
        preview = DJIRecognizer(clock: clock)
        hardware.recognize = { [weak self] in self?.perform($0) }
        hardware.highlight = { [weak self] phase in
            guard let self, self.enabled else { return }
            self.showSelector?(self.profile, phase)
        }
    }

    func select(_ source: DJIMicSource) {
        guard source != self.source else { return }
        stop()
        verifiedDevice = nil
        self.source = source
        profiles = preferences.profiles(for: source)
        preferences.defaults.set(source.rawValue, forKey: "djiSource")
    }

    func editProfiles(_ edit: (inout DJIMicProfiles) -> Void) {
        var changed = profiles
        edit(&changed)
        guard changed != profiles else { return }
        let keepTesting = ready && !enabled
        if keepTesting { clearNotice() }
        if !keepTesting { stop() }
        do {
            try preferences.save(changed, for: source)
            let retest = changed.needsNewTest(comparedTo: profiles)
            profiles = changed
            if retest {
                verifiedDevice = nil
                if keepTesting { beginSession(at: clock()) }
            }
        } catch {
            message = "Couldn’t save the mic profile. Your previous settings are still in use."
        }
    }

    func setShortcut(_ text: String, for gesture: DJIAction = .single) {
        guard (text.isEmpty && gesture.optional) || DJIMicProfile.shortcut(text, for: gesture) != nil else {
            if enabled { stop() }
            clearNotice()
            message = "Use Control, Option or Command with a key, or use a function key."
            return
        }
        editProfiles { $0.set(text, for: gesture) }
    }

    func refuseFn() {
        clearNotice()
        message = "DJI shortcuts can’t use Fn or Globe. Your previous shortcut is unchanged."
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

    func cancelGestures() {
        hardware.reset()
        preview.reset()
        showingPreview = false
        target = nil
    }

    func focusChanged() {
        if enabled && hardware.phase != nil && target != foreground() {
            hardware.cancel()
            target = nil
        }
    }

    private func resetSession() {
        cancelGestures()
        hasTestedShortcut = false
        reusingTest = false
        session = nil
        sentCount = 0
        clearNotice()
    }

    private func clearNotice() {
        linkFailed = false
        paused = false
        recoveryPane = nil
        message = nil
    }

    private func beginSession(at time: TimeInterval) {
        resetSession()
        session = DJIMicSession(connectedAt: time, multipleTaps: profile.hasMultipleTaps)
        if let id = input?.connectionID, !id.isEmpty { reusingTest = id == verifiedDevice }
    }

    func previewTap() {
        guard canPreview else { return }
        showingPreview = true
        tapPulse &+= 1
        preview.tap(at: clock(), profile: profile)
    }

    func pauseForPractice() {
        cancelGestures()
        session?.pause(at: clock())
    }

    /// Display the last check, but ask macOS again at enable time and on every live gesture.
    @discardableResult
    func refreshAccess() -> Bool {
        let allowed = canPost()
        if shortcutAccess != allowed { shortcutAccess = allowed }
        if recoveryPane == .shortcutAccess && allowed { clearNotice() }
        if !allowed && enabled {
            pauseForPractice()
            showShortcutPermission()
        }
        return allowed
    }

    func enable() {
        guard canEnable else { return }
        guard refreshAccess() else {
            showShortcutPermission()
            return
        }
        cancelGestures()
        session?.enable(at: clock(), reusingTest: reusingTest)
        if enabled { verifiedDevice = input?.connectionID }
        clearNotice()
    }

    private func showShortcutPermission() {
        message = ShortcutAccess.guidance
        recoveryPane = .shortcutAccess
    }

}

extension DJIMicController {
    private func handle(_ event: DJIMicEvent) {
        let now = clock()
        switch event {
        case let .progress(text):
            resetSession()
            message = text
        case let .paused(detail, pane):
            if ready { verifiedDevice = nil }
            resetSession()
            paused = true
            recoveryPane = pane
            message = detail
        case .ready:
            beginSession(at: now)
        case let .failed(reason, pane):
            stop()
            linkFailed = true
            recoveryPane = pane
            message = reason
        case let .tap(tap):
            handleTap(tap, now: now)
        }
    }

    private func handleTap(_ tap: DJITap, now: TimeInterval) {
        guard session?.receive(tap, now: now) != nil else { return }
        preview.reset()
        showingPreview = false
        tapPulse &+= 1
        if enabled && profile.mode == .timedSelector {
            if hardware.phase == nil {
                guard let app = foreground() else { return }
                target = app
            } else if !selectorVisible() || target != foreground() {
                hardware.cancel()
                target = nil
                return
            }
        }
        let time = profile.mode == .timedSelector ? tap.began : tap.ended
        hardware.tap(at: time, profile: profile)
    }

    func finishTaps() { gesture.advance() }

    private func perform(_ gesture: DJIAction) {
        let text = profile[gesture]
        guard !text.isEmpty else { return }
        guard enabled else {
            hasTestedShortcut = true
            return
        }
        if profile.mode == .timedSelector {
            guard let target, target == foreground() else {
                hardware.reset()
                return
            }
            self.target = nil
        }
        guard canPost() else {
            shortcutAccess = false
            stop()
            showShortcutPermission()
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
