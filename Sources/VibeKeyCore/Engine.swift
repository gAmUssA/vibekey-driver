public struct Firing: Equatable, Sendable {
    public let control: String
    public let gesture: Gesture
    public let action: Action
    /// Always `.down`, except for the release that ends a `holdKeystroke`.
    public let phase: KeyEvent.Phase

    public init(control: String, gesture: Gesture, action: Action, phase: KeyEvent.Phase = .down) {
        self.control = control
        self.gesture = gesture
        self.action = action
        self.phase = phase
    }
}

/// Raw report bytes in, actions out. Pure: the caller supplies time and runs the actions.
public struct Engine: Sendable {
    private var config: Config
    private var controls: [Control] { config.controls }
    public private(set) var paused = false
    private var recognizers: [String: GestureRecognizer]
    private var decoder = ReportDecoder()
    /// Hold-to-talk keys currently down, by control name.
    private var held: [String: Firing] = [:]

    /// Last key-down no control matched — shown in the menu so new device assignments can be read off.
    public private(set) var lastUnmapped: KeyEvent?
    /// Counts unmapped key-downs, so callers can tell a repeat of the same key from no new press.
    public private(set) var unmappedPresses = 0

    public init(config: Config) {
        self.config = config
        recognizers = Self.recognizers(for: config)
    }

    private static func recognizers(for config: Config) -> [String: GestureRecognizer] {
        Dictionary(uniqueKeysWithValues: config.controls.map {
            ($0.name, GestureRecognizer(enabled: Set($0.actions.keys), timing: config.timing))
        })
    }

    /// Earliest time `tick(at:)` should be called, or nil when nothing is pending.
    public var deadline: Double? { recognizers.values.compactMap(\.deadline).min() }

    public mutating func handle(report bytes: [UInt8], at time: Double) -> [Firing] {
        guard let report = KeyboardReport(bytes: bytes) else { return [] }
        let events = decoder.decode(report)
        guard !paused else { return [] }
        var firings: [Firing] = []
        for event in events {
            guard let control = controls.first(where: {
                $0.usage == event.usage && $0.modifiers == event.modifiers
            }) else {
                if event.phase == .down {
                    lastUnmapped = event
                    unmappedPresses += 1
                }
                continue
            }
            let gestures = event.phase == .down
                ? recognizers[control.name]!.press(at: time)
                : recognizers[control.name]!.release(at: time)
            for firing in gestures.compactMap({ fire(control, $0) }) {
                if case .holdKeystroke = firing.action { held[control.name] = firing }
                firings.append(firing)
            }
            if event.phase == .up, let firing = held.removeValue(forKey: control.name) {
                firings.append(firing.released)
            }
        }
        return firings
    }

    /// Cancels gestures in progress and returns the releases for held keys.
    /// Physical keys stay tracked, so a press that began earlier never counts as a new one.
    public mutating func cancel() -> [Firing] {
        let releases = held.values.map(\.released).sorted { $0.control < $1.control }
        held.removeAll()
        recognizers = Self.recognizers(for: config)
        return releases
    }

    /// While paused, presses are tracked but run nothing.
    public mutating func setPaused(_ paused: Bool) -> [Firing] {
        self.paused = paused
        return cancel()
    }

    public mutating func reload(_ config: Config) -> [Firing] {
        let releases = cancel()
        self.config = config
        recognizers = Self.recognizers(for: config)
        return releases
    }

    /// The device is gone and its keys with it; the next report starts from nothing pressed.
    public mutating func disconnect() -> [Firing] {
        decoder = ReportDecoder()
        return cancel()
    }

    public mutating func tick(at time: Double) -> [Firing] {
        controls.flatMap { control in
            recognizers[control.name]!.tick(at: time).compactMap { fire(control, $0) }
        }
    }

    private func fire(_ control: Control, _ gesture: Gesture) -> Firing? {
        control.actions[gesture].map { Firing(control: control.name, gesture: gesture, action: $0) }
    }
}

private extension Firing {
    var released: Firing { Firing(control: control, gesture: gesture, action: action, phase: .up) }
}
