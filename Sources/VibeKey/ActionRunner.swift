import CoreGraphics
import Foundation
import os
import VibeKeyCore

enum ActionRunner {
    private static let log = Logger(subsystem: "dev.vibekey", category: "action")

    static func run(_ action: Action) {
        switch action {
        case let .shell(command): runShell(command)
        case let .keystroke(keystroke): post(keystroke)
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
    private static func post(_ keystroke: Keystroke) {
        var flags = CGEventFlags()
        if keystroke.modifiers.contains(.control) { flags.insert(.maskControl) }
        if keystroke.modifiers.contains(.shift) { flags.insert(.maskShift) }
        if keystroke.modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if keystroke.modifiers.contains(.command) { flags.insert(.maskCommand) }
        let source = CGEventSource(stateID: .hidSystemState)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: keystroke.keyCode, keyDown: isDown)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }
}
