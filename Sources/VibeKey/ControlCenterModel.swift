import AppKit
import Observation
import VibeKeyCore

/// Config describes Mac actions. A confirmed write can put the connected pad ahead of config.json.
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
            case .system: "Auto"
            case .black: "Black"
            case .white: "White"
            }
        }
    }

    /// Which VibeKey colour to draw; remembered across launches.
    var finish = Finish(rawValue: UserDefaults.standard.string(forKey: "deviceFinish") ?? "") ?? .system {
        didSet { UserDefaults.standard.set(finish.rawValue, forKey: "deviceFinish") }
    }

    var selected: DeviceControl = .check {
        didSet {
            if oldValue != selected, case .binding = recording { stopRecording() }
        }
    }
    var actionsPaused = false
    var inputAvailable = true
    var pressed: Set<DeviceControl> = []
    /// Bumped on every dial detent so the ring can flash; sign gives the direction.
    var dialPulse = 0
    var dialDirection = 1
    var connected = false {
        // Keys held at unplug never report their release.
        didSet {
            if !connected {
                pressed.removeAll()
                padOverrides.removeAll()
                writeStates = writeStates.filter { $0.value == .writing }
            }
        }
    }
    /// Last reading from the pad; nil until it answers.
    var battery: BatteryStatus?
    var readBattery: (() -> Bool)?
    var statusText: String {
        guard inputAvailable else { return "Allow Input Monitoring in System Settings and relaunch" }
        var parts = [connected ? "Receiver connected" : "Receiver disconnected"]
        if connected, let battery { parts.append("Battery \(battery.text)") }
        if actionsPaused { parts.append("Actions paused") }
        return parts.joined(separator: " · ")
    }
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
    var padOverrides: [DeviceControl: DeviceBinding] = [:]
    var actions: [DeviceControl: [Gesture: Action]] = [:]
    var drafts: [DeviceControl: String] = [:]
    var writeStates: [DeviceControl: WriteState] = [:]
    var actionDraft: ControlActionDraft?

    var busy: Bool { installingPreset || writeStates.values.contains(.writing) }
    var canWrite: Bool {
        inputAvailable && connected && !ulanziRunning && !busy && recording == nil && actionDraft == nil
    }

    let dji: DJIMicController
    var recording: RecordingTarget?
    var liveModifiers = ModifierSet()

    private var monitor: Any?
    private var resignObserver: NSObjectProtocol?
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
            padOverrides = padOverrides.filter { bindings[$0.key] != $0.value }
            self.actions = actions
            preset = config.preset
            configError = nil
        } catch {
            configError = "Couldn’t read config.json. \(error)"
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

    @discardableResult
    func setAction(_ action: Action?, for control: DeviceControl, gesture: Gesture) -> Bool {
        do {
            try save(ConfigEditor.setAction(json: Data(contentsOf: configURL), control: control.configName,
                                            gesture: gesture, action: action))
            return true
        } catch {
            configError = "Couldn’t save the action. \(error)"
            return false
        }
    }

    func updateConfig(_ control: DeviceControl, to binding: DeviceBinding) throws {
        let outcome = try ConfigEditor.update(json: Data(contentsOf: configURL),
                                              control: control.configName, binding: binding)
        if outcome == .unchanged { loadConfig() } else { try save(outcome) }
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
        guard canWrite else { return }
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
                        self.presetProgress = "Wrote \(steps - 1) keys and updated config.json."
                        self.drafts.removeAll()
                        self.writeStates.removeAll()
                        self.padOverrides.removeAll()
                        self.loadConfig()
                        self.onConfigChanged()
                    case let .failure(error):
                        self.presetProgress = "Couldn’t finish applying the preset. \(error)"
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
        let binding = DeviceBinding(modifiers: bits, usage: usage)
        return DeviceControl.allCases.first { padBinding($0) == binding }
    }

    func handle(_ event: KeyEvent) {
        guard let control = control(forUsage: event.usage, modifiers: event.modifiers) else { return }
        switch (control, event.phase) {
        case (.dialLeft, .down), (.dialRight, .down):
            dialDirection = control == .dialRight ? 1 : -1
            dialPulse += 1
            if actionDraft == nil { selected = control }
        case (_, .down):
            pressed.insert(control)
            if actionDraft == nil { selected = control }
        case (_, .up):
            pressed.remove(control)
        }
    }

}

extension ControlCenterModel {
    // MARK: Recording

    func draft(for control: DeviceControl) -> String {
        drafts[control] ?? padBinding(control)?.text ?? ""
    }

    func startRecording(_ target: RecordingTarget) {
        stopRecording()
        if dji.enabled { dji.stop() }
        if case let .binding(control) = target, !busy { writeStates[control] = .idle }
        recording = target
        liveModifiers = []
        fnTracker = FnTracker()
        // A local monitor covers every window, including the DJI window and edit sheets.
        if let owner = NSApp?.keyWindow {
            resignObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification, object: owner, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.stopRecording() }
            }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            let isFlags = event.type == .flagsChanged, keyCode = event.keyCode, flags = event.modifierFlags
            let consumed = MainActor.assumeIsolated { self?.recorded(isFlags: isFlags, keyCode: keyCode, flags: flags) ?? false }
            return consumed ? nil : event
        }
    }

    func stopRecording() {
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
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
        // Esc alone cancels. Choose Escape under Common Keys or type its name in the action editor.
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
            writeStates[control] = .failed("The pad can’t store Fn. Add it under Mac actions.")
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
        case .keystroke, .holdKeystroke:
            if actionDraft?.target == target { actionDraft?.text = text }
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

}
