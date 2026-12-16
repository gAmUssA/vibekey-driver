import Foundation

/// One program-status record a Rex terminal block reports (OSC 7501), e.g. Claude Code's working/blocked/done.
public struct AgentStatus: Equatable, Sendable {
    public let blockID: String
    /// Status record id; Codex sets one for startup prompts (`startup/trust`) and none for command approvals.
    public let id: String?
    public let app: String?
    public let state: String
    public let kind: String?
    public let message: String?
    public let updatedAt: Date?

    public init(blockID: String, id: String? = nil, app: String?, state: String, kind: String?, message: String?, updatedAt: Date?) {
        self.blockID = blockID
        self.id = id
        self.app = app
        self.state = state
        self.kind = kind
        self.message = message
        self.updatedAt = updatedAt
    }

    public var isWaiting: Bool { state == "blocked" }

    /// A tool-permission prompt whose options are 1 = yes, 2 = yes and don't ask again, Esc = no.
    /// Claude Code reports msg "approve <Tool>: …"; Codex reports app "codex" with no id (its startup prompts have one).
    /// Other blocked prompts, such as folder trust, have different options and are never answered blind.
    public var isToolApproval: Bool {
        guard kind == "permission" else { return false }
        if message?.hasPrefix("approve ") ?? false { return true }
        return app == "codex" && id == nil
    }
}

/// Parses the reply of `rex block call program_status`.
public enum AgentStatusParser {
    public static func parse(blockID: String, json: Data) throws -> [AgentStatus] {
        let reply = try JSONDecoder().decode(Reply.self, from: json)
        return reply.records.map {
            AgentStatus(
                blockID: blockID, id: $0.id, app: $0.app, state: $0.state, kind: $0.kind, message: $0.msg,
                updatedAt: $0.updated_at.flatMap(parseDate)
            )
        }
    }

    private static func parseDate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }

    private struct Reply: Decodable {
        let records: [Record]
    }

    private struct Record: Decodable {
        let id: String?
        let state: String
        let kind: String?
        let app: String?
        let msg: String?
        let updated_at: String?
    }
}

public enum AgentCommand: String, Codable, CaseIterable, Sendable {
    case approve, approveAlways, deny, focus
}

/// What to do to one Rex block.
public enum AgentStep: Equatable, Sendable {
    case sendKeys(blockID: String, keys: [String])
    case focus(blockID: String)
}

public enum AgentPicker {
    /// Waiting agents, longest-waiting first.
    public static func waiting(_ statuses: [AgentStatus]) -> [AgentStatus] {
        statuses.filter(\.isWaiting).sorted {
            ($0.updatedAt ?? .distantFuture, $0.blockID) < ($1.updatedAt ?? .distantFuture, $1.blockID)
        }
    }

    /// Acts on the longest-waiting agent, optionally only agents of one app (`claude-code`, `codex`); nil when none waits.
    /// Approve sends "1" (first option, "Yes") and deny sends Escape, only for tool approvals;
    /// any other waiting prompt is brought to front instead.
    public static func step(for command: AgentCommand, statuses: [AgentStatus], app: String? = nil) -> AgentStep? {
        guard let target = waiting(statuses).first(where: { app == nil || $0.app == app }) else { return nil }
        switch command {
        case .approve where target.isToolApproval:
            return .sendKeys(blockID: target.blockID, keys: ["1"])
        case .approveAlways where target.isToolApproval:
            return .sendKeys(blockID: target.blockID, keys: ["2"])
        case .deny where target.isToolApproval:
            return .sendKeys(blockID: target.blockID, keys: ["escape"])
        case .approve, .approveAlways, .deny, .focus:
            return .focus(blockID: target.blockID)
        }
    }
}
