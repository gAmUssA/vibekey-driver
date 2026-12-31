import AppKit
import Observation
import VibeKeyCore

/// State behind the control-center window. Config is the source of truth; the device mirrors it after a write.
@Observable @MainActor
final class ControlCenterModel {
    enum WriteState: Equatable {
        case idle, writing
        case done(String)
        case failed(String)
    }

    enum RecordingTarget: Equatable {
        case binding(DeviceControl)
        case keystroke(DeviceControl, Gesture)
        case holdKeystroke(DeviceControl)
        case djiShortcut(DJIAction)
    }

    enum Finish: String, CaseIterable {
        case system, black, white
        var title: String {
            switch self {
            case .system: "Match Appearance"
            case .black: "Black"
            case .white: "White"
            }
        }
    }

    /// Which VibeKey colour to draw; remembered across launches.
    var finish = Finish(rawValue: UserDefaults.standard.string(forKey: "deviceFinish") ?? "") ?? .system {
        didSet { UserDefaults.standard.set(finish.rawValue, forKey: "deviceFinish") }
    }

    var selected: DeviceControl = .check
    var pressed: Set<DeviceControl> = []
    /// Bumped on every dial detent so the ring can flash; sign gives the direction.
    var dialPulse = 0
    var dialDirection = 1
    var connected = false {
        // Keys held at unplug never report their release.
        didSet { if !connected { pressed.removeAll() } }
    }
    /// Last reading from the pad; nil until it answers.
    var battery: BatteryStatus?
    var ulanziRunning = false
    var syncConfig = true
    var configError: String?
    /// Preset id recorded in config.json; nil once the config is hand-edited.
    var preset: String?
    var presetProgress: String?
    var installingPreset = false

    /// Agent scope of the applied preset, used for new agent actions.
    var presetApp: String? {
        guard let preset else { return nil }
        if case let .agent(_, app) = Presets.named(preset)?.actions[.check]?[.tap] { return app }
        return nil
    }

    var bindings: [DeviceControl: DeviceBinding] = [:]
    var actions: [DeviceControl: [Gesture: Action]] = [:]
    var drafts: [DeviceControl: String] = [:]
    var writeStates: [DeviceControl: WriteState] = [:]

    let dji: DJIMicController
    var recording: RecordingTarget?
    var liveModifiers = ModifierSet()

    private var monitor: Any?
    private var fnTracker = FnTracker()
    private var backedUp = false
    private var workspaceObservers: [NSObjectProtocol] = []
    private let configURL: URL
    private let onConfigChanged: () -> Void

