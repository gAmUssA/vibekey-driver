import Foundation
import os
import VibeKeyCore

/// Talks to the Rex terminal server through the `rex` CLI. Blocking calls: use off the main thread.
final class RexClient: Sendable {
    private static let log = Logger(subsystem: "dev.vibekey", category: "rex")

    /// Resolved once through a login shell, since apps launched from Finder get a minimal PATH.
    let rexPath: String?

    init() {
        rexPath = Self.resolveRex()
        if rexPath == nil {
            Self.log.error("rex not found on the login-shell PATH; agent actions are disabled")
        }
    }

    /// Program status of every block in every session that reports one.
    func statuses() -> [AgentStatus] {
        guard let list = run(["block", "ls", "-A", "-q", "--short=false"]),
              let text = String(data: list, encoding: .utf8)
        else { return [] }
        let blocks = text.split(separator: "\n").map(String.init).filter { $0.hasPrefix("block:") }
        let results = OSAllocatedUnfairLock(initialState: [[AgentStatus]](repeating: [], count: blocks.count))
        DispatchQueue.concurrentPerform(iterations: blocks.count) { index in
            let block = blocks[index]
            guard let reply = run(["block", "call", "-s", block, "-b", block, "program_status"]) else { return }
            do {
                let parsed = try AgentStatusParser.parse(blockID: block, json: reply)
                results.withLock { $0[index] = parsed }
            } catch {
                Self.log.error("unreadable program_status for \(block, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        return results.withLock { $0.flatMap { $0 } }
    }

    func perform(_ step: AgentStep) {
        switch step {
        case let .sendKeys(block, keys):
            _ = run(["send-key", "-s", block, "-b", block] + keys)
        case let .focus(block):
            _ = run(["focus", "-s", block, block])
        }
    }

    private func run(_ arguments: [String]) -> Data? {
        guard let rexPath else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: rexPath)
        process.arguments = arguments
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        do {
            try process.run()
        } catch {
            Self.log.error("could not start rex: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        let errors = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(data: errors, encoding: .utf8) ?? ""
            Self.log.error("rex \(arguments.joined(separator: " "), privacy: .public) exited \(process.terminationStatus): \(message, privacy: .public)")
            return nil
        }
        return data
    }

    private static func resolveRex() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", "command -v rex"]
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return process.terminationStatus == 0 && path.hasPrefix("/") ? path : nil
    }
}
