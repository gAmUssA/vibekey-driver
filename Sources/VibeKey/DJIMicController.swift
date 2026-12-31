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
    static let defaultShortcut = "ctrl+option+space"
    private let defaults: UserDefaults
    private let clock: () -> TimeInterval
    private let trusted: () -> Bool
    private let post: (Keystroke) -> Bool
    private var input: (any DJIMicInput)?
    private var session: DJIMicSession?
    private(set) var source: DJIMicSource
    private(set) var shortcut: String
    private(set) var message: String?
    private(set) var sentCount = 0

    var listening: Bool { input != nil }
    var enabled: Bool { session?.isEnabled == true }
    var testCount: Int { session?.testCount ?? 0 }

    init(defaults: UserDefaults = .standard,
         clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         trusted: @escaping () -> Bool = AXIsProcessTrusted,
         post: @escaping (Keystroke) -> Bool = ActionRunner.post) {
        self.defaults = defaults
        self.clock = clock
        self.trusted = trusted
        self.post = post
        source = DJIMicSource(rawValue: defaults.string(forKey: "djiSource") ?? "") ?? .miniUSB
        let saved = defaults.string(forKey: "djiShortcut") ?? ""
        shortcut = Self.normalizedShortcut(saved) ?? Self.defaultShortcut
    }

    func select(_ source: DJIMicSource) {
        guard source != self.source else { return }
        stop()
        self.source = source
        defaults.set(source.rawValue, forKey: "djiSource")
    }

    func setShortcut(_ text: String) {
        stop()
        guard let text = Self.normalizedShortcut(text) else {
            message = "Use Control, Option or Command with a key, or use a function key."
            return
        }
        shortcut = text
        defaults.set(text, forKey: "djiShortcut")
    }

    static func normalizedShortcut(_ text: String) -> String? {
        guard !text.components(separatedBy: "+").contains(where: \.isEmpty),
              let key = try? Keystroke(parse: text) else { return nil }
        let name = Keystroke.describe(keyCode: key.keyCode, modifiers: []) ?? ""
        let functionKey = name.hasPrefix("f") && Int(name.dropFirst()) != nil
        guard functionKey || !key.modifiers.isDisjoint(with: [.control, .option, .command]) else { return nil }
        return Keystroke.describe(keyCode: key.keyCode, modifiers: key.modifiers)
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
        session = nil
        sentCount = 0
        message = nil
        previous?.stop()
    }

    func enable() {
        guard testCount > 0, !enabled else { return }
        guard trusted() else {
            message = Self.accessMessage
            return
        }
        session?.enable(at: clock())
        message = nil
    }

    private static let accessMessage = "Choose Grant Accessibility… in the VibeKey menu, then try again."

    private func handle(_ event: DJIMicEvent) {
        let now = clock()
        switch event {
        case let .progress(text):
            session = nil
            sentCount = 0
            message = text
        case .ready:
            session = DJIMicSession(connectedAt: now)
            message = nil
        case let .failed(reason):
            stop()
            message = reason
        case let .tap(tap):
            guard session?.receive(tap, now: now) == .sendShortcut else { return }
            guard trusted() else {
                stop()
                message = Self.accessMessage
                return
            }
            guard let key = try? Keystroke(parse: shortcut), post(key) else {
                stop()
                message = "Couldn’t send the shortcut. Check the shortcut and test again."
                return
            }
            sentCount += 1
        }
    }
}
