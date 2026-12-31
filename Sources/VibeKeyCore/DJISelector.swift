import Foundation

package enum DJIMicMode: String, Codable, CaseIterable, Sendable {
    case dictationOnly, multiTap, timedSelector

    package var title: String {
        switch self {
        case .dictationOnly: "Dictation Only"
        case .multiTap: "Multi-Tap"
        case .timedSelector: "Timed Selector"
        }
    }
}

package enum DJIAction: CaseIterable, Sendable {
    case single, double, triple, send, undo

    package var optional: Bool { self == .double || self == .triple }

    package var title: String {
        switch self {
        case .single: "Dictate"
        case .double: "Double tap"
        case .triple: "Triple tap"
        case .send: "Send"
        case .undo: "Undo"
        }
    }
}

package enum DJIBeatOrder: String, CaseIterable, Codable, Sendable {
    case dictateSendUndo, dictateUndoSend, sendDictateUndo, sendUndoDictate, undoDictateSend, undoSendDictate

    package var actions: [DJIAction] {
        switch self {
        case .dictateSendUndo: [.single, .send, .undo]
        case .dictateUndoSend: [.single, .undo, .send]
        case .sendDictateUndo: [.send, .single, .undo]
        case .sendUndoDictate: [.send, .undo, .single]
        case .undoDictateSend: [.undo, .single, .send]
        case .undoSendDictate: [.undo, .send, .single]
        }
    }
}

package enum DJISelectorPace: Int, CaseIterable, Codable, Sendable {
    case quick = 650
    case standard = 850
    case relaxed = 1100

    package var seconds: TimeInterval { Double(rawValue) / 1000 }
}

package enum DJISelectorTint: String, CaseIterable, Codable, Sendable {
    case system, orange, green, purple, pink
}

package struct DJISelectorSettings: Equatable, Codable, Sendable {
    package var order: DJIBeatOrder = .dictateSendUndo
    package var pace: DJISelectorPace = .standard
    package var tint: DJISelectorTint = .system

    package init(order: DJIBeatOrder = .dictateSendUndo, pace: DJISelectorPace = .standard) {
        self.order = order
        self.pace = pace
    }
}

/// One clock drives both the visible selection and the confirmation window.
package struct DJISelector: Sendable {
    package enum Phase: Equatable, Sendable {
        case preparing
        case highlight(DJIAction)
        case expired
    }

    package static let leadIn = 0.55
    private let first: TimeInterval
    private let settings: DJISelectorSettings

    package init(start: TimeInterval, settings: DJISelectorSettings) {
        first = start + Self.leadIn
        self.settings = settings
    }

    package func phase(at time: TimeInterval) -> Phase {
        guard time >= first else { return .preparing }
        for (index, action) in settings.order.actions.enumerated() where time < end(of: index) {
            return .highlight(action)
        }
        return .expired
    }

    package func nextChange(after time: TimeInterval) -> TimeInterval? {
        if time < first { return first }
        for index in settings.order.actions.indices where time < end(of: index) { return end(of: index) }
        return nil
    }

    private func end(of index: Int) -> TimeInterval {
        first + Double(index + 1) * settings.pace.seconds
    }
}
