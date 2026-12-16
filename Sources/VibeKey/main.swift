import AppKit
import ApplicationServices
import os
import VibeKeyCore

let configURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".config/vibekey/config.json")

let defaultConfig = """
{
  "schema_version": 1,
  "hold_ms": 400,
  "double_tap_ms": 300,
  "controls": [
    { "name": "dial-left",  "usage": "0x46", "actions": { "tap": { "keystroke": "up" } } },
    { "name": "dial-right", "usage": "0x47", "actions": { "tap": { "keystroke": "down" } } },
    { "name": "dial-click", "usage": "0x48", "actions": {
        "tap":  { "shell": "rex focus next --wrap" },
        "hold": { "shell": "rex focus prev --wrap" } } },
    { "name": "mic",    "usage": "0x2c", "modifiers": ["ctrl", "option"], "actions": {} },
    { "name": "check",  "usage": "0x28", "actions": {} },
    { "name": "cancel", "usage": "0x29", "actions": {} }
  ]
}

"""

@MainActor
final class AppController: NSObject, NSApplicationDelegate {
    private let log = Logger(subsystem: "dev.vibekey", category: "app")
    private let listener = HIDListener()
    private var engine: Engine?
    private var tickTimer: Timer?
    private var statusItem: NSStatusItem!
    private let statusLine = NSMenuItem(title: "VibeKey: waiting for device", action: nil, keyEquivalent: "")
    private let lastLine = NSMenuItem(title: "Last: —", action: nil, keyEquivalent: "")

    func applicationDidFinishLaunching(_: Notification) {
        buildMenu()
        reloadConfig()
        listener.onReport = { [weak self] bytes in
            MainActor.assumeIsolated { self?.handle(bytes) }
        }
        listener.onConnectionChange = { [weak self] connected in
            MainActor.assumeIsolated {
                self?.statusLine.title = connected ? "VibeKey: connected" : "VibeKey: disconnected"
            }
        }
        if !listener.start() {
            statusLine.title = "No Input Monitoring access — grant it in System Settings, then relaunch"
        }
        if !AXIsProcessTrusted() {
            log.notice("Accessibility not granted; keystroke actions will be dropped")
        }
    }

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "dial.medium", accessibilityDescription: "VibeKey")
        let menu = NSMenu()
        menu.addItem(statusLine)
        menu.addItem(lastLine)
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
            engine = Engine(config: try Config(json: Data(contentsOf: configURL)))
            lastLine.title = "Config loaded"
        } catch {
            lastLine.title = "Config error: \(error) — fix \(configURL.path) and Reload"
            log.error("config: \(String(describing: error), privacy: .public)")
        }
    }

    @objc private func openConfig() { NSWorkspace.shared.open(configURL) }

    @objc private func requestAccessibility() {
        // Literal value of kAXTrustedCheckOptionPrompt; the imported global is not concurrency-safe in Swift 6.
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    private func handle(_ bytes: [UInt8]) {
        guard var engine else { return }
        let firings = engine.handle(report: bytes, at: ProcessInfo.processInfo.systemUptime)
        self.engine = engine
        run(firings)
        scheduleTick()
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
            ActionRunner.run(firing.action)
        }
    }
}

let app = NSApplication.shared
let controller = AppController()
app.delegate = controller
app.setActivationPolicy(.accessory)
app.run()