    init(dji: DJIMicController = DJIMicController(), config: URL = VibeKey.configURL,
         onConfigChanged: @escaping () -> Void) {
        self.dji = dji
        configURL = config
        self.onConfigChanged = onConfigChanged
        refreshUlanziRunning()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshUlanziRunning() }
            })
        }
        loadConfig()
    }

    // MARK: Config

    func loadConfig() {
        do {
            let config = try Config(json: Data(contentsOf: configURL))
            var bindings: [DeviceControl: DeviceBinding] = [:]
            var actions: [DeviceControl: [Gesture: Action]] = [:]
            for control in config.controls {
                guard let device = DeviceControl(configName: control.name) else { continue }
                var bits: UInt8 = 0
                if control.modifiers.contains(.control) { bits |= 0x01 }
                if control.modifiers.contains(.shift) { bits |= 0x02 }
                if control.modifiers.contains(.option) { bits |= 0x04 }
                if control.modifiers.contains(.command) { bits |= 0x08 }
                bindings[device] = DeviceBinding(modifiers: bits, usage: control.usage)
                actions[device] = control.actions
            }
            self.bindings = bindings
            self.actions = actions
            preset = config.preset
            configError = nil
        } catch {
            configError = "config.json can't be read: \(error). Fix it, or use Open Config."
        }
    }

    private func save(_ outcome: ConfigEditor.Outcome) throws {
        guard case let .updated(data) = outcome else { return }
        if !backedUp {
            let backup = configURL.appendingPathExtension("bak")
            try? FileManager.default.removeItem(at: backup)
            try FileManager.default.copyItem(at: configURL, to: backup)
            backedUp = true
        }
        try data.write(to: configURL, options: .atomic)
        loadConfig()
        onConfigChanged()
    }

    func setAction(_ action: Action?, for control: DeviceControl, gesture: Gesture) {
        do {
            try save(ConfigEditor.setAction(json: Data(contentsOf: configURL), control: control.configName,
                                            gesture: gesture, action: action))
        } catch {
            configError = "Couldn't save the action: \(error)"
        }
    }

    func holdsKeystroke(_ control: DeviceControl) -> Bool {
        if case .holdKeystroke = actions[control]?[.tap] { return true }
        return false
    }

    /// Gestures the control can still use; a held shortcut takes the whole press.
    func gestures(for control: DeviceControl) -> [Gesture] {
        holdsKeystroke(control) ? [.tap] : control.gestures
    }

    func applyPreset(_ preset: Preset) {
        installingPreset = true
        presetProgress = "Applying \(preset.title)…"
        Thread { [weak self] in
            var written = 0
            let result = Result { try PresetInstaller.install(preset) { _ in written += 1 } }
            let steps = written
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.installingPreset = false
                    switch result {
                    case .success:
                        self.presetProgress = "\(preset.title) applied — \(steps - 1) keys written, config updated"
                        self.drafts.removeAll()
                        self.writeStates.removeAll()
                        self.loadConfig()
                        self.onConfigChanged()
                    case let .failure(error):
                        self.presetProgress = "Preset not applied: \(error)"
                    }
                }
            }
        }.start()
    }

    // MARK: Live input

    func control(forUsage usage: UInt8, modifiers: ModifierSet) -> DeviceControl? {
        var bits: UInt8 = 0
        if modifiers.contains(.control) { bits |= 0x01 }
        if modifiers.contains(.shift) { bits |= 0x02 }
        if modifiers.contains(.option) { bits |= 0x04 }
        if modifiers.contains(.command) { bits |= 0x08 }
        return bindings.first { $0.value == DeviceBinding(modifiers: bits, usage: usage) }?.key
    }

    func handle(_ event: KeyEvent) {
        guard let control = control(forUsage: event.usage, modifiers: event.modifiers) else { return }
        switch (control, event.phase) {
        case (.dialLeft, .down), (.dialRight, .down):
            dialDirection = control == .dialRight ? 1 : -1
            dialPulse += 1
            selected = control
        case (_, .down):
            pressed.insert(control)
            selected = control
        case (_, .up):
            pressed.remove(control)
        }
    }

}

extension ControlCenterModel {
    // MARK: Recording

    func draft(for control: DeviceControl) -> String {
        drafts[control] ?? bindings[control]?.text ?? ""
    }

