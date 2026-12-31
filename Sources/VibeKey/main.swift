import AppKit
import ApplicationServices
import CoreAudio
import os
import VibeKeyCore

let configURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".config/vibekey/config.json")

/// Check and X must be assigned F16 / F17 in Ulanzi Studio: the Return / Escape they send by default
/// would also reach the focused window. The menu's "Last: unmapped" line shows what the device sends.
let defaultConfig = """
{
  "schema_version": 1,
  "hold_ms": 400,
  "double_tap_ms": 300,
  "controls": [
    { "name": "dial-left",  "usage": "0x46", "actions": { "tap": { "keystroke": "up" } } },
    { "name": "dial-right", "usage": "0x47", "actions": { "tap": { "keystroke": "down" } } },
    { "name": "dial-click", "usage": "0x48", "actions": {
        "tap":  { "agent": "focus" },
        "hold": { "shell": "rex focus next --wrap" } } },
    { "name": "mic",     "usage": "0x2c", "modifiers": ["ctrl", "option"], "actions": {} },
    { "name": "approve", "usage": "0x6b", "actions": { "tap": { "agent": "approve" } } },
    { "name": "deny",    "usage": "0x6c", "actions": { "tap": { "agent": "deny" } } }
  ]
}

"""

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let pollInterval: TimeInterval = 3

    private let log = Logger(subsystem: "dev.vibekey", category: "app")
    private let listener = HIDListener()
    private let rex = RexClient()
    private var engine: Engine?
    private var tickTimer: Timer?
    private var pollTimer: Timer?
    private var statusItem: NSStatusItem!
    private let battery = BatteryMonitor()
    private var connected = false
    /// Not remembered across launches, so a relaunched app always works.
    private var paused = false
    private let heldKeys = HeldKeys()
    private let menu = NSMenu()
    private let statusLine = NSMenuItem(title: "VibeKey: waiting for device", action: nil, keyEquivalent: "")
    private let lastLine = NSMenuItem(title: "Last: —", action: nil, keyEquivalent: "")
    private let waitingHeader = NSMenuItem(title: "No agents waiting", action: nil, keyEquivalent: "")
    private let djiItem = NSMenuItem(title: "DJI Mic…", action: #selector(showDJIMic), keyEquivalent: "")
    private let stopDJIItem = NSMenuItem(title: "Stop DJI Mic", action: #selector(stopDJIMic), keyEquivalent: "")
    private let pauseItem = NSMenuItem(title: "Pause Key Actions", action: #selector(togglePause), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLoginItem), keyEquivalent: "")
    private let microphoneItem = NSMenuItem(title: "Mac Microphone", action: nil, keyEquivalent: "")
    private var waitingItems: [NSMenuItem] = []
    private lazy var controlCenter = ControlCenterWindowController { [weak self] in self?.reloadConfig() }
    private lazy var djiWindow = DJIMicWindowController(model: controlCenter.model)
    /// Separate decoder so the control center sees raw key edges independent of gesture timing.
    private var liveDecoder = ReportDecoder()

    func applicationDidFinishLaunching(_: Notification) {
        DJICoreAudio.shared.start()
        buildMenu()
        reloadConfig()
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(stopDJIMic), name: name, object: nil)
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(releaseHeldKeys), name: name, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(activeAppChanged),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        listener.onReport = { [weak self] bytes in
            MainActor.assumeIsolated { self?.handle(bytes) }
        }
        listener.onConnectionChange = { [weak self] connected in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.connected = connected
                if !connected {
                    self.liveDecoder = ReportDecoder()
                    self.cancelPresses { $0.disconnect() }
                }
                self.controlCenter.model.connected = connected
                self.showStatus()
            }
        }
        battery.onChange = { [weak self] status in
            self?.controlCenter.model.battery = status
            self?.showStatus()
        }
        battery.start()
        if !listener.start() {
            statusLine.title = "No Input Monitoring access — grant it in System Settings, then relaunch"
        }
        if !AXIsProcessTrusted() {
            log.notice("Accessibility not granted; keystroke actions will be dropped")
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollAgents() }
        }
        pollAgents()
    }

    @objc private func activeAppChanged(_ sender: Notification) {
        controlCenter.model.dji.focusChanged()
    }

    private func showStatus() {
        let state = !connected ? "disconnected" : paused ? "paused" : "connected"
        let charge = connected ? controlCenter.model.battery.map { " · battery \($0.text)" } ?? "" : ""
        statusLine.title = "VibeKey: \(state)\(charge)"
    }

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "dial.medium", accessibilityDescription: "VibeKey")
        statusItem.button?.imagePosition = .imageLeading
        menu.addItem(statusLine)
        menu.addItem(lastLine)
        menu.addItem(.separator())
        menu.addItem(waitingHeader)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Customize VibeKey…", action: #selector(showControlCenter), keyEquivalent: ",").target = self
        menu.delegate = self
        djiItem.target = self
        menu.addItem(djiItem)
        stopDJIItem.target = self
        menu.addItem(stopDJIItem)
        microphoneItem.submenu = NSMenu()
        menu.addItem(microphoneItem)
        menu.addItem(.separator())
        pauseItem.target = self
        menu.addItem(pauseItem)
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open Config", action: #selector(openConfig), keyEquivalent: "o").target = self
        menu.addItem(withTitle: "Reload Config", action: #selector(reloadConfig), keyEquivalent: "r").target = self
        menu.addItem(withTitle: "Grant Accessibility…", action: #selector(requestAccessibility), keyEquivalent: "")
            .target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit VibeKey", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    @objc private func reloadConfig() {
        do {
            if !FileManager.default.fileExists(atPath: configURL.path) {
                try FileManager.default.createDirectory(
                    at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try defaultConfig.write(to: configURL, atomically: true, encoding: .utf8)
            }
            let config = try Config(json: Data(contentsOf: configURL))
            if engine == nil {
                engine = Engine(config: config)
                cancelPresses { $0.setPaused(self.paused) }
            } else {
                cancelPresses { $0.reload(config) }
            }
            lastLine.title = "Config loaded"
            controlCenter.model.loadConfig()
        } catch {
            lastLine.title = "Config error: \(error) — fix \(configURL.path) and Reload"
            log.error("config: \(String(describing: error), privacy: .public)")
        }
    }

    @objc private func openConfig() { NSWorkspace.shared.open(configURL) }

    @objc private func showControlCenter() { controlCenter.show() }

    @objc private func showDJIMic() { djiWindow.show() }

    @objc private func stopDJIMic(_ sender: Any) { controlCenter.model.dji.stop() }

    func applicationWillTerminate(_ notification: Notification) {
        releaseHeldKeys()
        stopDJIMic(notification)
        DJICoreAudio.shared.stop()
    }

    /// Lets go of hold-to-talk keys when their release may never arrive.
    @objc private func releaseHeldKeys() { cancelPresses { $0.cancel() } }

    private func cancelPresses(_ change: (inout Engine) -> [Firing]) {
        guard var engine else { return }
        let releases = change(&engine)
        self.engine = engine
        run(releases)
        scheduleTick()
    }

    @objc private func togglePause() {
        paused.toggle()
        cancelPresses { $0.setPaused(self.paused) }
        pauseItem.state = paused ? .on : .off
        statusItem.button?.appearsDisabled = paused
        showStatus()
    }

    @objc private func toggleLoginItem() {
        do {
            if let message = try LoginItem.toggle() { lastLine.title = message }
        } catch {
            lastLine.title = "Launch at login not changed: \(error.localizedDescription)"
            log.error("login item: \(error.localizedDescription, privacy: .public)")
        }
    }

    @objc private func selectMicrophone(_ sender: NSMenuItem) {
        do {
            try AudioInputs.select(AudioDeviceID(sender.tag))
        } catch {
            lastLine.title = "\(error)"
        }
    }

    private func updateMicrophones() {
        let current = AudioInputs.current()
        let items = AudioInputs.all().map { input in
            let item = NSMenuItem(title: AudioInputs.title(input.name), action: #selector(selectMicrophone(_:)), keyEquivalent: "")
            item.target = self
            item.tag = Int(input.id)
            item.state = input.id == current ? .on : .off
            return item
        }
        microphoneItem.submenu?.items = items.isEmpty
            ? [NSMenuItem(title: "No microphone found", action: nil, keyEquivalent: "")] : items
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let dji = controlCenter.model.dji
        djiItem.state = dji.enabled ? .on : .off
        stopDJIItem.isHidden = !dji.listening
        loginItem.state = LoginItem.menuState
        updateMicrophones()
    }

    @objc private func requestAccessibility() {
        // Literal value of kAXTrustedCheckOptionPrompt; the imported global is not concurrency-safe in Swift 6.
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    @objc private func focusWaiting(_ sender: NSMenuItem) {
        guard let block = sender.representedObject as? String else { return }
        let rex = rex
        DispatchQueue.global(qos: .userInitiated).async { rex.perform(.focus(blockID: block)) }
    }

    private func pollAgents() {
        let rex = rex
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let waiting = AgentPicker.waiting(rex.statuses())
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.showWaiting(waiting) }
            }
        }
    }

    private func showWaiting(_ waiting: [AgentStatus]) {
        statusItem.button?.title = waiting.isEmpty ? "" : " \(waiting.count)"
        waitingHeader.title = waiting.isEmpty ? "No agents waiting" : "Waiting agents (oldest first):"
        waitingItems.forEach(menu.removeItem)
        waitingItems = waiting.map { agent in
            let title = "\(agent.app ?? "agent") · \(agent.message ?? agent.kind ?? agent.state)"
            let item = NSMenuItem(title: String(title.prefix(80)), action: #selector(focusWaiting(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = agent.blockID
            return item
        }
        let headerIndex = menu.index(of: waitingHeader)
        for (offset, item) in waitingItems.enumerated() {
            menu.insertItem(item, at: headerIndex + 1 + offset)
        }
    }

    private func handle(_ bytes: [UInt8]) {
        if let report = KeyboardReport(bytes: bytes) {
            let events = liveDecoder.decode(report)
            events.forEach(controlCenter.model.handle)
            if events.contains(where: { $0.phase == .down }) { battery.refreshIfStale() }
        }
        guard var engine else { return }
        let unmappedBefore = engine.unmappedPresses
        let firings = engine.handle(report: bytes, at: ProcessInfo.processInfo.systemUptime)
        self.engine = engine
        if engine.unmappedPresses != unmappedBefore, let unmapped = engine.lastUnmapped {
            lastLine.title = "Last: unmapped key \(String(format: "0x%02x", unmapped.usage))\(describe(unmapped.modifiers))"
        }
        run(firings)
        scheduleTick()
    }

    private func describe(_ modifiers: ModifierSet) -> String {
        var names: [String] = []
        if modifiers.contains(.control) { names.append("ctrl") }
        if modifiers.contains(.option) { names.append("option") }
        if modifiers.contains(.shift) { names.append("shift") }
        if modifiers.contains(.command) { names.append("cmd") }
        return names.isEmpty ? "" : " + " + names.joined(separator: "+")
    }

    private func scheduleTick() {
        tickTimer?.invalidate()
        guard let deadline = engine?.deadline else { return }
        let delay = max(0, deadline - ProcessInfo.processInfo.systemUptime) + 0.005
        tickTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, var engine = self.engine else { return }
                let firings = engine.tick(at: ProcessInfo.processInfo.systemUptime)
                self.engine = engine
                self.run(firings)
                self.scheduleTick()
            }
        }
    }

    private func run(_ firings: [Firing]) {
        for firing in firings {
            lastLine.title = "Last: \(firing.control) \(firing.gesture.rawValue)"
            ActionRunner.run(firing, held: heldKeys, rex: rex) { [weak self] outcome in
                MainActor.assumeIsolated {
                    self?.lastLine.title = "Last: \(firing.control) \(firing.gesture.rawValue) — \(outcome)"
                    self?.pollAgents()
                }
            }
        }
    }
}

