import CoreGraphics
import Foundation
import os
import VibeKeyCore

enum ActionRunner {
    private static let log = Logger(subsystem: "dev.vibekey", category: "action")

    /// Runs one action; `report` receives a short outcome line for the menu, on the main queue.
    static func run(_ action: Action, phase: KeyEvent.Phase = .down, rex: RexClient, report: @escaping @Sendable (String) -> Void) {
        switch action {
        case let .shell(command): runShell(command)
        case let .keystroke(keystroke): post(keystroke)
        case let .holdKeystroke(keystroke): post(keystroke, phase: phase)
        case let .agent(command, app): runAgent(command, app: app, rex: rex, report: report)
        }
    }

    /// Answers or focuses the longest-waiting agent. Status is read fresh so a stale badge never picks the target.
    private static func runAgent(_ command: AgentCommand, app: String?, rex: RexClient,
                                 report: @escaping @Sendable (String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let outcome: String
            if rex.rexPath == nil {
                outcome = "rex not found — install Rex or add it to your login PATH"
            } else if let step = AgentPicker.step(for: command, statuses: rex.statuses(), app: app) {
                rex.perform(step)
                switch step {
                case let .sendKeys(block, keys): outcome = "\(command.rawValue): sent \(keys.joined(separator: " ")) to \(block.suffix(6))"
                case let .focus(block): outcome = "\(command.rawValue): focused \(block.suffix(6))"
                }
            } else {
                outcome = "\(command.rawValue): no agent is waiting"
            }
            DispatchQueue.main.async { report(outcome) }
        }
    }

    /// Login shell, so PATH matches the user's terminal (rex, claude, etc. resolve).
    private static func runShell(_ command: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", command]
        let stderr = Pipe()
        process.standardError = stderr
        process.standardOutput = FileHandle.nullDevice
        process.terminationHandler = { finished in
            guard finished.terminationStatus != 0 else { return }
            let message = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            log.error("shell exited \(finished.terminationStatus): \(command, privacy: .public): \(message, privacy: .public)")
        }
        do {
            try process.run()
        } catch {
            log.error("could not start shell for \(command, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Needs Accessibility permission; without it macOS drops the events silently.
    @discardableResult
    static func post(_ keystroke: Keystroke) -> Bool {
        guard let events = keyboardEvents(for: keystroke) else { return false }
        for event in events { event.post(tap: .cghidEventTap) }
        return true
    }

    /// Posts one edge of a held key; the caller must post the matching `.up`.
    private static func post(_ keystroke: Keystroke, phase: KeyEvent.Phase) {
        guard let events = keyboardEvents(for: keystroke) else { return }
        events[phase == .down ? 0 : 1].post(tap: .cghidEventTap)
    }

    /// The key-down and key-up pair for a keystroke, in that order.
    static func keyboardEvents(for keystroke: Keystroke) -> [CGEvent]? {
        var flags = CGEventFlags()
        if keystroke.modifiers.contains(.control) { flags.insert(.maskControl) }
        if keystroke.modifiers.contains(.shift) { flags.insert(.maskShift) }
        if keystroke.modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if keystroke.modifiers.contains(.command) { flags.insert(.maskCommand) }
        if keystroke.modifiers.contains(.function) { flags.insert(.maskSecondaryFn) }
        let source = CGEventSource(stateID: .hidSystemState)
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keystroke.keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keystroke.keyCode, keyDown: false) else {
            return nil
        }
        keyDown.flags = flags
        keyUp.flags = flags
        if keystroke.keyCode == Keystroke.fnKeyCode {
            // macOS reports modifier keys as flag changes, with the flag itself marking down or up.
            keyDown.type = .flagsChanged
            keyUp.type = .flagsChanged
            keyDown.flags = flags.union(.maskSecondaryFn)
            keyUp.flags = flags.subtracting(.maskSecondaryFn)
        }
        return [keyDown, keyUp]
    }
}