    func startRecording(_ target: RecordingTarget) {
        stopRecording()
        if dji.enabled { dji.stop() }
        recording = target
        liveModifiers = []
        fnTracker = FnTracker()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            let isFlags = event.type == .flagsChanged, keyCode = event.keyCode, flags = event.modifierFlags
            let consumed = MainActor.assumeIsolated { self?.recorded(isFlags: isFlags, keyCode: keyCode, flags: flags) ?? false }
            return consumed ? nil : event
        }
    }

    func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = nil
        liveModifiers = []
    }

    /// Returns true when the key event was consumed by the recorder.
    func recorded(isFlags: Bool, keyCode: UInt16, flags: NSEvent.ModifierFlags) -> Bool {
        var modifiers = Self.modifiers(flags)
        if isFlags {
            let chord = fnTracker.flagsChanged(keyCode: keyCode, fnFlag: flags.contains(.function),
                                               modifiers: modifiers)
            if acceptsFn, fnTracker.isDown { modifiers.insert(.function) }
            liveModifiers = modifiers
            if let chord, let text = Keystroke.describe(keyCode: chord.keyCode, modifiers: chord.modifiers) {
                if acceptsFn { finishRecording(text) } else { refuseFn() }
            }
            return true
        }
        if fnTracker.keyDown(keyCode, fnFlag: flags.contains(.function)) {
            guard acceptsFn else {
                refuseFn()
                return true
            }
            modifiers.insert(.function)
        }
        // Esc alone cancels; bind Escape from the presets menu.
        if keyCode == 53, modifiers.isEmpty {
            stopRecording()
            return true
        }
        guard let text = Keystroke.describe(keyCode: keyCode, modifiers: modifiers) else { return true }
        finishRecording(text)
        return true
    }

    /// Fn exists only as a synthesized key: the pad cannot store it, and DJI shortcuts keep their own rules.
    private var acceptsFn: Bool {
        switch recording {
        case .keystroke, .holdKeystroke: true
        default: false
        }
    }

    private func refuseFn() {
        switch recording {
        case let .binding(control):
            writeStates[control] = .failed("The VibeKey can't store Fn. Record it under VibeKey does instead.")
        case .djiShortcut:
            dji.refuseFn()
        default: return
        }
        stopRecording()
    }

    private func finishRecording(_ text: String) {
        guard let target = recording else { return }
        switch target {
        case let .binding(control):
            drafts[control] = text
            writeStates[control] = .idle
        case let .keystroke(control, gesture):
            if let keystroke = try? Keystroke(parse: text) { setAction(.keystroke(keystroke), for: control, gesture: gesture) }
        case let .holdKeystroke(control):
            if let keystroke = try? Keystroke(parse: text) {
                setAction(.holdKeystroke(keystroke), for: control, gesture: .tap)
            }
        case let .djiShortcut(gesture):
            dji.setShortcut(text, for: gesture)
        }
        stopRecording()
    }

    private static func modifiers(_ flags: NSEvent.ModifierFlags) -> ModifierSet {
        var set = ModifierSet()
        if flags.contains(.control) { set.insert(.control) }
        if flags.contains(.option) { set.insert(.option) }
        if flags.contains(.shift) { set.insert(.shift) }
        if flags.contains(.command) { set.insert(.command) }
        return set
    }

}

extension ControlCenterModel {
    // MARK: Device

    func refreshUlanziRunning() {
        ulanziRunning = NSWorkspace.shared.runningApplications.contains { $0.executableURL?.lastPathComponent == "UlanziDeck" }
    }

    func quitUlanziStudio() {
        NSWorkspace.shared.runningApplications
            .filter { $0.executableURL?.lastPathComponent == "UlanziDeck" }
            .forEach { $0.terminate() }
    }

    func write(_ control: DeviceControl) {
        let text = draft(for: control)
        let binding: DeviceBinding
        do {
            binding = try DeviceBinding(parse: text)
        } catch {
            writeStates[control] = .failed("\(error)")
            return
        }
        writeStates[control] = .writing
        // DeviceWriter waits for acknowledgements on its own thread's run loop.
        Thread { [weak self] in
            let result: Result<Void, Error> = Result { _ = try DeviceWriter().bind(control, to: binding) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.finishWrite(control, binding: binding, text: text, result: result) }
            }
        }.start()
    }

    private func finishWrite(_ control: DeviceControl, binding: DeviceBinding, text: String, result: Result<Void, Error>) {
        switch result {
        case let .failure(error):
            writeStates[control] = .failed("\(error)")
        case .success:
            var message = "Device now sends \(KeyLabel.symbols(text))"
            if syncConfig {
                do {
                    let outcome = try ConfigEditor.update(json: Data(contentsOf: configURL), control: control.configName, binding: binding)
                    try save(outcome)
                    message += outcome == .unchanged ? " · config already matched" : " · config updated"
                } catch {
                    message += " · config not updated: \(error)"
                }
            }
            drafts[control] = nil
            writeStates[control] = .done(message)
        }
    }
}