/// `VibeKey --bind <control> <keys>` writes what a control types to the device itself, e.g. `--bind check f16`.
if let flag = CommandLine.arguments.firstIndex(of: "--bind") {
    let usage = "usage: VibeKey --bind mic|check|x|dial-click|dial-right|dial-left <keys, e.g. f16 or ctrl+option+space>\n"
    guard CommandLine.arguments.indices.contains(flag + 2),
          let control = DeviceControl(name: CommandLine.arguments[flag + 1])
    else {
        FileHandle.standardError.write(Data(usage.utf8))
        exit(2)
    }
    do {
        let binding = try DeviceBinding(parse: CommandLine.arguments[flag + 2])
        let acks = try DeviceWriter().bind(control, to: binding)
        for ack in acks { print("ack " + ack.map { String(format: "%02x", $0) }.joined(separator: " ")) }
        print("\(CommandLine.arguments[flag + 1]) now types \(CommandLine.arguments[flag + 2]) (HID usage 0x\(String(binding.usage, radix: 16)))")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("VibeKey --bind: \(error)\n".utf8))
        exit(1)
    }
}

/// `VibeKey --preset claude-code|codex|agents` writes a preset's keys to the device and its actions to config.json.
if let flag = CommandLine.arguments.firstIndex(of: "--preset") {
    let ids = Presets.all.map(\.id).joined(separator: "|")
    guard CommandLine.arguments.indices.contains(flag + 1), let preset = Presets.named(CommandLine.arguments[flag + 1]) else {
        FileHandle.standardError.write(Data("usage: VibeKey --preset \(ids)\n".utf8))
        exit(2)
    }
    do {
        try PresetInstaller.install(preset) { print($0) }
        print("\(preset.title) preset applied — reload the menu-bar app's config (menu → Reload Config) if it is running")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("VibeKey --preset: \(error)\n".utf8))
        exit(1)
    }
}

/// `VibeKey --agent <command> [app]` runs one agent action and exits — for scripts, Stream Deck keys and testing.
if let flag = CommandLine.arguments.firstIndex(of: "--agent") {
    let commands = AgentCommand.allCases.map(\.rawValue).joined(separator: "|")
    guard CommandLine.arguments.indices.contains(flag + 1),
          let command = AgentCommand(rawValue: CommandLine.arguments[flag + 1])
    else {
        FileHandle.standardError.write(Data("usage: VibeKey --agent \(commands) [claude-code|codex]\n".utf8))
        exit(2)
    }
    let app = CommandLine.arguments.indices.contains(flag + 2) ? CommandLine.arguments[flag + 2] : nil
    let rex = RexClient()
    guard rex.rexPath != nil else {
        FileHandle.standardError.write(Data("rex not found on the login-shell PATH — install Rex first\n".utf8))
        exit(1)
    }
    guard let step = AgentPicker.step(for: command, statuses: rex.statuses(), app: app) else {
        print("no agent is waiting")
        exit(0)
    }
    rex.perform(step)
    print(step)
    exit(0)
}

let app = NSApplication.shared
let controller = AppController()
app.delegate = controller
app.setActivationPolicy(.accessory)
app.run()
