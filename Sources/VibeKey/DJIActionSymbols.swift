import SwiftUI
import VibeKeyCore

extension DJISelectorTint {
    var color: Color {
        switch self {
        case .system: .accentColor
        case .green: .green
        case .orange: .orange
        case .purple: .purple
        case .pink: .pink
        }
    }
}

extension DJIAction {
    func symbol(in mode: DJIMicMode) -> String {
        switch self {
        case .single: mode == .multiTap ? "1.circle" : "mic.fill"
        case .double: "2.circle"
        case .triple: "3.circle"
        case .send: "paperplane.fill"
        case .undo: "arrow.uturn.backward"
        }
    }
}
